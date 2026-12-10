"""Stand-in for a cloud provider: answers every chat request with exactly the messages it received.

Behind LiteLLM it is the route `chmura-podglad`, so the same masking applies as for real cloud models.
On stage it answers the question "what does the provider actually get?". Masking tokens come back as ⟨PESEL_1⟩
(not [PESEL_1]), otherwise LiteLLM would swap the real values back in on the way out. Each request is also written,
whole, to $WSPOLNE_DIR/ostatnie.json (overwritten each time), so it can be shown after the fact.
OpenAI shape only, stdlib only. Runs in its own container on :8098 (reachable only inside the compose network).
"""
import json
import os
import re
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("PODGLAD_PORT", "8098"))
LAST = os.path.join(os.environ.get("WSPOLNE_DIR", "/wspolne"), "ostatnie.json")


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body):
        raw = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path.rstrip("/").endswith("/models"):
            return self._send(200, {"object": "list", "data": [{"id": "podglad", "object": "model"}]})
        self._send(404, {"error": "not found"})

    def do_POST(self):
        if not self.path.rstrip("/").endswith("/chat/completions"):
            return self._send(404, {"error": "not found"})
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        with open(LAST, "w", encoding="utf-8") as f:
            json.dump(body, f, ensure_ascii=False, indent=2)
        seen = "\n".join(
            f"[{m.get('role')}] {m.get('content') if isinstance(m.get('content'), str) else json.dumps(m.get('content'), ensure_ascii=False)}"
            for m in body.get("messages", [])
        )
        # The gateway puts the real values back into the reply (brama/maskowanie.py); tokens shown as ⟨…⟩ survive that,
        # so the audience sees what the provider got. ostatnie.json keeps the exact [...] form.
        text = "Dostawca chmurowy otrzymał:\n" + re.sub(r"\[([A-Z]+_\d+)\]", r"⟨\1⟩", seen)
        # Second part: the provider "answers" using its tokens, as a real model would. LiteLLM restores them,
        # so this line reaches the employee with the real data: the round trip of reversible masking.
        last_user = next((m.get("content") for m in reversed(body.get("messages", []))
                          if m.get("role") == "user" and isinstance(m.get("content"), str)), "")
        if re.search(r"\[[A-Z]+_\d+\]", last_user):
            text += "\n\nOdpowiedź dostawcy wraca do pracownika z prawdziwymi danymi:\n" + last_user
        rid = "podglad-" + uuid.uuid4().hex[:12]  # unique per request: LiteLLM keys its request log on this id
        if body.get("stream"):
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.end_headers()
            chunk = {"id": rid, "object": "chat.completion.chunk", "created": int(time.time()), "model": "podglad",
                     "choices": [{"index": 0, "delta": {"role": "assistant", "content": text}, "finish_reason": None}]}
            self.wfile.write(f"data: {json.dumps(chunk, ensure_ascii=False)}\n\n".encode())
            chunk["choices"][0] = {"index": 0, "delta": {}, "finish_reason": "stop"}
            self.wfile.write(f"data: {json.dumps(chunk)}\n\ndata: [DONE]\n\n".encode())
            return
        n = len(text.split())
        self._send(200, {
            "id": rid, "object": "chat.completion", "created": int(time.time()), "model": "podglad",
            "choices": [{"index": 0, "message": {"role": "assistant", "content": text}, "finish_reason": "stop"}],
            "usage": {"prompt_tokens": n, "completion_tokens": n, "total_tokens": 2 * n},
        })

    def log_message(self, *args):  # no request contents in logs
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
