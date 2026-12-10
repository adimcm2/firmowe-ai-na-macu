"""Health check of the whole kit: docker compose run --rm narzedzia sprawdz
Exit code 0 = everything works; otherwise a list of what to fix, in plain Polish. Costs nothing (no paid routes)."""
import json
import os
import urllib.request

from wspolne import B, G, KLUCZE, PRESIDIO_URL_DEFAULT, R, X, Y, admin, chat


def opisz_lokalny(code, text):
    """Turn the gateway's answer for route `lokalny` into (ok, message for the participant)."""
    low = text.lower()
    if code == 200:
        return True, "model lokalny odpowiada"
    if "memory guard" in low or "memory ceiling" in low or "does not fit" in low:
        return False, ("modelowi zabrakło pamięci: zmniejsz pamięć Dockera do 4 GB (Docker Desktop → Settings → Resources) "
                       "i ustaw w oMLX poziom rezerwy „Aggressive” (panel oMLX → Settings → Reserve level). "
                       "Zrobi to za Ciebie: ./instaluj.sh --etap 2, potem --etap 5")
    if "api key" in low or "authentication" in low or code == 401:
        return False, ("oMLX odrzuca klucz: wpisz w .env OMLX_API_KEY taki jak w oMLX (panel http://127.0.0.1:8000/admin → Settings), "
                       "potem: docker compose up -d")
    if "does not exist" in low or "not found" in low or "no model" in low or code == 404:
        return False, ("oMLX działa, ale nie ma modelu z .env: sprawdź LOKALNY_MODEL (nazwa dokładnie jak w oMLX) "
                       "i czy model jest pobrany, potem: docker compose up -d")
    if "connect" in low or "timed out" in low or "timeout" in low or code in (0, 500, 502, 503):
        return False, ("model lokalny nie odpowiada: uruchom oMLX i wczytaj model; sprawdź OMLX_PORT w .env "
                       "(domyślnie 8000)")
    return False, f"model lokalny zwrócił błąd HTTP {code}: {text[:160]}"


def _get(url):
    try:
        with urllib.request.urlopen(url, timeout=5) as r:
            return r.status
    except Exception:
        return 0


def main():
    problems = []

    def row(ok, name, msg):
        print(f"  {G + '✓' if ok else R + '✗'}{X} {B}{name:<15}{X} {msg}")
        if not ok:
            problems.append(f"{name}: {msg}")

    print(f"{B}Sprawdzam zestaw…{X}")
    code, _ = admin("GET", "/health/liveliness")
    row(code == 200, "brama (LiteLLM)", "działa na http://127.0.0.1:4000" if code == 200 else "nie odpowiada: docker compose up -d")
    if code != 200:
        return 1
    p = _get(os.environ.get("PRESIDIO_URL", PRESIDIO_URL_DEFAULT) + "/health")
    row(p == 200, "ochrona danych", "Presidio gotowe" if p == 200 else "Presidio jeszcze się uruchamia (ok. minuty) albo nie działa")
    row(_get("http://podglad:8098/v1/models") == 200, "podgląd chmury", "działa")
    ph = _get("http://phoenix:6006/") == 200
    row(ph, "Phoenix", "http://localhost:6006" if ph else "nie odpowiada")
    code, info = admin("GET", f"/key/info?key={KLUCZE['zarzad']}")
    row(code == 200, "klucze zespołów", "założone" if code == 200 else "brak: docker compose run --rm narzedzia klucze")
    if code == 200:
        ok, msg = opisz_lokalny(*chat(KLUCZE["zarzad"], "lokalny", "Odpowiedz jednym słowem: działa?", 300)[:2])
        row(ok, "model lokalny", msg)
        code, text, _, _ = chat(KLUCZE["zarzad"], "chmura-podglad", "Test: Jan Kowalski, PESEL 44051401458.")
        masked = code == 200 and "44051401458" in text and "⟨PESEL_1⟩" in text
        row(masked, "ukrywanie danych", "PESEL i nazwisko ukryte przed chmurą" if masked else f"HTTP {code}: {text[:160]}")
    for name in ("OPENAI_API_KEY", "ANTHROPIC_API_KEY"):
        print(f"  {Y}·{X} {name} {'ustawiony' if os.environ.get(name, 'brak-klucza') != 'brak-klucza' else 'nie ustawiony (model chmurowy jest opcjonalny)'}")
    if problems:
        print(f"\n{R}{B}Do poprawienia:{X}\n  " + "\n  ".join(problems))
        return 1
    print(f"\n{G}{B}Wszystko działa.{X} Pokazy i adresy paneli: ./instaluj.sh --menu, przewodnik: docs/przewodnik.md")
    return 0
