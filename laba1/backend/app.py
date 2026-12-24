import os
from flask import Flask, jsonify, request
import psycopg
from psycopg.rows import dict_row

app = Flask(__name__, static_folder=None)

@app.after_request
def identify_backend(response):
    response.headers["X-Backend-ID"] = os.getenv("INSTANCE_ID", "backend")
    return response

DATABASE_URL = os.getenv(
    "DATABASE_URL",
    "postgresql://labuser:labpass@localhost:5432/labdb"
)

def get_connection():
    return psycopg.connect(DATABASE_URL, row_factory=dict_row)

def init_db():
    # Retry a little while PostgreSQL starts in Docker Compose.
    import time
    last_error = None
    for _ in range(30):
        try:
            with get_connection() as conn:
                # Serialize schema initialization when two replicas start together.
                conn.execute("SELECT pg_advisory_xact_lock(3241)")
                conn.execute("""
                    CREATE TABLE IF NOT EXISTS notes (
                        id BIGSERIAL PRIMARY KEY,
                        content TEXT NOT NULL,
                        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                    )
                """)
            return
        except Exception as exc:
            last_error = exc
            time.sleep(1)
    raise last_error

@app.get("/api/health")
def health():
    try:
        with get_connection() as conn:
            conn.execute("SELECT 1")
        return jsonify(status="ok", database="connected")
    except Exception:
        return jsonify(status="error", database="unavailable"), 503

@app.get("/api/notes")
def list_notes():
    with get_connection() as conn:
        rows = conn.execute(
            "SELECT id, content, created_at FROM notes ORDER BY id DESC"
        ).fetchall()
    return jsonify(rows)

@app.post("/api/notes")
def create_note():
    data = request.get_json(silent=True)
    if not isinstance(data, dict) or not isinstance(data.get("content"), str):
        return jsonify(error="Введите текст заметки."), 400
    content = data["content"].strip()
    if not content:
        return jsonify(error="Введите текст заметки."), 400
    if len(content) > 500:
        return jsonify(error="Максимальная длина — 500 символов."), 400

    with get_connection() as conn:
        note = conn.execute(
            "INSERT INTO notes (content) VALUES (%s) "
            "RETURNING id, content, created_at",
            (content,)
        ).fetchone()
    return jsonify(note), 201

if __name__ == "__main__":
    init_db()
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "5000")), debug=False)
