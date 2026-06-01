import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const MyApp());
}

const String baseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://127.0.0.1:5000',
);

class SessionUser {
  const SessionUser({
    required this.id,
    required this.name,
    required this.email,
  });

  final int id;
  final String name;
  final String email;

  factory SessionUser.fromJson(Map<String, dynamic> json) {
    return SessionUser(
      id: int.parse(json['id'].toString()),
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
      };
}

class PostItem {
  const PostItem({
    required this.id,
    required this.userId,
    required this.title,
    required this.description,
    required this.location,
    required this.status,
    required this.image,
    this.ownerName = '',
    this.createdAt = '',
  });

  final int id;
  final int userId;
  final String title;
  final String description;
  final String location;
  final String status;
  final String image;
  final String ownerName;
  final String createdAt;

  bool get isResolved => status.toLowerCase() == 'resolved';

  factory PostItem.fromJson(Map<String, dynamic> json) {
    return PostItem(
      id: int.parse(json['id'].toString()),
      userId: int.parse(json['user_id'].toString()),
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      location: json['location']?.toString() ?? '',
      status: json['status']?.toString() ?? 'Lost',
      image: json['image']?.toString() ?? '',
      ownerName: json['owner_name']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.otherUserName,
    required this.lastMessage,
  });

  final int id;
  final String otherUserName;
  final String lastMessage;

  factory ChatSummary.fromJson(Map<String, dynamic> json) {
    return ChatSummary(
      id: int.parse(json['id'].toString()),
      otherUserName: json['other_user_name']?.toString() ?? 'Chat',
      lastMessage: json['last_message']?.toString() ?? 'No messages yet',
    );
  }
}

class ApiException implements Exception {
  const ApiException(this.message);
  final String message;
}

class ApiService {
  static Future<dynamic> _decode(http.Response response) async {
    final body = response.body.isEmpty ? '{}' : response.body;
    final data = jsonDecode(body);
    if (response.statusCode >= 400) {
      throw ApiException(
        data is Map && data['message'] != null
            ? data['message'].toString()
            : 'Request failed',
      );
    }
    return data;
  }

  static Future<SessionUser> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = await _decode(response);
    return SessionUser.fromJson(data['user']);
  }

  static Future<SessionUser> register(
    String name,
    String email,
    String password,
  ) async {
    final response = await http.post(
      Uri.parse('$baseUrl/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'name': name, 'email': email, 'password': password}),
    );
    final data = await _decode(response);
    return SessionUser.fromJson(data['user']);
  }

  static Future<List<PostItem>> fetchPosts({
    String search = '',
    String status = 'All',
    int? userId,
  }) async {
    final params = <String, String>{};
    if (search.trim().isNotEmpty) params['search'] = search.trim();
    if (status != 'All') params['status'] = status;
    if (userId != null) params['user_id'] = userId.toString();

    final uri = Uri.parse('$baseUrl/posts').replace(queryParameters: params);
    final response = await http.get(uri);
    final data = await _decode(response) as List;
    return data.map((item) => PostItem.fromJson(item)).toList();
  }

  static Future<PostItem> fetchPost(int id) async {
    final response = await http.get(Uri.parse('$baseUrl/posts/$id'));
    final data = await _decode(response);
    return PostItem.fromJson(data);
  }

  static Future<void> savePost({
    required int userId,
    required String title,
    required String description,
    required String location,
    required String status,
    XFile? image,
    int? postId,
  }) async {
    String? imageName;
    String? imageData;
    if (image != null) {
      imageName = image.name;
      imageData = base64Encode(await image.readAsBytes());
    }

    final payload = {
      'user_id': userId,
      'title': title,
      'description': description,
      'location': location,
      'status': status,
      'image_name': imageName,
      'image_data': imageData,
    };

    final uri = Uri.parse(postId == null ? '$baseUrl/posts' : '$baseUrl/posts/$postId');
    final response = postId == null
        ? await http.post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
        : await http.put(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          );
    await _decode(response);
  }

  static Future<void> deletePost(int postId, int userId) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/posts/$postId?user_id=$userId'),
    );
    await _decode(response);
  }

  static Future<void> resolvePost(int postId, int userId) async {
    final response = await http.patch(
      Uri.parse('$baseUrl/posts/$postId/resolve'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'user_id': userId}),
    );
    await _decode(response);
  }

  static Future<int> createChat(int currentUserId, int ownerId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/create-chat'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'user1': currentUserId, 'user2': ownerId}),
    );
    final data = await _decode(response);
    return int.parse(data['id'].toString());
  }

  static Future<List<Map<String, dynamic>>> fetchMessages(int chatId) async {
    final response = await http.get(Uri.parse('$baseUrl/message/$chatId'));
    final data = await _decode(response) as List;
    return data.cast<Map<String, dynamic>>();
  }

  static Future<List<ChatSummary>> fetchChats(int userId) async {
    final response = await http.get(Uri.parse('$baseUrl/chats/$userId'));
    final data = await _decode(response) as List;
    return data.map((item) => ChatSummary.fromJson(item)).toList();
  }

  static Future<void> sendMessage(int chatId, int senderId, String content) async {
    final response = await http.post(
      Uri.parse('$baseUrl/message'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'chat_id': chatId,
        'sender_id': senderId,
        'content': content,
      }),
    );
    await _decode(response);
  }
}

class SessionStore {
  static const _userKey = 'session_user';

  static Future<SessionUser?> loadUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userKey);
    if (raw == null) return null;
    return SessionUser.fromJson(jsonDecode(raw));
  }

  static Future<void> saveUser(SessionUser user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(user.toJson()));
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userKey);
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Campus Lost & Found',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff146c63),
          brightness: Brightness.light,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
        cardTheme: const CardThemeData(
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
      ),
      home: const SessionGate(),
    );
  }
}

class SessionGate extends StatefulWidget {
  const SessionGate({super.key});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  SessionUser? user;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  Future<void> _loadSession() async {
    final loadedUser = await SessionStore.loadUser();
    if (!mounted) return;
    setState(() {
      user = loadedUser;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return user == null ? const LoginScreen() : HomeScreen(user: user!);
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool loading = false;
  String? error;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> loginUser() async {
    if (!formKey.currentState!.validate()) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final user = await ApiService.login(
        emailController.text.trim(),
        passwordController.text,
      );
      await SessionStore.saveUser(user);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => HomeScreen(user: user)),
      );
    } catch (e) {
      setState(() => error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Campus Lost & Found',
      subtitle: 'Sign in to report, search, and resolve campus items.',
      child: Form(
        key: formKey,
        child: Column(
          children: [
            if (error != null) ErrorBanner(error!),
            TextFormField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: _emailValidator,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
              validator: (value) =>
                  value == null || value.length < 6 ? 'Use at least 6 characters' : null,
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: loading ? null : loginUser,
                child: loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Login'),
              ),
            ),
            TextButton(
              onPressed: loading
                  ? null
                  : () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const RegisterScreen()),
                      ),
              child: const Text('Create Account'),
            ),
          ],
        ),
      ),
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool loading = false;
  String? error;

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> registerUser() async {
    if (!formKey.currentState!.validate()) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final user = await ApiService.register(
        nameController.text.trim(),
        emailController.text.trim(),
        passwordController.text,
      );
      await SessionStore.saveUser(user);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => HomeScreen(user: user)),
        (_) => false,
      );
    } catch (e) {
      setState(() => error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Create Account',
      subtitle: 'Join the campus recovery network.',
      child: Form(
        key: formKey,
        child: Column(
          children: [
            if (error != null) ErrorBanner(error!),
            TextFormField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (value) =>
                  value == null || value.trim().length < 2 ? 'Enter your name' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: _emailValidator,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
              validator: (value) =>
                  value == null || value.length < 6 ? 'Use at least 6 characters' : null,
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: loading ? null : registerUser,
                child: Text(loading ? 'Creating...' : 'Register'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.travel_explore,
                    size: 56,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 18),
                  Text(title, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text(subtitle, style: Theme.of(context).textTheme.bodyLarge),
                  const SizedBox(height: 28),
                  child,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.user});

  final SessionUser user;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final searchController = TextEditingController();
  List<PostItem> posts = [];
  String filter = 'All';
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    fetchPosts();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> fetchPosts() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      posts = await ApiService.fetchPosts(
        search: searchController.text,
        status: filter,
      );
    } catch (e) {
      error = _friendlyError(e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> logout() async {
    await SessionStore.clear();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Future<void> openForm([PostItem? post]) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PostFormScreen(user: widget.user, post: post),
      ),
    );
    if (changed == true) fetchPosts();
  }

  Future<void> openDetails(PostItem post) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PostDetailsScreen(user: widget.user, postId: post.id),
      ),
    );
    if (changed == true) fetchPosts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lost & Found'),
        actions: [
          IconButton(
            tooltip: 'Profile',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ProfileScreen(user: widget.user)),
            ),
            icon: const Icon(Icons.person_outline),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Post'),
      ),
      body: RefreshIndicator(
        onRefresh: fetchPosts,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Column(
                  children: [
                    TextField(
                      controller: searchController,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search by title, description, or location',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          onPressed: fetchPosts,
                          icon: const Icon(Icons.arrow_forward),
                        ),
                      ),
                      onSubmitted: (_) => fetchPosts(),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'All', label: Text('All')),
                        ButtonSegment(value: 'Lost', label: Text('Lost')),
                        ButtonSegment(value: 'Found', label: Text('Found')),
                        ButtonSegment(value: 'Resolved', label: Text('Resolved')),
                      ],
                      selected: {filter},
                      onSelectionChanged: (value) {
                        setState(() => filter = value.first);
                        fetchPosts();
                      },
                    ),
                  ],
                ),
              ),
            ),
            if (loading)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              SliverFillRemaining(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(error!, textAlign: TextAlign.center),
                  ),
                ),
              )
            else if (posts.isEmpty)
              const SliverFillRemaining(
                child: Center(child: Text('No posts found')),
              )
            else
              SliverList.builder(
                itemCount: posts.length,
                itemBuilder: (context, index) {
                  final post = posts[index];
                  return PostCard(post: post, onTap: () => openDetails(post));
                },
              ),
          ],
        ),
      ),
    );
  }
}

class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.post, required this.onTap});

  final PostItem post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PostImage(image: post.image, height: 190),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StatusChip(status: post.status),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          post.location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(post.title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    post.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PostDetailsScreen extends StatefulWidget {
  const PostDetailsScreen({super.key, required this.user, required this.postId});

  final SessionUser user;
  final int postId;

  @override
  State<PostDetailsScreen> createState() => _PostDetailsScreenState();
}

class _PostDetailsScreenState extends State<PostDetailsScreen> {
  PostItem? post;
  bool loading = true;
  String? error;

  bool get isOwner => post?.userId == widget.user.id;

  @override
  void initState() {
    super.initState();
    loadPost();
  }

  Future<void> loadPost() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      post = await ApiService.fetchPost(widget.postId);
    } catch (e) {
      error = _friendlyError(e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> openEdit() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PostFormScreen(user: widget.user, post: post),
      ),
    );
    if (changed == true) loadPost();
  }

  Future<void> deletePost() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete post?'),
        content: const Text('This post will be removed permanently.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirm != true || post == null) return;
    try {
      await ApiService.deletePost(post!.id, widget.user.id);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      _showSnack(context, _friendlyError(e));
    }
  }

  Future<void> resolvePost() async {
    if (post == null) return;
    try {
      await ApiService.resolvePost(post!.id, widget.user.id);
      await loadPost();
    } catch (e) {
      if (mounted) _showSnack(context, _friendlyError(e));
    }
  }

  Future<void> openChat() async {
    if (post == null) return;
    if (post!.userId == widget.user.id) {
      _showSnack(context, 'This is your post.');
      return;
    }
    try {
      final chatId = await ApiService.createChat(widget.user.id, post!.userId);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            chatId: chatId,
            user: widget.user,
            title: post!.ownerName.isEmpty ? 'Chat' : post!.ownerName,
          ),
        ),
      );
    } catch (e) {
      if (mounted) _showSnack(context, _friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = post;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Post Details'),
        actions: [
          if (isOwner && item != null)
            IconButton(onPressed: openEdit, icon: const Icon(Icons.edit_outlined)),
          if (isOwner && item != null)
            IconButton(onPressed: deletePost, icon: const Icon(Icons.delete_outline)),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(child: Text(error!))
              : item == null
                  ? const Center(child: Text('Post not found'))
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: [
                        PostImage(image: item.image, height: 280),
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              StatusChip(status: item.status),
                              const SizedBox(height: 12),
                              Text(item.title, style: Theme.of(context).textTheme.headlineSmall),
                              const SizedBox(height: 12),
                              DetailRow(icon: Icons.place_outlined, text: item.location),
                              DetailRow(
                                icon: Icons.person_outline,
                                text: item.ownerName.isEmpty ? 'Unknown owner' : item.ownerName,
                              ),
                              const SizedBox(height: 16),
                              Text(item.description, style: Theme.of(context).textTheme.bodyLarge),
                              const SizedBox(height: 24),
                              if (isOwner && !item.isResolved)
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed: resolvePost,
                                    icon: const Icon(Icons.check_circle_outline),
                                    label: const Text('Mark as Resolved'),
                                  ),
                                ),
                              if (!isOwner)
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    onPressed: openChat,
                                    icon: const Icon(Icons.chat_bubble_outline),
                                    label: const Text('Contact Owner'),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
    );
  }
}

class PostFormScreen extends StatefulWidget {
  const PostFormScreen({super.key, required this.user, this.post});

  final SessionUser user;
  final PostItem? post;

  @override
  State<PostFormScreen> createState() => _PostFormScreenState();
}

class _PostFormScreenState extends State<PostFormScreen> {
  final formKey = GlobalKey<FormState>();
  final titleController = TextEditingController();
  final descriptionController = TextEditingController();
  final locationController = TextEditingController();
  String status = 'Lost';
  XFile? selectedImage;
  bool loading = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final post = widget.post;
    if (post != null) {
      titleController.text = post.title;
      descriptionController.text = post.description;
      locationController.text = post.location;
      status = post.status == 'Resolved' ? 'Found' : post.status;
    }
  }

  @override
  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    locationController.dispose();
    super.dispose();
  }

  Future<void> pickImage() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 78,
      maxWidth: 1400,
    );
    if (image != null) setState(() => selectedImage = image);
  }

  Future<void> savePost() async {
    if (!formKey.currentState!.validate()) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await ApiService.savePost(
        postId: widget.post?.id,
        userId: widget.user.id,
        title: titleController.text.trim(),
        description: descriptionController.text.trim(),
        location: locationController.text.trim(),
        status: status,
        image: selectedImage,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      setState(() => error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingImage = widget.post?.image ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(widget.post == null ? 'Create Post' : 'Edit Post')),
      body: Form(
        key: formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (error != null) ErrorBanner(error!),
            InkWell(
              onTap: pickImage,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                height: 210,
                decoration: BoxDecoration(
                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                  borderRadius: BorderRadius.circular(8),
                ),
                clipBehavior: Clip.antiAlias,
                child: selectedImage != null
                    ? Image.file(File(selectedImage!.path), fit: BoxFit.cover)
                    : existingImage.isNotEmpty
                        ? PostImage(image: existingImage, height: 210)
                        : const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add_photo_alternate_outlined, size: 42),
                                SizedBox(height: 8),
                                Text('Tap to select image'),
                              ],
                            ),
                          ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: titleController,
              decoration: const InputDecoration(labelText: 'Title'),
              validator: (value) =>
                  value == null || value.trim().length < 3 ? 'Enter a clear title' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: descriptionController,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Description'),
              validator: (value) => value == null || value.trim().length < 10
                  ? 'Add at least 10 characters'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: locationController,
              decoration: const InputDecoration(labelText: 'Location'),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? 'Enter location' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: const [
                DropdownMenuItem(value: 'Lost', child: Text('Lost')),
                DropdownMenuItem(value: 'Found', child: Text('Found')),
              ],
              onChanged: (value) => setState(() => status = value ?? 'Lost'),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: loading ? null : savePost,
              icon: loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(widget.post == null ? 'Create Post' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.chatId,
    required this.user,
    required this.title,
  });

  final int chatId;
  final SessionUser user;
  final String title;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final messageController = TextEditingController();
  List<Map<String, dynamic>> messages = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    fetchMessages();
  }

  @override
  void dispose() {
    messageController.dispose();
    super.dispose();
  }

  Future<void> fetchMessages() async {
    try {
      final loaded = await ApiService.fetchMessages(widget.chatId);
      if (!mounted) return;
      setState(() {
        messages = loaded;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = _friendlyError(e);
        loading = false;
      });
    }
  }

  Future<void> sendMessage() async {
    final content = messageController.text.trim();
    if (content.isEmpty) return;
    messageController.clear();
    try {
      await ApiService.sendMessage(widget.chatId, widget.user.id, content);
      await fetchMessages();
    } catch (e) {
      if (mounted) _showSnack(context, _friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Center(child: Text(error!))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final message = messages[index];
                          final isMine =
                              int.parse(message['sender_id'].toString()) == widget.user.id;
                          return MessageBubble(
                            content: message['content']?.toString() ?? '',
                            isMine: isMine,
                          );
                        },
                      ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: messageController,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Type a message',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: sendMessage,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.user});

  final SessionUser user;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<PostItem> myPosts = [];
  List<ChatSummary> chats = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadPosts();
  }

  Future<void> loadPosts() async {
    try {
      final loadedPosts = await ApiService.fetchPosts(userId: widget.user.id);
      final loadedChats = await ApiService.fetchChats(widget.user.id);
      if (!mounted) return;
      setState(() {
        myPosts = loadedPosts;
        chats = loadedChats;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = _friendlyError(e);
        loading = false;
      });
    }
  }

  Future<void> openChat(ChatSummary chat) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          chatId: chat.id,
          user: widget.user,
          title: chat.otherUserName,
        ),
      ),
    );
    loadPosts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CircleAvatar(
            radius: 42,
            child: Text(
              widget.user.name.isEmpty ? '?' : widget.user.name[0].toUpperCase(),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 12),
          Center(child: Text(widget.user.name, style: Theme.of(context).textTheme.titleLarge)),
          Center(child: Text(widget.user.email)),
          const SizedBox(height: 24),
          Text('My Chats', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (loading)
            const Center(child: CircularProgressIndicator())
          else if (error != null)
            Text(error!)
          else if (chats.isEmpty)
            const Text('No chats yet.')
          else
            ...chats.map(
              (chat) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.chat_bubble_outline),
                title: Text(chat.otherUserName),
                subtitle: Text(
                  chat.lastMessage,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => openChat(chat),
              ),
            ),
          const SizedBox(height: 24),
          Text('My Posts', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (error != null)
            const SizedBox.shrink()
          else if (loading)
            const SizedBox.shrink()
          else if (myPosts.isEmpty)
            const Text('You have not created any posts yet.')
          else
            ...myPosts.map(
              (post) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(post.title),
                subtitle: Text(post.status),
              ),
            ),
        ],
      ),
    );
  }
}

class MessageBubble extends StatelessWidget {
  const MessageBubble({super.key, required this.content, required this.isMine});

  final String content;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isMine ? colors.primaryContainer : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMine ? 16 : 4),
            bottomRight: Radius.circular(isMine ? 4 : 16),
          ),
        ),
        child: Text(content),
      ),
    );
  }
}

class PostImage extends StatelessWidget {
  const PostImage({super.key, required this.image, required this.height});

  final String image;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (image.isEmpty || image == 'no_image') {
      return Container(
        height: height,
        width: double.infinity,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Icon(Icons.image_not_supported_outlined, size: 42),
      );
    }

    if (image.startsWith('http')) {
      return _network(image);
    }

    final file = File(image);
    if (file.existsSync()) {
      return Image.file(file, height: height, width: double.infinity, fit: BoxFit.cover);
    }

    final path = image.startsWith('/') ? image : '/$image';
    return _network('$baseUrl$path');
  }

  Widget _network(String url) {
    return Image.network(
      url,
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        height: height,
        width: double.infinity,
        color: Colors.black12,
        child: const Icon(Icons.broken_image_outlined, size: 42),
      ),
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return SizedBox(
          height: height,
          child: const Center(child: CircularProgressIndicator()),
        );
      },
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status.toLowerCase()) {
      'found' => Colors.green,
      'resolved' => Colors.blueGrey,
      _ => Colors.orange,
    };
    return Chip(
      visualDensity: VisualDensity.compact,
      avatar: Icon(Icons.circle, size: 10, color: color),
      label: Text(status),
    );
  }
}

class DetailRow extends StatelessWidget {
  const DetailRow({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(message),
    );
  }
}

String? _emailValidator(String? value) {
  final email = value?.trim() ?? '';
  if (!email.contains('@') || !email.contains('.')) {
    return 'Enter a valid email';
  }
  return null;
}

String _friendlyError(Object error) {
  if (error is ApiException) return error.message;
  return 'Something went wrong. Check that the backend is running.';
}

void _showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
