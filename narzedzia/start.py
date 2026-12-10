"""Entry point of the tools container: docker compose run --rm narzedzia <polecenie> [argumenty]."""
import sys

CMDS = "pokaz <krok> | sprawdz | klucze | test | pomoc"


def main(argv):
    cmd, rest = (argv[0], argv[1:]) if argv else ("pomoc", [])
    if cmd == "test":
        import pytest
        return pytest.main(["-q", "/app/test_sprawdz.py", "/app/test_przebieg.py", "/app/test_bramy.py", *rest])
    if cmd == "klucze":
        import klucze
        return klucze.main()
    if cmd == "sprawdz":
        import sprawdz
        return sprawdz.main()
    if cmd == "pokaz":
        import pokaz
        return pokaz.main(rest)
    print(f"Polecenia: {CMDS}\nPrzykład: docker compose run --rm narzedzia pokaz dane")
    return 0 if cmd == "pomoc" else 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
