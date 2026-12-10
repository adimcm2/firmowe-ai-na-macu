"""Pricing tool test (python3 -m pytest asystent/test_wycena.py, or plain: python3 asystent/test_wycena.py)."""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def run(*args):
    env = dict(os.environ, WYCENA_DATA="2026-12-10")
    return subprocess.run([sys.executable, os.path.join(HERE, "narzedzia", "wycena.py"), *args],
                          capture_output=True, text=True, env=env)


def test_offer_for_k003_matches_reference_amounts():
    out = run("K003", "MBA13-M5:8", "ACB-MBA:8", "SVC-WDROZ:8").stdout
    assert "Razem netto: 50 264,24 zł" in out
    assert "Razem brutto: 61 825,02 zł" in out
    assert "Oferta ważna do: 2026-12-24" in out


def test_renewal_picks_items_from_order_history():
    out = run("K003", "--odnowienie").stdout
    assert "Z-2023-014" in out
    assert "| MBA13-M5 |" in out and "| ACB-MBA |" in out and "| SVC-WDROZ |" in out
    assert "Razem brutto: 61 825,02 zł" in out


def test_offer_names_signer_addressee_and_delivery_time():
    out = run("K003", "--odnowienie").stdout
    assert "Podpis pod ofertą (opiekun handlowy): Marta Zielińska" in out
    assert "Adresat oferty (osoba kontaktowa u klienta): Anna Nowak" in out
    assert "Termin dostawy całego zamówienia: 10 dni roboczych" in out   # 8 ordered, 5 in stock


def test_offer_names_the_file_to_save_it_in():
    out = run("K003", "--odnowienie").stdout
    assert out.rstrip().endswith("Zapisz tę ofertę w pliku: oferty/K003-oferta.md")


def test_delivery_is_short_when_everything_is_in_stock():
    out = run("K003", "MBA13-M5:5").stdout
    assert "Termin dostawy całego zamówienia: 2 dni roboczych" in out


def test_renewal_without_old_computers_says_so():
    r = run("K006", "--odnowienie")
    assert r.returncode == 0 and "Brak komputerów starszych niż 3 lata" in r.stdout


def test_unknown_client_is_an_error():
    r = run("K999", "MBA13-M5:1")
    assert r.returncode != 0


if __name__ == "__main__":
    test_offer_for_k003_matches_reference_amounts()
    test_renewal_picks_items_from_order_history()
    test_offer_names_signer_addressee_and_delivery_time()
    test_offer_names_the_file_to_save_it_in()
    test_delivery_is_short_when_everything_is_in_stock()
    test_renewal_without_old_computers_says_so()
    test_unknown_client_is_an_error()
    print("ok")
