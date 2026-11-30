"""A tiny fake Ollama server for testing the n8n workflow without a real model.

Run:  python tests/mock_ollama.py   (listens on 127.0.0.1:11434)
It answers POST /api/generate with a fixed, valid JSON answer.
Stop the real Ollama first, because both use port 11434.
"""
import json
from http.server import BaseHTTPRequestHandler, HTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        request = json.loads(self.rfile.read(length) or b"{}")
        text = request.get("prompt", "").split("Review:")[-1].lower()
        negative = any(w in text for w in ("late", "broken", "refund", "worst", "damaged"))
        answer = {
            "sentiment": "negative" if negative else "positive",
            "category": "delivery" if "late" in text else "product_quality",
            "urgent": negative,
            "summary": "Mock summary of the review.",
            "reply": "Thank you for your feedback. We will look into it.",
        }
        body = json.dumps({
            "model": request.get("model", "mock"),
            "response": json.dumps(answer),
            "done": True,
            "total_duration": 1_500_000_000,
        }).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        print("mock-ollama:", fmt % args)


if __name__ == "__main__":
    print("Mock Ollama on http://127.0.0.1:11434")
    HTTPServer(("127.0.0.1", 11434), Handler).serve_forever()
