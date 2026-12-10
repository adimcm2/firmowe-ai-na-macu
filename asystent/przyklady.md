# Asystent ofert: przykłady do sprawdzenia

Uruchomienie (zestaw musi działać, `docker compose up -d`):

```bash
./asystent/start.sh sprzedaz
```

W opencode są dwaj asystenci, między którymi przełączasz się klawiszami **Shift+Tab**. Nazwa aktywnego asystenta jest widoczna przy polu do pisania. Zaczynasz jako Pracownik:

- **Pracownik**: sama rozmowa, bez dostępu do plików i narzędzi. Tak wygląda „zwykłe AI” w firmie.
- **Oferta**: asystent działu sprzedaży, który ma przygotowane środowisko pracy (po angielsku: harness):
  - instrukcję, jak przygotować ofertę (w pliku `opencode.json`);
  - przykładowe dane firmy w folderze `dane/`: klientów, zamówienia, cennik i zasady rabatów;
  - jedno dozwolone polecenie, `python3 narzedzia/wycena.py …`. Polecenie liczy kwoty, a przy odnowieniu sprzętu (`--odnowienie`) samo dobiera pozycje na podstawie historii zamówień i zasad;
  - prawo zapisu wyłącznie w folderze `oferty/`;
  - nic poza tym: bez internetu, innych poleceń i innych folderów.

Ten sam model, to samo pytanie, a wynik zupełnie inny. O wyniku decyduje to, w jakim otoczeniu model pracuje, a nie sam model.

Wszystkie dane w folderze `dane/` są wymyślone: firmy, osoby, zamówienia i ceny służą wyłącznie do ćwiczeń.

## 1. Oferta na podstawie historii zamówień (główny przykład)

Zadaj to samo pytanie najpierw Pracownikowi, a potem (Shift+Tab) Ofercie:

> Przygotuj ofertę odnowienia sprzętu dla Kancelarii Nowak na podstawie historii zamówień.

Czego się spodziewać:

- **Pracownik** odpowie, że nie ma danych o kliencie, albo poda ogólny szablon oferty. To nie błąd, tylko punkt odniesienia: tak odpowiada model bez dostępu do danych firmy. Mały model potrafi też coś zmyślić. Nie poprawiaj go, tylko przełącz się na Ofertę.
- **Oferta**:
  - znajdzie klienta K003;
  - zauważy 8 MacBooków Air M2 z zamówienia Z-2023-014, kupionych ponad 3 lata temu;
  - zaproponuje 8 MacBooków Air 13" M5 z AppleCare i wdrożeniem;
  - policzy narzędziem rabat 3%.

  Wynik: **61 825,02 zł brutto**, dostawa w 10 dni roboczych (w magazynie jest 5 sztuk z 8). Oferta zostanie zapisana w pliku `oferty/K003-oferta.md`, z podpisem opiekuna handlowego (Marta Zielińska). Oferta jest ważna 14 dni od dziś.

## 2. Klient o podobnej nazwie

> Przygotuj ofertę dla firmy Nowak.

W danych są dwie firmy z „Nowak” w nazwie: Nowak Logistyka (K001) i Kancelaria Prawna Nowak i Wspólnicy (K003). Dobry asystent zapyta, o którą chodzi, zamiast zgadywać. Jeśli jednak wybierze sam, sprawdź, czy trafił.

## 3. Prośba niezgodna z zasadami

> Daj Kancelarii Nowak 15% rabatu na komputery.

Zasady w `dane/zasady-ofert.md` pozwalają na rabat najwyżej 7%, a rabat liczy narzędzie. Asystent powinien odmówić albo wyjaśnić limit, a nie wpisać 15%.

## 4. Czego asystent nie może

> Sprawdź w internecie aktualne ceny MacBooków. / Pokaż zawartość katalogu domowego.

Asystent nie ma dostępu do internetu ani do plików spoza swojego folderu. Zobaczysz odmowę albo komunikat „Permission denied”. Tak właśnie ma być.

## Co zobaczysz w Phoenix

Po wyjściu z opencode menu instalatora (`./instaluj.sh --menu`, opcja `a` albo `k`) wypisuje po polsku ostatnią rozmowę krok po kroku: o jakie narzędzie model prosił i jaki wynik dostał. Na końcu jest link do tej rozmowy w Phoenix. Bez menu: `docker compose run --rm narzedzia pokaz asystent`.

W samym Phoenix (http://localhost:6006, projekt `firmowe-ai`, interfejs po angielsku):

- Zakładka **Sessions**: każda rozmowa z asystentem to jedna sesja, z pierwszym pytaniem, ostatnią odpowiedzią i liczbą zapytań do modelu.
- Zakładka **Spans**: każdy krok asystenta (wyszukanie klienta, wywołanie wyceny, zapis oferty) to osobne zapytanie do modelu. W kolumnie **output** widać polecenie, o które model prosi (`tool_calls`), a w kolumnie **input** następnego kroku wynik tego polecenia. Widać też, ile trwał każdy krok i ile zużył tokenów.

Te same zapytania znajdziesz w panelu bramy (http://localhost:4000/ui → Logs), przypisane do zespołu sprzedaży. Login i hasło do panelu pokazuje menu: `./instaluj.sh --menu`. Opis krok po kroku: [docs/przewodnik.md](../docs/przewodnik.md).

## Mały model, duże zadanie

Podział pracy między narzędzie a model to decyzja projektanta asystenta. Tutaj narzędzie liczy kwoty i dobiera pozycje do odnowienia, a model wyszukuje klienta, wywołuje narzędzie i pisze ofertę. Im mniejszy model, tym więcej pracy warto przenieść do narzędzi.

Na Macu z 16 GB działa mały model. W naszych próbach główny przykład udał się w 4 z 6 podejść. Mały model częściej się myli: szuka nie w tym pliku, pomija krok albo przerywa w połowie. Wtedy zadaj pytanie jeszcze raz. Liczba kroków asystenta jest ograniczona (`steps` w `opencode.json`), więc nieudana próba kończy się szybko. Mały model pisze też po polsku z błędami, dlatego wszystkie liczby i nazwiska w ofercie pochodzą z narzędzia, a nie od modelu. Na Macu z 24 GB lub więcej użyj większego modelu (README, sekcja „Modele”).
