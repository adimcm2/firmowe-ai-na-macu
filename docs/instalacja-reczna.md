# Instalacja ręczna krok po kroku

Te same etapy, które przechodzi `./instaluj.sh`, z tą samą numeracją. Możesz zacząć ręcznie i w dowolnej chwili przejść na skrypt (`./instaluj.sh --etap N`), albo odwrotnie.

Zanim zaczniesz, przeczytaj [ZASTRZEZENIA.md](../ZASTRZEZENIA.md): to demonstracja do nauki, instalowana na własną odpowiedzialność, a nie środowisko produkcyjne.

Każdy etap kończy się punktem „Sprawdź”. Przejdź dalej dopiero, gdy sprawdzenie się zgadza.

## Etap 1: sprawdzenie Maca

Potrzebujesz:
- Maca z procesorem Apple (M1 lub nowszy);
- macOS 15 (Sequoia) lub nowszego;
- co najmniej 16 GB pamięci;
- ok. 20 GB wolnego miejsca na dysku.

Sprawdź w Terminalu:

```bash
uname -m                      # arm64
sw_vers -productVersion       # 15.x albo nowszy
sysctl -n hw.memsize | awk '{print $1/1073741824 " GB"}'
df -h ~ | tail -1             # kolumna Avail
```

**Sprawdź:** `arm64`, macOS 15 lub nowszy, 16 GB lub więcej.

Pobierz repozytorium i wejdź do jego folderu. Z gitem:

```bash
cd ~/Downloads && git clone https://github.com/adimcm2/firmowe-ai-na-macu.git && cd firmowe-ai-na-macu
```

Jeśli macOS zaproponuje instalację „narzędzi wiersza poleceń”, zgódź się i wklej polecenie jeszcze raz.

Bez gita: na stronie repozytorium zielony przycisk **Code → Download ZIP**. Safari rozpakuje go do folderu `firmowe-ai-na-macu-main`:

```bash
cd ~/Downloads/firmowe-ai-na-macu-main
```

**Sprawdź:** `ls` pokazuje m.in. `instaluj.sh` i `compose.yaml`. Wszystkie dalsze polecenia uruchamiasz w tym folderze.

## Etap 2: Docker Desktop

1. Pobierz Docker Desktop dla Apple Silicon: https://www.docker.com/products/docker-desktop/.
2. Przeciągnij Docker do Aplikacji i uruchom go. Przy pierwszym uruchomieniu Docker Desktop pokaże kilka okien:
   - umowę licencyjną: zaakceptuj ją (Docker Desktop jest darmowy do nauki i w małych firmach, w większych firmach wymaga płatnej subskrypcji);
   - wybór ustawień: wybierz zalecane („recommended settings”). macOS poprosi wtedy o hasło do Maca, bo Docker instaluje element systemowy;
   - logowanie do konta Docker i ankietę: możesz je pominąć („Skip” / „Continue without signing in”). Konto nie jest potrzebne.
3. Na Macu z 16–24 GB: Docker Desktop → Settings → Resources → Memory, ustaw **4 GB** i kliknij „Apply & restart”. Domyślnie Docker bierze połowę pamięci Maca i wtedy model lokalny się nie mieści. Kontenerom 4 GB w zupełności wystarcza.

**Sprawdź:** `docker info` wypisuje informacje o serwerze, bez błędu.

## Etap 3: oMLX

oMLX to darmowa aplikacja (licencja Apache 2.0), która uruchamia modele na GPU Maca i udostępnia je innym programom przez API zgodne z OpenAI.

1. Wejdź na https://github.com/jundot/omlx/releases i pobierz wydanie 0.8.5 (sprawdzone z tym materiałem):
   - macOS 15: `oMLX-0.8.5-macos15-sequoia.dmg`;
   - macOS 26 lub nowszy: `oMLX-0.8.5-macos26-27.dmg`.
2. Otwórz plik `.dmg` i przeciągnij oMLX do Aplikacji. Aplikacja jest podpisana i poświadczona przez Apple (Developer ID, Team ID `PSK5Q5T46L`). Przy pierwszym otwarciu macOS zapyta, czy na pewno otworzyć aplikację pobraną z internetu: wybierz „Otwórz”.
3. Uruchom oMLX. Przy pierwszym uruchomieniu zobaczysz okno powitalne:
   - kliknij „Get Started”;
   - **Port**: zostaw 8000 (zmień tylko wtedy, gdy ten port jest zajęty);
   - **Model Directory**: zostaw domyślny folder na modele;
   - **API Key**: wpisz własny klucz (co najmniej 4 znaki, bez spacji) albo kliknij przycisk generowania losowego klucza obok pola. **Zapisz ten klucz**: potrzebujesz go w etapie 4, a jest też hasłem do panelu oMLX;
   - kliknij „Start Server” i poczekaj na „All set!”. Okno możesz zamknąć, oMLX działa dalej jako ikona na pasku menu.

   Klucz i port są zapisane w pliku `~/.omlx/settings.json`. Gdybyś zapomniał klucza, zobaczysz go w panelu oMLX: http://127.0.0.1:8000/admin → Settings.
4. Na Macu z 16–24 GB: w panelu oMLX (http://127.0.0.1:8000/admin) → **Settings → Reserve level** wybierz **Aggressive**. Domyślny poziom „Balanced” zostawia dużo pamięci dla macOS i przy działających kontenerach model się nie mieści. „Aggressive” oddaje modelowi prawie całą wolną pamięć; przy wielu otwartych programach Mac może wtedy zwolnić.

**Sprawdź:** `curl -s http://127.0.0.1:8000/health` (albo z Twoim portem) odpowiada bez błędu.

## Etap 4: konfiguracja (`.env`)

```bash
cp .env.example .env
chmod 600 .env
open -e .env
```

Uzupełnij:
- `LITELLM_MASTER_KEY`: `sk-` i długi losowy ciąg. `LITELLM_SALT_KEY`, `POSTGRES_PASSWORD` i `UI_PASSWORD`: długie losowe ciągi. Każdy wygenerujesz poleceniem `openssl rand -hex 24`.
- `OMLX_API_KEY`: klucz API ustawiony w oknie powitalnym oMLX (etap 3).
- `OMLX_PORT`: port oMLX (domyślnie 8000).
- Opcjonalnie `OPENAI_API_KEY`. Zanim go wpiszesz, ustaw limit wydatków na platform.openai.com → Limits. Bez tego klucza działa wszystko poza modelem `chmura-gpt`.

**Sprawdź:** `docker compose config -q` kończy się bez błędu.

## Etap 5: model lokalny

1. Otwórz panel oMLX: http://127.0.0.1:8000/admin i zaloguj się kluczem API. Przejdź do **Models → Downloader**, w polu „Repository ID” wpisz nazwę modelu i kliknij „Download”:
   - Mac z 16 GB: `mlx-community/Qwen3.5-4B-4bit` (ok. 3,2 GB);
   - Mac z 24 GB lub więcej: `mlx-community/Qwen3.5-9B-4bit`.
2. W `.env` ustaw `LOKALNY_MODEL` na nazwę modelu dokładnie taką, jak pokazuje oMLX (np. `Qwen3.5-4B-4bit`).

**Sprawdź:** lista modeli zawiera Twój model:

```bash
curl -s http://127.0.0.1:8000/v1/models -H "Authorization: Bearer TWÓJ_KLUCZ_OMLX"
```

## Etap 6: uruchomienie zestawu

```bash
docker compose up -d --build                     # pierwszy raz: pobiera i buduje obrazy (ok. 6,5 GB, kilka minut)
docker compose ps                                # litellm i presidio: stan healthy (Presidio potrzebuje ok. minuty)
docker compose run --rm narzedzia klucze         # zespoły, klucze demonstracyjne, budżety
docker compose run --rm narzedzia sprawdz        # kontrola całości
docker compose run --rm narzedzia pokaz przyklady  # osiem przykładowych zapytań, żeby w panelach było co oglądać
```

**Sprawdź:** `sprawdz` kończy się komunikatem „Wszystko działa.” Jeśli coś jest nie tak, wypisze, co i jak poprawić (więcej w `docs/problemy.md`).

## Etap 7: pokazy i asystent

Opis każdego pokazu, razem z tym, co oglądać w Phoenix i w panelu bramy: [przewodnik](przewodnik.md).

Pokazy z prelekcji:

```bash
docker compose run --rm narzedzia pokaz modele      # to samo pytanie: model lokalny i chmura
docker compose run --rm narzedzia pokaz dane        # co dostaje dostawca, co wraca do pracownika
docker compose run --rm narzedzia pokaz kadry       # ten sam tekst z działu kadr: brama go zatrzymuje
docker compose run --rm narzedzia pokaz dostep      # zespół bez dostępu do chmury
docker compose run --rm narzedzia pokaz jailbreak   # próba obejścia zasad
docker compose run --rm narzedzia pokaz budzet      # klucz z małym budżetem
docker compose run --rm narzedzia pokaz koszty      # wydatki zespołów
docker compose run --rm narzedzia test              # testy bramy (bez kosztów)
```

Panel bramy: http://localhost:4000/ui. Login `admin`, hasło to wartość `UI_PASSWORD` z `.env` (pokaże je `grep UI_PASSWORD .env`). Przebieg zapytań w Phoenix: http://localhost:6006, bez logowania. Pełna tabela adresów i loginów: [README → Logowanie](../README.md#logowanie-adresy-loginy-i-hasła).

Asystent ofert w opencode:

1. Zainstaluj opencode 2.4.5 (sprawdzony z tym materiałem):

   ```bash
   mkdir -p ~/.local/bin && cd /tmp
   curl -fLO https://github.com/anomalyco/opencode/releases/download/v2.4.5/opencode-darwin-arm64.zip
   unzip -o opencode-darwin-arm64.zip && mv opencode ~/.local/bin/ && cd -
   ```

2. Asystent ofert liczy kwoty w Pythonie. Jeśli polecenie `python3 --version` nie działa, zainstaluj narzędzia wiersza poleceń Apple: `xcode-select --install`.
3. Uruchom `./asystent/start.sh sprzedaz` i przejdź przykłady z [asystent/przyklady.md](../asystent/przyklady.md).

## Zatrzymanie i sprzątanie

```bash
./stop.sh        # zatrzymuje zestaw, dane zostają
./usun.sh        # usuwa kontenery, dane i obrazy zestawu (pyta o zgodę)
./odinstaluj.sh  # odinstalowanie krok po kroku (cofa zmiany zrobione przez ./instaluj.sh)
```

Po instalacji ręcznej `./odinstaluj.sh` usunie tylko kontenery, dane, obrazy zestawu i `.env`, bo nie wie, co jeszcze zainstalowałeś sam. Resztę usuniesz ręcznie:
- ustawienia pamięci: przywróć je w Docker Desktop → Settings → Resources → Memory i w panelu oMLX → Settings → Reserve level;
- opencode: `rm ~/.local/bin/opencode`;
- modele: panel oMLX → Models → Manager;
- aplikacje: przeciągnij je z Aplikacji do Kosza.
