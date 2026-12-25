import unittest
from unittest.mock import patch
from app import app


class NotesTests(unittest.TestCase):
    def setUp(self):
        self.client = app.test_client()

    def test_empty_note(self):
        response = self.client.post(
            "/api/notes", json={"content": "  "}
        )
        self.assertEqual(response.status_code, 400)

    def test_invalid_json(self):
        response = self.client.post(
            "/api/notes", json=["not an object"]
        )
        self.assertEqual(response.status_code, 400)

        response = self.client.post(
            "/api/notes", json={"content": 42}
        )
        self.assertEqual(response.status_code, 400)

    def test_long_note(self):
        response = self.client.post(
            "/api/notes", json={"content": "x" * 501}
        )
        self.assertEqual(response.status_code, 400)

    def test_create_note(self):
        with patch("app.get_connection") as connection:
            db = connection.return_value.__enter__.return_value
            db.execute.return_value.fetchone.return_value = {
                "id": 1,
                "content": "Lab3"
            }
            response = self.client.post(
                "/api/notes", json={"content": "Lab3"}
            )
            self.assertEqual(response.status_code, 201)
            self.assertEqual(response.json["content"], "Lab3")

    def test_list_notes(self):
        with patch("app.get_connection") as connection:
            db = connection.return_value.__enter__.return_value
            db.execute.return_value.fetchall.return_value = [
                {"id": 1, "content": "Lab3"}
            ]
            response = self.client.get("/api/notes")
            self.assertEqual(response.status_code, 200)
            self.assertEqual(response.json[0]["content"], "Lab3")

    def test_health(self):
        with patch("app.get_connection"):
            response = self.client.get("/api/health")
            self.assertEqual(response.status_code, 200)
            self.assertEqual(response.json["database"], "connected")

    def test_pipeline_demo(self):
        with patch("app.get_connection"):
            response = self.client.get("/api/health")
            self.assertEqual(response.status_code, 200)


if __name__ == "__main__":
    unittest.main()

