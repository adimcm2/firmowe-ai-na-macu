"""Co zapisał Phoenix, po polsku: krótki opis zapytań i kroków asystenta z linkiem do widoku w przeglądarce.

Phoenix ma interfejs po angielsku i szeroką tabelę. Tutaj te same dane (odczytane z jego API) są wypisane w Terminalu,
a link otwiera dokładnie to jedno zapytanie albo tę jedną rozmowę.
"""
import json
import os
import time
import urllib.error
import urllib.request
from datetime import datetime

from wspolne import B, G, R, X

API = os.environ.get("PHOENIX_URL", "http://127.0.0.1:6006").rstrip("/")   # adres widziany przez ten program
WWW = "http://localhost:6006"                                              # adres w przeglądarce na tym Macu
PROJEKT = "firmowe-ai"
MASK = "metadata.spend_logs_metadata.zamaskowano."


def skroc(text, n):
    text = " ".join(str(text).split())
    return text if len(text) <= n else text[:n - 1] + "…"


def sekundy(s):
    try:
        return (datetime.fromisoformat(s["end_time"]) - datetime.fromisoformat(s["start_time"])).total_seconds()
    except (KeyError, TypeError, ValueError):
        return 0.0


def kto(a):
    team, key = a.get("litellm.team_alias") or "?", a.get("litellm.key_alias")
    return f"zespół {team}" + (f" (klucz {key})" if key and key != team else "")


def blad(a):
    """Gateway error message without the Python dict wrapping."""
    msg = str(a.get("error.message") or "")
    for mark in ("'error': '", "'error': \""):
        if mark in msg:
            msg = msg.split(mark, 1)[1]
            for end in ("', '", "\", '", "'}", "\"}"):
                msg = msg.split(end, 1)[0]
    return skroc(msg, 150)


def opis_zapytania(s):
    """Lines describing one request (root span)."""
    a = s["attributes"]
    head = f"{kto(a)} → model {a.get('llm.model_name') or '?'}"
    link = f"     {WWW}/redirects/traces/{s['context']['trace_id']}"
    if s.get("status_code") == "ERROR":
        return [f"  {R}✗{X} {head}: zatrzymane przez bramę, model nic nie dostał", f"     powód: {blad(a)}", link]
    tokens = a.get("llm.token_count.total")
    lines = [f"  {G}✓{X} {head} · {sekundy(s):.1f} s" + (f" · {tokens} tokenów" if tokens else "")]
    masked = sorted((k[len(MASK):], v) for k, v in a.items() if k.startswith(MASK))
    if masked:
        lines.append("     ukryte dane: " + ", ".join(f"{k} {v}" for k, v in masked))
    if a.get("input.value"):
        lines.append(f"     do modelu poszło: {skroc(a['input.value'], 110)}")
    return lines + [link]


def ostatnia_wiadomosc(a):
    idx = [int(k.split(".")[2]) for k in a if k.startswith("llm.input_messages.") and k.endswith(".message.role")]
    if not idx:
        return "", ""
    p = f"llm.input_messages.{max(idx)}.message."
    return a.get(p + "role", ""), a.get(p + "content", "")


def narzedzia_z_odpowiedzi(a):
    out, i = [], 0
    while True:
        p = f"llm.output_messages.0.message.tool_calls.{i}.tool_call.function."
        if p + "name" not in a:
            return out
        try:
            args = json.loads(a.get(p + "arguments") or "{}")
            args = ", ".join(f"{k}: {skroc(v, 60)}" for k, v in args.items())
        except (ValueError, AttributeError):
            args = skroc(a.get(p + "arguments"), 80)
        out.append(f"{a[p + 'name']} ({args})")
        i += 1


def kroki_sesji(spans, session_id):
    """Lines describing one assistant conversation: every model call, the tool it asked for and what came back."""
    steps = sorted((s for s in spans if s.get("parent_id") is None and s["attributes"].get("session.id") == session_id
                    and not ostatnia_wiadomosc(s["attributes"])[1].startswith("Here is the first message")),
                   key=lambda s: s["start_time"])
    if not session_id or not steps:
        return ["  Phoenix nie zapisał jeszcze żadnej rozmowy z asystentem. Zadaj pytanie w opencode (menu: a),",
                "  wyjdź z niego i spróbuj ponownie."]
    lines, n = [], 0
    for s in steps:
        a = s["attributes"]
        role, content = ostatnia_wiadomosc(a)
        if role == "user":
            lines.append(f"{B}Pytanie pracownika:{X} {skroc(content, 200)}")
        n += 1
        got = f"dostał wynik: {skroc(content, 110)}" if role == "tool" else "dostał pytanie"
        lines.append(f"  {B}Krok {n}{X} ({sekundy(s):.1f} s) model {got}")
        if s.get("status_code") == "ERROR":
            lines.append(f"     {R}✗{X} brama zatrzymała zapytanie: {blad(a)}")
            continue
        tools = narzedzia_z_odpowiedzi(a)
        for t in tools:
            lines.append(f"     → model prosi o narzędzie {t}")
        if not tools:
            lines.append(f"     → model odpowiada pracownikowi: {skroc(a.get('output.value', ''), 200)}")
    word = "zapytanie" if n == 1 else "zapytania" if n < 5 else "zapytań"
    a = steps[0]["attributes"]
    lines.append(f"  Razem: {n} {word} do modelu {a.get('llm.model_name') or '?'}, {kto(a)}. Narzędzia uruchamia opencode,")
    lines.append("  a nie model: model tylko o nie prosi, a opencode sprawdza, czy ma na to pozwolenie.")
    lines.append(f"  Ta rozmowa w Phoenix: {WWW}/redirects/sessions/{session_id}")
    return lines


def pobierz(limit=300):
    """Newest spans of the project from the Phoenix API ([] when Phoenix does not answer)."""
    try:
        with urllib.request.urlopen(f"{API}/v1/projects/{PROJEKT}/spans?limit={limit}", timeout=10) as r:
            return json.loads(r.read()).get("data", [])
    except (urllib.error.URLError, TimeoutError, ConnectionError, ValueError):
        return []


def zapytania_od(since, expected, wait=15):
    """Root spans started after `since` (epoch seconds). The gateway sends them in batches, so wait a few seconds."""
    deadline = time.time() + wait
    while True:
        found = sorted((s for s in pobierz() if s.get("parent_id") is None
                        and datetime.fromisoformat(s["start_time"]).timestamp() >= since),
                       key=lambda s: s["start_time"])
        if len(found) >= expected or time.time() >= deadline:
            return found
        time.sleep(2)


def pokaz_zapytania(since, expected):
    found = zapytania_od(since, expected)
    print(f"{B}Co zapisał Phoenix{X} (link otwiera to jedno zapytanie: w Terminalu Cmd + dwuklik):")
    if not found:
        print(f"  Jeszcze nic. Otwórz {WWW}, projekt {PROJEKT}, i odśwież stronę za kilka sekund.\n")
        return
    for s in found:
        print("\n".join(opis_zapytania(s)))
    print()


def pokaz_asystenta():
    spans = pobierz(1000)
    sessions = [s for s in spans if s.get("parent_id") is None and s["attributes"].get("session.id")]
    last = max(sessions, key=lambda s: s["start_time"])["attributes"]["session.id"] if sessions else None
    print(f"{B}Ostatnia rozmowa z asystentem, krok po kroku (zapis z Phoenix):{X}")
    print("\n".join(kroki_sesji(spans, last)) + "\n")
