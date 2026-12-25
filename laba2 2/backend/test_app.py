import unittest
from unittest.mock import patch
from app import app

class NotesTests(unittest.TestCase):
    def setUp(self):
        self.client = app.test_client()

    def test_empty_note(self):
        self.assertEqual(self.client.post("/api/notes", json={"content": "  "}).status_code, 400)

    def test_invalid_json(self):
        self.assertEqual(self.client.post("/api/notes", json=["not an object"]).status_code, 400)
        self.assertEqual(self.client.post("/api/notes", json={"content": 42}).status_code, 400)

    def test_long_note(self):
        self.assertEqual(self.client.post("/api/notes", json={"content": "x" * 501}).status_code, 400)

    def test_create_note(self):
        with patch("app.get_connection") as connection:
            db = connection.return_value.__enter__.return_value
            db.execute.return_value.fetchone.return_value = {"id": 1, "content": "Lab3"}
            result = self.client.post("/api/notes", json={"content": "Lab3"})
            self.assertEqual(result.status_code, 201)
            self.assertEqual(result.json["content"], "Lab3")
            self.assertEqual(db.execute.call_args.args[1], ("Lab3",))

    def test_list_notes(self):
        with patch("app.get_connection") as connection:
            db = connection.return_value.__enter__.return_value
            db.execute.return_value.fetchall.return_value = [{"id": 1, "content": "Lab3"}]
            result = self.client.get("/api/notes")
            self.assertEqual(result.status_code, 200)
            self.assertEqual(result.json[0]["content"], "Lab3")

    def test_health(self):
        with patch("app.get_connection"):
            result = self.client.get("/api/health")
            self.assertEqual(result.status_code, 200)
            self.assertEqual(result.json["database"], "connected")
            self.assertIn("X-Backend-ID", result.headers)
        with patch("app.get_connection", side_effect=RuntimeError("DB down")):
            self.assertEqual(self.client.get("/api/health").status_code, 503)

    def test_pipeline_demo(self):
        # Для демонстрации красного CI намеренно замените ожидаемый 200 на 500.
        with patch("app.get_connection"):
            result = self.client.get("/api/health")
            self.assertEqual(result.status_code, 200)

if __name__ == "__main__":
    unittest.main()
