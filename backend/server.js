const express = require('express');
const cors = require('cors');
const pool = require('./db');
const bcrypt = require('bcrypt');
const fs = require('fs');
const path = require('path');

const app = express();
const uploadsDir = path.join(__dirname, 'uploads');

if (!fs.existsSync(uploadsDir)) {
  fs.mkdirSync(uploadsDir, { recursive: true });
}

app.use(cors());
app.use(express.json({ limit: '12mb' }));
app.use('/uploads', express.static(uploadsDir));

function sanitizeUser(user) {
  if (!user) return user;
  const { password, ...safeUser } = user;
  return safeUser;
}

function saveImageFromBody(body) {
  if (!body.image_data) {
    return body.image || 'no_image';
  }

  const originalName = body.image_name || 'post-image.jpg';
  const extension = path.extname(originalName).toLowerCase() || '.jpg';
  const filename = `post-${Date.now()}-${Math.round(Math.random() * 1e9)}${extension}`;
  const filePath = path.join(uploadsDir, filename);

  fs.writeFileSync(filePath, Buffer.from(body.image_data, 'base64'));
  return `uploads/${filename}`;
}

app.get("/", (req, res) => {
  res.send("Backend is working");
});

app.get("/test-db", async (req, res) => {
  try {
    const result = await pool.query("SELECT NOW()");
    res.json(result.rows);
  } catch (err) {
    console.error(err.message);
    res.status(500).send(err.message);
  }
});

app.post("/register", async (req, res) => {
  try {
    const { name, email, password } = req.body;

    if (!name || !email || !password || password.length < 6) {
      return res.status(400).json({ message: "Please provide valid registration details" });
    }

    // hash password
    const hashedPassword = await bcrypt.hash(password, 10);

    // insert user into database
    const result = await pool.query(
      "INSERT INTO users (name, email, password) VALUES ($1, $2, $3) RETURNING *",
      [name, email, hashedPassword]
    );

    res.json({
      message: "User registered successfully",
      user: sanitizeUser(result.rows[0])
    });

  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Registration failed" });
  }
});

app.post("/login", async (req, res) => {
  try {
    const { email, password } = req.body;

    // check if user exists
    const user = await pool.query(
      "SELECT * FROM users WHERE email = $1",
      [email]
    );

    if (user.rows.length === 0) {
      return res.status(400).json({
        message: "User not found"
      });
    }

    // compare password
    const validPassword = await bcrypt.compare(
      password,
      user.rows[0].password
    );

    if (!validPassword) {
      return res.status(400).json({
        message: "Invalid password"
      });
    }

    res.json({
      message: "Login successful",
      user: sanitizeUser(user.rows[0])
    });

  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Login failed" });
  }
});

app.post("/posts", async (req, res) => {
  try {
    const {
      user_id,
      title,
      description,
      location,
      status,
    } = req.body;

    if (!user_id || !title || !description || !location || !status) {
      return res.status(400).json({ message: "All post fields are required" });
    }

    const image = saveImageFromBody(req.body);

    const result = await pool.query(
      `INSERT INTO posts 
      (user_id, title, description, location, status, image)
      VALUES ($1, $2, $3, $4, $5, $6)
      RETURNING *`,
      [user_id, title, description, location, status, image]
    );

    res.json({
      message: "Post created successfully",
      post: result.rows[0]
    });

  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Post creation failed" });
  }
});

app.get("/posts", async (req, res) => {
  try {
    const { search, status, user_id } = req.query;
    const values = [];
    const where = [];

    if (search) {
      values.push(`%${search}%`);
      where.push(
        `(p.title ILIKE $${values.length} OR p.description ILIKE $${values.length} OR p.location ILIKE $${values.length})`
      );
    }

    if (status && status !== "All") {
      values.push(status);
      where.push(`p.status = $${values.length}`);
    }

    if (user_id) {
      values.push(user_id);
      where.push(`p.user_id = $${values.length}`);
    }

    const result = await pool.query(
      `SELECT p.*, u.name AS owner_name
       FROM posts p
       LEFT JOIN users u ON u.id = p.user_id
       ${where.length ? `WHERE ${where.join(" AND ")}` : ""}
       ORDER BY p.created_at DESC`,
      values
    );

    res.json(result.rows);

  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Failed to fetch posts" });
  }
});

app.get("/posts/:id", async (req, res) => {
  try {
    const { id } = req.params;

    const result = await pool.query(
      `SELECT p.*, u.name AS owner_name
       FROM posts p
       LEFT JOIN users u ON u.id = p.user_id
       WHERE p.id = $1`,
      [id]
    );

    if (result.rows.length === 0) {
      return res.status(404).json({
        message: "Post not found"
      });
    }

    res.json(result.rows[0]);

  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Failed to fetch post" });
  }
});

app.put("/posts/:id", async (req, res) => {
  try {
    const { id } = req.params;
    const { user_id, title, description, location, status } = req.body;

    const existing = await pool.query("SELECT * FROM posts WHERE id = $1", [id]);
    if (existing.rows.length === 0) {
      return res.status(404).json({ message: "Post not found" });
    }
    if (Number(existing.rows[0].user_id) !== Number(user_id)) {
      return res.status(403).json({ message: "Only the owner can edit this post" });
    }

    const image = req.body.image_data ? saveImageFromBody(req.body) : existing.rows[0].image;
    const result = await pool.query(
      `UPDATE posts
       SET title = $1, description = $2, location = $3, status = $4, image = $5
       WHERE id = $6
       RETURNING *`,
      [title, description, location, status, image, id]
    );

    res.json({ message: "Post updated successfully", post: result.rows[0] });
  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Post update failed" });
  }
});

app.delete("/posts/:id", async (req, res) => {
  try {
    const { id } = req.params;
    const { user_id } = req.query;

    const result = await pool.query(
      "DELETE FROM posts WHERE id = $1 AND user_id = $2 RETURNING *",
      [id, user_id]
    );

    if (result.rows.length === 0) {
      return res.status(404).json({ message: "Post not found or not owned by you" });
    }

    res.json({ message: "Post deleted successfully" });
  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Post deletion failed" });
  }
});

app.patch("/posts/:id/resolve", async (req, res) => {
  try {
    const { id } = req.params;
    const { user_id } = req.body;

    const result = await pool.query(
      "UPDATE posts SET status = 'Resolved' WHERE id = $1 AND user_id = $2 RETURNING *",
      [id, user_id]
    );

    if (result.rows.length === 0) {
      return res.status(404).json({ message: "Post not found or not owned by you" });
    }

    res.json({ message: "Post marked as resolved", post: result.rows[0] });
  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Failed to resolve post" });
  }
});

app.post("/chat", async (req, res) => {
  try {
    const { user1, user2 } = req.body;

    const result = await pool.query(
      `INSERT INTO chats (user1, user2)
       VALUES ($1, $2)
       RETURNING *`,
      [user1, user2]
    );

    res.json({
      message: "Chat created successfully",
      chat: result.rows[0]
    });

  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Chat creation failed" });
  }
});

app.post("/message", async (req, res) => {
  try {
    const { chat_id, sender_id, content } = req.body;

    const result = await pool.query(
      `INSERT INTO messages
      (chat_id, sender_id, content)
      VALUES ($1, $2, $3)
      RETURNING *`,
      [chat_id, sender_id, content]
    );

    res.json({
      message: "Message sent successfully",
      data: result.rows[0]
    });

  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Message sending failed" });
  }
});

app.get("/message/:chat_id", async (req, res) => {
  try {
    const { chat_id } = req.params;

    const result = await pool.query(
      `SELECT * FROM messages
       WHERE chat_id = $1
       ORDER BY created_at ASC`,
      [chat_id]
    );

    res.json(result.rows);

  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Failed to fetch messages" });
  }
});

app.get("/chats/:user_id", async (req, res) => {
  try {
    const { user_id } = req.params;

    const result = await pool.query(
      `SELECT
        c.*,
        CASE
          WHEN c.user1 = $1 THEN u2.name
          ELSE u1.name
        END AS other_user_name,
        m.content AS last_message,
        m.created_at AS last_message_at
       FROM chats c
       LEFT JOIN users u1 ON u1.id = c.user1
       LEFT JOIN users u2 ON u2.id = c.user2
       LEFT JOIN LATERAL (
         SELECT content, created_at
         FROM messages
         WHERE chat_id = c.id
         ORDER BY created_at DESC
         LIMIT 1
       ) m ON true
       WHERE c.user1 = $1 OR c.user2 = $1
       ORDER BY m.created_at DESC NULLS LAST, c.id DESC`,
      [user_id]
    );

    res.json(result.rows);
  } catch (err) {
    console.error(err.message);
    res.status(500).json({ message: "Failed to fetch chats" });
  }
});

app.post("/create-chat", async (req, res) => {

  try {

    const { user1, user2 } = req.body;

    // check existing chat
    const firstUser = Math.min(Number(user1), Number(user2));
    const secondUser = Math.max(Number(user1), Number(user2));

    const existingChat = await pool.query(
      `SELECT * FROM chats
       WHERE user1 = $1 AND user2 = $2`,
      [firstUser, secondUser]
    );

    if (existingChat.rows.length > 0) {

      return res.json(existingChat.rows[0]);

    }

    // create new chat
    const result = await pool.query(
      `INSERT INTO chats (user1, user2)
       VALUES ($1, $2)
       RETURNING *`,
      [firstUser, secondUser]
    );

    res.json(result.rows[0]);

  } catch (err) {

    console.error(err.message);

    res.status(500).json({ message: "Chat creation failed" });
  }

});
app.listen(5000, () => {
  console.log("Server running on port 5000");
});
