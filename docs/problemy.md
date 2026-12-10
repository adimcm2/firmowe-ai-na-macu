# Najczęstsze problemy

Zacznij od kontroli zestawu: `docker compose run --rm narzedzia sprawdz`. Wypisze, co działa, a co trzeba poprawić.

| Objaw | Przyczyna i rozwiązanie |
|---|---|
| `required variable LITELLM_MASTER_KEY is missing` | Brakuje pliku `.env`. Uruchom `./instaluj.sh --etap 4` albo skopiuj `.env.example` do `.env` i uzupełnij. |
| Instalator zatrzymał się na „czekam na serwer oMLX” | Serwer oMLX startuje dopiero po przejściu okna powitalnego i kliknięciu „Start Server”. Dokończ je i uruchom `./instaluj.sh` jeszcze raz: zrobione etapy zostaną pominięte. |
| Brama się nie uruchamia, w `docker compose logs litellm` jest `password authentication failed` | W Dockerze zostały dane z poprzedniej instalacji, z hasłami ze starego pliku `.env` (np. po usunięciu `.env` albo pobraniu repozytorium do nowego folderu). Uruchom `./instaluj.sh --etap 6`: skrypt to wykryje i za Twoją zgodą usunie stare dane. Ręcznie: `docker compose down --volumes`, potem `docker compose up -d` i `docker compose run --rm narzedzia klucze`. |
| `Port 4000 jest zajęty` / `bind: address already in use` | Inny program używa portu 4000 albo 6006. Najprościej go zamknąć (polecenie `lsof -nP -iTCP:4000 -sTCP:LISTEN` pokaże, który to program). Jeśli musisz zmienić port bramy, zmień go we wszystkich miejscach: `compose.yaml` (`127.0.0.1:4001:4000`), `asystent/opencode.json` (`baseURL`), `asystent/start.sh` oraz `instaluj.sh` (zmienna `PORTY` i opcja `p` w menu). |
| „Model lokalny nie odpowiada” | oMLX nie działa albo nie ma w nim modelu. Otwórz oMLX i sprawdź, czy serwer jest uruchomiony. Porównaj też port oMLX (ustawiony w oknie powitalnym, widoczny w panelu oMLX → Settings) z `OMLX_PORT` w `.env`. Po zmianie `.env` uruchom `docker compose up -d`. |
| „modelowi zabrakło pamięci”, `memory guard`, `does not fit under the dynamic memory ceiling` | oMLX nie wczyta modelu, bo liczy, że brakuje pamięci. Zmniejsz pamięć Dockera do 4 GB (Docker Desktop → Settings → Resources → Memory) i ustaw w panelu oMLX → Settings → Reserve level: Aggressive. Zrobi to za Ciebie `./instaluj.sh --etap 2`, a potem `./instaluj.sh --etap 5`. Zamknij też programy, które zajmują dużo pamięci. |
| „oMLX działa, ale nie ma modelu z .env” | `LOKALNY_MODEL` w `.env` musi brzmieć dokładnie tak jak nazwa modelu w oMLX (lista w panelu oMLX: http://127.0.0.1:8000/admin → Models). |
| „oMLX odrzuca klucz” | `OMLX_API_KEY` w `.env` musi być taki sam jak klucz API ustawiony w oMLX. Znajdziesz go w panelu oMLX (http://127.0.0.1:8000/admin → Settings) albo w pliku `~/.omlx/settings.json`. |
| Pusta odpowiedź modelu lokalnego | Model zużył cały limit odpowiedzi na tryb rozumowania (thinking). Brama wyłącza ten tryb (`enable_thinking: false` w `brama/config.yaml`). Jeśli używasz innego modelu, sprawdź na jego stronie w Hugging Face, jak wyłączyć rozumowanie. |
| Błąd 503 „Ochrona danych niedostępna” | Presidio przez ok. minutę po starcie wczytuje modele językowe. Odczekaj chwilę i spróbuj jeszcze raz. Jeśli to nie pomoże: `docker compose logs presidio`. To zamierzone: bez ochrony danych nic nie trafia do chmury. |
| Błąd 400 „Brak klucza OpenAI w .env” | Model `chmura-gpt` wymaga klucza OpenAI. Wpisz `OPENAI_API_KEY` w `.env`, a potem uruchom `docker compose up -d`. Model `chmura-podglad` działa bez klucza. |
| Błąd 401 od OpenAI | Klucz OpenAI w `.env` jest nieprawidłowy albo wygasł. Sprawdź go na platform.openai.com. |
| Błąd 403 „not available for this API key” | Zespół nie ma dostępu do tego modelu (np. `obsluga` do chmury). Tak ma być. Uprawnienia zmienisz w `narzedzia/klucze.py`. |
| Błąd 400 „Content blocked” | Zadziałała blokada prób obejścia zasad. Tak ma być. Lista zwrotów jest w `brama/config.yaml`. |
| Błąd 400 lub 422 „Budget has been exceeded” | Klucz wyczerpał budżet. Pokaz `budzet` zeruje go przy każdym uruchomieniu. |
| Mac zwalnia, wentylator pracuje głośno | Model i kontenery zajmują razem ok. 6–7 GB pamięci. Zamknij przeglądarkę z wieloma kartami. Kontenery zatrzymasz poleceniem `./stop.sh`, a model zwolnisz z pamięci w oknie oMLX. |
| Docker zajmuje dużo miejsca na dysku | `./usun.sh` usuwa kontenery, dane i obrazy tego zestawu. Polecenie `docker system prune` usuwa nieużywane dane wszystkich projektów w Dockerze, nie tylko tego zestawu: użyj go tylko wtedy, gdy wiesz, że niczego z nich nie potrzebujesz. |
| `opencode: command not found` | Uruchom `./instaluj.sh --etap 7` i wybierz `a` albo zainstaluj opencode ręcznie (docs/instalacja-reczna.md, etap 7). |
| Asystent ofert podaje złą kwotę albo przerywa pracę | Mały model częściej się myli. Zadaj pytanie jeszcze raz albo napisz, który krok pominął. Na Macu z 24 GB lub więcej użyj większego modelu (README, sekcja „Modele”). |
| Phoenix jest pusty albo prosi o logowanie | Masz kontenery ze starszej wersji zestawu. Pobierz aktualną (`git pull`) i uruchom `docker compose up -d`. Phoenix działa bez logowania, a nowe zapytania pojawiają się po odświeżeniu strony. |
| Po restarcie Maca strony http://localhost:4000 i http://localhost:6006 się nie otwierają | Tak ma być: kontenery nie uruchamiają się same. Otwórz Docker Desktop, a potem wpisz `./instaluj.sh --menu` (zaproponuje uruchomienie kontenerów) albo `docker compose up -d`. |
| Asystent ofert kręci się w kółko albo nie zapisuje pliku | Mały model się zgubił. Naciśnij Esc, zadaj pytanie jeszcze raz. Szczegóły: [przewodnik, sekcja „Mały model”](przewodnik.md#mały-model-czego-się-spodziewać). |
