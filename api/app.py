"""Guestbook API: tiny on purpose. Python standard library + psycopg2 only.

GET  /api/health   -> {"status": "ok"}
GET  /api/entries  -> latest 50 entries
POST /api/entries  -> {"name": "...", "message": "..."}
"""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import psycopg2

DB = {
    "host": os.environ["DB_HOST"],
    "dbname": os.environ.get("DB_NAME", "guestbook"),
    "user": os.environ.get("DB_USER", "guestbook_app"),  # the least-privilege role
    "password": os.environ["DB_PASSWORD"],
    "sslmode": "require",  # encrypted connection to RDS
    "connect_timeout": 5,
}
MAX_NAME, MAX_MESSAGE, MAX_BODY = 80, 500, 2048


def run(sql, params=(), fetch=False):
    conn = psycopg2.connect(**DB)
    try:
        with conn, conn.cursor() as cur:
            # %s placeholders: the driver sends the values separately from the SQL text,
            # so whatever a user types can never become SQL. This is what stops SQL injection.
            cur.execute(sql, params)
            return cur.fetchall() if fetch else None
    finally:
        conn.close()


class Handler(BaseHTTPRequestHandler):
    def send_json(self, status, body):
        data = json.dumps(body, default=str).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/api/health":
            return self.send_json(200, {"status": "ok"})
        if self.path == "/api/entries":
            try:
                rows = run(
                    "SELECT name, message, created_at FROM entries "
                    "ORDER BY created_at DESC LIMIT 50",
                    fetch=True,
                )
            except psycopg2.Error as e:
                print(f"db error: {e}", flush=True)
                return self.send_json(503, {"error": "database unavailable"})
            return self.send_json(
                200, [{"name": n, "message": m, "created_at": c} for n, m, c in rows]
            )
        self.send_json(404, {"error": "not found"})

    def do_POST(self):
        if self.path != "/api/entries":
            return self.send_json(404, {"error": "not found"})
        try:
            length = int(self.headers.get("Content-Length", 0))
            if length > MAX_BODY:
                return self.send_json(413, {"error": "too large"})
            body = json.loads(self.rfile.read(length))
            name = str(body.get("name", "")).strip()[:MAX_NAME]
            message = str(body.get("message", "")).strip()[:MAX_MESSAGE]
        except (ValueError, AttributeError):
            return self.send_json(400, {"error": "send JSON with name and message"})
        if not name or not message:
            return self.send_json(400, {"error": "name and message are required"})
        try:
            run("INSERT INTO entries (name, message) VALUES (%s, %s)", (name, message))
        except psycopg2.Error as e:
            print(f"db error: {e}", flush=True)
            return self.send_json(503, {"error": "database unavailable"})
        self.send_json(201, {"status": "saved"})

    def log_message(self, fmt, *args):
        # One line per request, collected by systemd's journal.
        print(f"{self.address_string()} {fmt % args}", flush=True)


if __name__ == "__main__":
    print("guestbook api listening on :8080", flush=True)
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
