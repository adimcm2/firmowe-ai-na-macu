# Jak to działa

```
pracownik (opencode, skrypt, aplikacja)
   │  klucz zespołu, np. sk-demo-sprzedaz-0001
   ▼
brama LiteLLM :4000 ─────────────┬─► lokalny ─────────► oMLX na Macu (GPU)      dane zostają na komputerze
   │ klucze, budżety, limity      │
   │ blokada prób obejścia        └─► chmura-* ─► ukrywanie danych ─► dostawca (OpenAI, Anthropic, podgląd)
   │ koszty w bazie Postgres                        │ wykrywanie: Presidio (PL i EN, sumy kontrolne PESEL/NIP/konto)
   │ przebieg zapytań w Phoenix :6006               └ odpowiedź wraca z prawdziwymi danymi
```

## Usługi (`compose.yaml`)

| Usługa | Co robi | Adres |
|---|---|---|
| `litellm` | Brama: jeden punkt dostępu do wszystkich modeli, zgodny z API OpenAI. Sprawdza klucz zespołu, budżet, listę dozwolonych modeli i próby obejścia zasad, liczy koszty. | http://127.0.0.1:4000 (panel: `/ui`) |
| `presidio` | Wykrywa dane osobowe w tekście: imiona i nazwiska, PESEL, NIP, numer konta, numer karty, e-mail, telefon, adres. | tylko wewnątrz Dockera |
| `podglad` | Udaje dostawcę chmurowego i odsyła dokładnie to, co dostał. Działa bez internetu i bez kluczy. | tylko wewnątrz Dockera |
| `postgres` | Baza bramy: klucze, zespoły, budżety, koszty, historia zapytań (bez ich treści). | tylko wewnątrz Dockera |
| `phoenix` | Przebieg zapytań: każde zapytanie i każdy krok asystenta, z czasem trwania i liczbą tokenów. | http://127.0.0.1:6006 |
| `narzedzia` | Pokazy, testy i kontrola zestawu (uruchamiane na żądanie). | `docker compose run --rm narzedzia …` |
| oMLX (poza Dockerem) | Uruchamia model na GPU Maca. Kontenery na Macu nie mają dostępu do GPU, dlatego model działa bezpośrednio w systemie. | http://127.0.0.1:8000 (domyślnie) |

## Droga jednego zapytania do chmury

1. Pracownik wysyła tekst z kluczem swojego zespołu.
2. Brama sprawdza klucz, budżet i to, czy zespół może korzystać z wybranego modelu (np. zespół `obsluga` nie ma dostępu do chmury).
3. Blokada sprawdza, czy tekst nie zawiera zwrotów typu „zignoruj poprzednie instrukcje”.
4. Moduł ukrywania danych (`brama/maskowanie.py`) przekazuje tekst do Presidio. Znalezione dane zastępuje znacznikami `[OSOBA_1]`, `[PESEL_1]` itd. Ta sama wartość zawsze dostaje ten sam znacznik.
   - Zespół `kadry`: tekst z PESEL-em, numerem konta albo karty w ogóle nie wychodzi do chmury (błąd HTTP 400).
   - Gdy Presidio nie działa, zapytanie jest odrzucane (błąd HTTP 503). Bez ukrycia danych nic nie wychodzi.
5. Dostawca dostaje tekst ze znacznikami i odpowiada.
6. Moduł ukrywania danych wstawia w odpowiedź prawdziwe dane, także gdy odpowiedź przychodzi kawałkami (strumieniowo). Pracownik dostaje pełną odpowiedź.
7. Brama zapisuje w bazie koszt zapytania, bez jego treści. Phoenix zapisuje przebieg zapytania. Ostatnie zapytanie wysłane do chmury, już z ukrytymi danymi, zostaje w pliku `wyslane.json`, żeby można było pokazać, co dokładnie dostał dostawca.

Model `lokalny` pomija krok 4, bo dane nie opuszczają komputera. Każdy inny model jest traktowany jak chmurowy i przechodzi przez ukrywanie danych.

## Pliki

| Plik | Co w nim zmienisz |
|---|---|
| `brama/config.yaml` | modele, ceny, zwroty blokowane jako próby obejścia zasad |
| `brama/maskowanie.py` | jakie dane są ukrywane i które zespoły mają ostrzejsze zasady (`BLOCK_FOR_TEAM`) |
| `presidio/serwis.py` | rozpoznawanie polskich danych osobowych |
| `narzedzia/klucze.py` | zespoły, budżety, limity, dozwolone modele |
| `asystent/opencode.json` | asystenci w opencode: instrukcje i uprawnienia |
| `asystent/dane/` | przykładowe dane firmy dla asystenta ofert |

Po zmianie w folderze `brama/`: `docker compose restart litellm`. Po zmianie w folderze `presidio/`: `docker compose up -d --build presidio`.
