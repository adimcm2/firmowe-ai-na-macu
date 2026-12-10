"""Teams, demo keys and budgets. Idempotent: run as often as you like (docker compose run --rm narzedzia klucze)."""
from wspolne import KLUCZE, admin

CLOUD = ["chmura-podglad", "chmura-gpt"]
TEAMS = {
    #  alias      budżet $/30 dni, zapytań/min, modele
    "sprzedaz": (50, 60, ["lokalny"] + CLOUD),
    "obsluga": (20, 5, ["lokalny"]),                                   # tylko lokalnie: chmura → odmowa
    "zarzad": (200, 120, ["lokalny"] + CLOUD + ["chmura-claude"]),
    "kadry": (30, 30, ["lokalny"] + CLOUD),                            # PESEL, konto, karta nie wychodzą
}


def ensure_key(alias, value, body, say):
    code, _ = admin("GET", f"/key/info?key={value}")
    if code == 200:
        admin("POST", "/key/update", {"key": value, **body})
        say(f"= klucz {alias}: zaktualizowany")
        return True
    code, res = admin("POST", "/key/generate", {"key_alias": alias, "key": value, **body})
    say(f"+ klucz {alias}" if code == 200 else f"! klucz {alias}: HTTP {code} {res}")
    return code == 200


def main(quiet=False):
    say = (lambda *_: None) if quiet else print
    code, teams = admin("GET", "/team/list")
    if code != 200:
        print(f"Brama odmówiła listy zespołów (HTTP {code}): sprawdź LITELLM_MASTER_KEY w .env.")
        return 1
    existing = {t["team_alias"]: t["team_id"] for t in teams}
    for alias, (budget, rpm, models) in TEAMS.items():
        body = {"team_alias": alias, "max_budget": budget, "budget_duration": "30d", "rpm_limit": rpm, "models": models}
        if alias in existing:
            admin("POST", "/team/update", {"team_id": existing[alias], **body})
            say(f"= zespół {alias}: zaktualizowany")
        else:
            code, res = admin("POST", "/team/new", body)
            if code != 200:
                print(f"! zespół {alias}: HTTP {code} {res}")
                return 1
            existing[alias] = res["team_id"]
            say(f"+ zespół {alias}: budżet ${budget}/30 dni, {rpm} zapytań/min")
    ok = all([ensure_key(a, KLUCZE[a], {"team_id": existing[a], "models": m, "max_budget": b,
                                       "budget_duration": "30d", "rpm_limit": r}, say)
             for a, (b, r, m) in TEAMS.items()])
    # Budget demo: a key that runs out after a few cloud calls ($0.002).
    ok &= ensure_key("demo-budzet", KLUCZE["budzet"], {"team_id": existing["sprzedaz"], "models": ["chmura-podglad"],
                                                        "max_budget": 0.002, "budget_duration": "30d"}, say)
    say("\nKlucze zespołów (działają tylko na http://127.0.0.1:4000 tego komputera):")
    for a, k in KLUCZE.items():
        say(f"  {a:<9} {k}")
    return 0 if ok else 1
