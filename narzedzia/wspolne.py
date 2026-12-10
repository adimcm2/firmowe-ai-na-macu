"""Shared helpers for the tools container: gateway address, demo team keys, chat and admin calls (stdlib only)."""
import json
import os
import time
import urllib.error
import urllib.request

BRAMA = os.environ.get("BRAMA_URL", "http://127.0.0.1:4000").rstrip("/")
SHARED = os.environ.get("WSPOLNE_DIR", "/wspolne")
PRESIDIO_URL_DEFAULT = "http://presidio:5002"
# Demo team keys: public on purpose, they only work on 127.0.0.1:4000 of your own computer.
KLUCZE = {"sprzedaz": "sk-demo-sprzedaz-0001", "obsluga": "sk-demo-obsluga-0002", "zarzad": "sk-demo-zarzad-0003",
          "kadry": "sk-demo-kadry-0004", "budzet": "sk-demo-budzet-0005"}   # LiteLLM wants 16+ characters
B, R, G, Y, X = "\033[1m", "\033[31m", "\033[32m", "\033[33m", "\033[0m"


def _error_text(raw):
    try:
        err = json.loads(raw).get("error", raw)
        if isinstance(err, dict):
            err = err.get("message", err)
        return str(err)
    except Exception:
        return raw


def chat(key, model, content, max_tokens=2000):
    """One chat request. Returns (http status, reply or error text, seconds, cost in $)."""
    body = {"model": model, "messages": [{"role": "user", "content": content}], "max_tokens": max_tokens,
            "reasoning_effort": "low"}
    req = urllib.request.Request(BRAMA + "/v1/chat/completions", method="POST", data=json.dumps(body).encode(),
                                 headers={"Authorization": "Bearer " + key, "Content-Type": "application/json"})
    t = time.time()
    try:
        with urllib.request.urlopen(req, timeout=300) as r:
            out = json.loads(r.read())
            cost = float(r.headers.get("x-litellm-response-cost") or 0)
            return r.status, out["choices"][0]["message"].get("content") or "", time.time() - t, cost
    except urllib.error.HTTPError as e:
        return e.code, _error_text(e.read().decode())[:400], time.time() - t, 0.0
    except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
        return 0, f"Brama nie odpowiada ({BRAMA}): {e}", time.time() - t, 0.0


def post_json(path, key, body):
    """Raw POST to the gateway. Returns (status, text)."""
    req = urllib.request.Request(BRAMA + path, method="POST", data=json.dumps(body).encode(),
                                 headers={"Authorization": "Bearer " + key, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()
    except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
        return 0, str(e)


def admin(method, path, body=None):
    """Admin call with the master key. Returns (status, parsed JSON or error text)."""
    key = os.environ.get("LITELLM_MASTER_KEY", "")
    req = urllib.request.Request(BRAMA + path, method=method,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + key, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read() or b"null")
    except urllib.error.HTTPError as e:
        return e.code, _error_text(e.read().decode())[:300]
