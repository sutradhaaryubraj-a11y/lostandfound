# Campus Lost & Found

Flutter + Express/PostgreSQL application for reporting lost/found campus items, searching the feed, contacting post owners, and marking recovered items as resolved.

## Screenshots

![Login screen](docs/screenshots/login.png)
![Feed screen](docs/screenshots/feed.png)
![Post details screen](docs/screenshots/details.png)

## Implemented Features

- Improved Material 3 UI with polished login, register, feed, details, post form, profile, and chat screens.
- Persistent user session using `shared_preferences`.
- Feed search by title, description, and location.
- Status filtering for `All`, `Lost`, `Found`, and `Resolved`.
- Post details screen with owner, location, image, description, and actions.
- Create, edit, delete, and mark-as-resolved post flows.
- Image selection in Flutter, base64 transfer to backend, file storage under `backend/uploads`, and static image serving from `/uploads`.
- Chat creation and message screen with left/right message bubbles.
- Form validation, loading indicators, and user-facing error messages.
- Android app name, launcher icon, and splash image.

## Project Structure

- `lib/main.dart` - Flutter UI, API client, session store, models, and screens.
- `../backend/server.js` - Express API routes for auth, posts, uploads, chat, and messages.
- `../backend/db.js` - PostgreSQL connection.
- `android/app/src/main/res/mipmap-*` - generated launcher icons.
- `android/app/src/main/res/drawable*/launch_background.xml` - splash screen configuration.
- `docs/screenshots` - documentation screenshots.

## Backend Setup

Create a PostgreSQL database named `lost_found`, then make sure tables match these fields:

```sql
CREATE TABLE users (
  id SERIAL PRIMARY KEY,
  name TEXT NOT NULL,
  email TEXT UNIQUE NOT NULL,
  password TEXT NOT NULL,
  created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE posts (
  id SERIAL PRIMARY KEY,
  user_id INTEGER REFERENCES users(id),
  title TEXT NOT NULL,
  description TEXT NOT NULL,
  location TEXT NOT NULL,
  status TEXT NOT NULL,
  image TEXT,
  created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE chats (
  id SERIAL PRIMARY KEY,
  user1 INTEGER REFERENCES users(id),
  user2 INTEGER REFERENCES users(id),
  created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE messages (
  id SERIAL PRIMARY KEY,
  chat_id INTEGER REFERENCES chats(id),
  sender_id INTEGER REFERENCES users(id),
  content TEXT NOT NULL,
  created_at TIMESTAMP DEFAULT NOW()
);
```

Update database credentials in `../backend/db.js`, then run:

```bash
cd ../backend
npm install
node server.js
```

The backend runs on `http://127.0.0.1:5000`.

## Flutter Setup

```bash
flutter pub get
flutter run
```

For Android emulator networking, run with:

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5000
```

For a physical phone, replace the URL with your computer's local network IP address.

## Deployment

Debug APK command:

```bash
flutter build apk --debug
```

Release APK command:

```bash
flutter build apk --release
```

The APK is normally generated at:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## Testing

Recommended checks:

```bash
flutter analyze
flutter test
node --check ../backend/server.js
```

Manual test checklist:

- Register a new user.
- Log out and log back in to verify session handling.
- Create a Lost post with an image.
- Search the feed by title/location.
- Filter by Lost, Found, and Resolved.
- Open post details.
- Edit and delete your own post.
- Mark a post as Resolved.
- Register/login as another user and send a chat message to the post owner.

## Implementation Notes

The app stores only the logged-in user's safe profile information locally. Passwords stay on the backend and are hashed with bcrypt. Images are copied from the selected device file into backend storage, so feed images no longer depend on a temporary local phone path.

The current backend uses simple user IDs rather than JWT tokens. For a production deployment, add token-based authentication, request authorization middleware, and signed upload validation.

## Local Verification Status

- `flutter pub get` completed successfully.
- `node --check ../backend/server.js` completed successfully.
- `dart format`, `flutter analyze`, `flutter test`, and `flutter build apk --debug` timed out in this environment before producing diagnostics.
- No APK was produced during this run because the Flutter/Gradle commands did not complete within the available timeout.
