"""Offer pricing for the sales assistant demo: the model picks products, this script does the arithmetic.
Usage:  python3 narzedzia/wycena.py <client id> <code>:<qty> [<code>:<qty> ...]
        python3 narzedzia/wycena.py K003 MBA13-M5:8 ACB-MBA:8 SVC-WDROZ:8
        python3 narzedzia/wycena.py K003 --odnowienie     (picks renewal items from the order history by the rules)
Reads dane/*.csv, applies dane/zasady-ofert.md (discount tiers, 10+ computers, services without discount,
stock and lead time), prints a Markdown table. Stdlib only; dates relative to today (or WYCENA_DATA=YYYY-MM-DD).
"""
import csv
import datetime
import os
import sys

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "dane")
VAT = 0.23
# Renewal rules from dane/zasady-ofert.md: successor model and its AppleCare, by the prefix of the old code.
SUCCESSOR = {"MBA13": ("MBA13-M5", "ACB-MBA"), "MBA15": ("MBA15-M5", "ACB-MBA"), "MBP14": ("MBP14-M5P", "ACB-MBP"),
             "MBP16": ("MBP16-M5M", "ACB-MBP")}


def renewal(client_id, today, products):
    """Computers bought more than 3 years ago -> successor + AppleCare + MDM setup. Returns (items, reasons)."""
    limit = today.replace(year=today.year - 3)
    items, reasons = {}, []
    for o in load("zamowienia.csv"):
        p = products.get(o["kod"])
        if o["klient_id"] != client_id or not p or p["kategoria"] != "komputer":
            continue
        if datetime.date.fromisoformat(o["data"]) >= limit:
            continue
        new = SUCCESSOR.get(o["kod"].rsplit("-", 1)[0])
        if not new:
            continue
        q = int(o["ilosc"])
        for code in (*new, "SVC-WDROZ"):
            items[code] = items.get(code, 0) + q
        reasons.append(f"{o['nr']} ({o['data']}): {q} × {p['nazwa']} → {products[new[0]]['nazwa']}")
    return [f"{k}:{v}" for k, v in items.items()], reasons


def load(name):
    with open(os.path.join(BASE, name), encoding="utf-8") as f:
        return list(csv.DictReader(f, delimiter=";"))


def zl(x):
    return f"{x:,.2f}".replace(",", " ").replace(".", ",") + " zł"


def main(argv):
    if len(argv) < 2:
        sys.exit(__doc__)
    today = datetime.date.fromisoformat(os.environ.get("WYCENA_DATA") or datetime.date.today().isoformat())
    products = {p["kod"]: p for p in load("produkty.csv")}
    clients = {c["id"]: c for c in load("klienci.csv")}
    client = clients.get(argv[0].upper())
    if not client:
        sys.exit(f"Nie ma klienta {argv[0]}. Klienci: " + ", ".join(f"{k} {v['nazwa']}" for k, v in clients.items()))

    since = today - datetime.timedelta(days=365)
    turnover = sum(int(o["ilosc"]) * float(o["cena_netto_pln"]) for o in load("zamowienia.csv")
                   if o["klient_id"] == client["id"] and datetime.date.fromisoformat(o["data"]) > since)
    tier = 5 if turnover > 100000 else 3 if turnover >= 20000 else 0

    args = argv[1:]
    if args == ["--odnowienie"]:
        args, reasons = renewal(client["id"], today, products)
        if not args:
            print(f"Klient: {client['id']} {client['nazwa']}\nBrak komputerów starszych niż 3 lata: nie ma czego odnawiać.")
            return
        print("Odnowienie (zasady: komputery starsze niż 3 lata → następca + AppleCare + wdrożenie):")
        for r in reasons:
            print(f"  - {r}")
        print()
    items = []
    for arg in args:
        code, _, qty = arg.partition(":")
        p = products.get(code.upper())
        if not p:
            sys.exit(f"Nie ma produktu {code}. Kody: " + ", ".join(products))
        if p["status"] != "w sprzedaży":
            sys.exit(f"{p['kod']} ({p['nazwa']}) jest wycofany. Wybierz następcę z bieżącej oferty.")
        items.append((p, int(qty or 1)))

    computers = sum(q for p, q in items if p["kategoria"] == "komputer")
    discount = min(tier + (2 if computers >= 10 else 0), 7)

    print(f"Klient: {client['id']} {client['nazwa']}")
    print(f"Adresat oferty (osoba kontaktowa u klienta): {client['osoba_kontaktowa']}")
    print(f"Podpis pod ofertą (opiekun handlowy): {client['opiekun_handlowy']}")
    print(f"Obrót z 12 mies. (od {since}): {zl(turnover)} → próg {tier}%"
          f"{', +2% za ' + str(computers) + ' komputerów' if computers >= 10 else ''} → rabat {discount}% (bez usług)\n")
    print("| Kod | Produkt | Ilość | Cena netto | Rabat | Wartość netto | Dostawa |")
    print("|---|---|---:|---:|---:|---:|---|")
    net = 0.0
    longest = 2
    for p, q in items:
        d = 0 if p["kategoria"] == "usługa" else discount
        value = round(q * float(p["cena_netto_pln"]) * (1 - d / 100), 2)
        net += value
        lead = "2 dni rob." if int(p["magazyn_szt"]) >= q else f"10 dni rob. (w magazynie {p['magazyn_szt']})"
        longest = 2 if int(p["magazyn_szt"]) >= q and longest == 2 else 10
        print(f"| {p['kod']} | {p['nazwa']} | {q} | {zl(float(p['cena_netto_pln']))} | {d}% | {zl(value)} | {lead} |")
    vat = round(net * VAT, 2)
    print(f"\nRazem netto: {zl(net)}  ·  VAT 23%: {zl(vat)}  ·  Razem brutto: {zl(net + vat)}")
    print(f"Termin dostawy całego zamówienia: {longest} dni roboczych")
    print(f"Oferta ważna do: {today + datetime.timedelta(days=14)}")
    print(f"\nZapisz tę ofertę w pliku: oferty/{client['id']}-oferta.md")


if __name__ == "__main__":
    main(sys.argv[1:])
