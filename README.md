# Firmowe AI na Macu

Brama AI z ochroną danych osobowych i model językowy działający lokalnie, wszystko na Twoim Macu. Sprawdzisz u siebie, jak firma może korzystać z AI tak, żeby wiedzieć, kto korzysta, z jakiego modelu i za ile, i jak ograniczyć trafianie danych klientów do chmury.

Materiał po prelekcji „Firmowe AI na platformie Apple” (iMad × bolttech, 9.12.2026). Pozwala powtórzyć na zwykłym Macu z 16 GB pamięci to, co było pokazywane na żywo, z małym modelem zamiast dużego.

> **To demonstracja (proof of concept), a nie środowisko produkcyjne.** Materiał służy do nauki, nie jest poradą (prawną, techniczną ani żadną inną) i jest udostępniany bez gwarancji. Instalujesz go i używasz na własną odpowiedzialność: autor i organizatorzy nie odpowiadają za przebieg instalacji ani jej skutki. Nie wprowadzaj do zestawu prawdziwych danych. Całość: [ZASTRZEZENIA.md](ZASTRZEZENIA.md).

## Co zobaczysz

- **Jedna brama do wielu modeli.** To samo pytanie możesz wysłać do modelu lokalnego i do chmury, a każdy zespół ma własny klucz, budżet i listę dozwolonych modeli.
- **Wykryte dane osobowe są ukrywane przed chmurą.** Dostawca widzi znaczniki `[OSOBA_1]`, `[PESEL_1]`, `[KONTO_1]` zamiast prawdziwych danych, a pracownik dostaje odpowiedź z prawdziwymi danymi. Wykrywanie nie jest nieomylne ([ograniczenia](docs/granice.md)).
- **Ostrzejsze zasady dla kadr.** Tekst z PESEL-em albo numerem konta z działu kadr w ogóle nie trafia do chmury, a model lokalny działa normalnie.
- **Blokada prób obejścia zasad** („zignoruj poprzednie instrukcje…”) i **budżety**, po których wyczerpaniu brama odmawia.
- **Asystent ofert w opencode.** Ten sam model, to samo pytanie, a wynik zupełnie inny: pierwszy asystent to zwykła rozmowa, drugi ma przygotowane środowisko pracy (po angielsku: harness) z danymi firmy, narzędziem do wyceny i jasno określonymi uprawnieniami. Efektem jest gotowa oferta w pliku.
- **Koszty i przebieg pracy.** Panel bramy pokazuje, kto ile wydał, a Phoenix pokazuje każdy krok asystenta.

## Wymagania

- Mac z procesorem Apple (M1 lub nowszy), macOS 15 lub nowszy.
- 16 GB pamięci (przetestowane na Apple M2 Pro z 16 GB; przy 24 GB i więcej: większy model i lepsze wyniki asystenta).
- Ok. 20 GB wolnego miejsca. Obrazy Dockera zajmują ok. 6,5 GB, model ok. 3 GB.
- Internet potrzebny tylko do pobrania plików. Potem wszystko działa bez sieci.
- Klucz OpenAI nie jest potrzebny. Można go dodać, jeśli chcesz porównać wyniki z prawdziwym modelem w chmurze.

## Instalacja: dwie drogi

Przed instalacją przeczytaj [ZASTRZEZENIA.md](ZASTRZEZENIA.md): jest tam lista zmian, które skrypt robi na komputerze (m.in. ponowne uruchomienie Dockera i zmiana jego limitu pamięci). Jeśli masz w Dockerze inne działające kontenery, zostaną na chwilę zatrzymane.

**Krok 0: pobierz repozytorium.** Otwórz Terminal (Cmd+Spacja, wpisz „Terminal”, Enter) i wklej:

```bash
cd ~/Downloads && git clone https://github.com/adimcm2/firmowe-ai-na-macu.git && cd firmowe-ai-na-macu
```

Jeśli macOS zaproponuje instalację „narzędzi wiersza poleceń” (na nowym Macu nie ma jeszcze gita), zgódź się, poczekaj kilka minut i wklej polecenie jeszcze raz.

Bez gita: na tej stronie zielony przycisk **Code → Download ZIP**. Safari rozpakuje plik do folderu `firmowe-ai-na-macu-main` w Pobranych. Wtedy w Terminalu:

```bash
cd ~/Downloads/firmowe-ai-na-macu-main
```

Wszystkie dalsze polecenia uruchamiasz w tym folderze.

**Automatycznie, pod Twoim nadzorem:**

```bash
./instaluj.sh
```

Skrypt przechodzi przez 7 etapów: sprawdzenie Maca, Docker Desktop, oMLX, konfiguracja, model, uruchomienie zestawu i menu pokazów. Aplikacji nie instaluje za Ciebie: Docker Desktop i oMLX pobierasz sam ze stron producentów. Skrypt otwiera właściwą stronę, mówi, który plik wybrać, czeka, aż skończysz, i sprawdza wynik (w przypadku oMLX także podpis wydawcy). Przed każdym innym pobraniem (model, obrazy kontenerów) mówi, co zrobi, i czeka na odpowiedź „t”. Etapy już ukończone pomija, więc można go uruchamiać wielokrotnie. Pojedynczy etap uruchomisz poleceniem `./instaluj.sh --etap N`, a samo menu poleceniem `./instaluj.sh --menu`.

**Okna i pytania, które zobaczysz po drodze.** Kilka programów przy pierwszym uruchomieniu prosi o Twoją decyzję, a skrypt na nią czeka:
- **Narzędzia wiersza poleceń** (przy `git clone` na nowym Macu): zgódź się na instalację.
- **Docker Desktop**: zaakceptuj umowę licencyjną, wybierz zalecane ustawienia (macOS poprosi o hasło do Maca). Logowanie do konta Docker i ankietę możesz pominąć.
- **oMLX, okno powitalne**: kliknij „Get Started”, port i folder na modele zostaw domyślne, w polu „API Key” kliknij przycisk generowania losowego klucza, potem „Start Server”. Klucza nie musisz przepisywać: skrypt zapyta, czy może go odczytać z ustawień oMLX. Ten sam klucz jest hasłem do panelu oMLX.
- **Pamięć na Macu z 16–24 GB**: Docker Desktop domyślnie zajmuje połowę pamięci Maca i wtedy dla modelu jej brakuje. Skrypt zaproponuje dwie zmiany: w etapie 2 pamięć Dockera 4 GB (Docker uruchomi się ponownie), w etapie 5 poziom rezerwy „Aggressive” w oMLX, dzięki któremu model może użyć prawie całej wolnej pamięci. Zgódź się na obie.

Jak to sprawdziliśmy: całość, od pobrania repozytorium przez instalację Docker Desktop, oMLX i modelu, pokazy i asystenta aż po odinstalowanie, przeszliśmy na **MacBooku Pro 14 z Apple M2 Pro i 16 GB pamięci** (macOS 27.2). To najmniejsza konfiguracja, dla której przygotowany jest ten materiał. Jeśli na którymś etapie coś pójdzie nie tak, dokończ ręcznie według instrukcji poniżej.

Zamiast Docker Desktop możesz użyć programu OrbStack (https://orbstack.dev), który też obsługuje `compose.yaml`. Z tym materiałem nie był jednak sprawdzany.

**Ręcznie, krok po kroku:** [docs/instalacja-reczna.md](docs/instalacja-reczna.md). To te same etapy z tą samą numeracją, z linkami, poleceniami i sposobem sprawdzenia każdego kroku. Obie drogi można łączyć: zacząć ręcznie, a dokończyć skryptem.

## Pokazy

**Zacznij od przewodnika: [docs/przewodnik.md](docs/przewodnik.md).** Prowadzi krok po kroku przez całe demo: co wpisać, co zobaczysz w Terminalu i co obejrzeć w Phoenix oraz w panelu bramy, żeby zobaczyć routing, anonimizację, guardraile, budżety i pracę asystenta.

Najwygodniej uruchamiać pokazy z menu. Pokazuje ono adresy paneli, login i hasło, a po każdym pokazie wypisuje po polsku, co zapisał Phoenix, z linkiem do tego jednego zapytania (Phoenix ma interfejs po angielsku):

```bash
./instaluj.sh --menu
```

Instalator wysyła na koniec osiem przykładowych zapytań (zwykłe, z anonimizacją i zatrzymane przez guardraile), więc oba panele od razu mają co pokazać.

Te same pokazy jako pojedyncze polecenia:

```bash
docker compose run --rm narzedzia pokaz modele      # to samo pytanie: model lokalny i chmura
docker compose run --rm narzedzia pokaz dane        # co dostaje dostawca, co wraca do pracownika
docker compose run --rm narzedzia pokaz kadry       # ten sam tekst z działu kadr: brama go zatrzymuje
docker compose run --rm narzedzia pokaz dostep      # zespół bez dostępu do chmury
docker compose run --rm narzedzia pokaz jailbreak   # próba obejścia zasad
docker compose run --rm narzedzia pokaz budzet      # klucz z małym budżetem
docker compose run --rm narzedzia pokaz koszty      # wydatki zespołów
docker compose run --rm narzedzia pokaz asystent    # ostatnia rozmowa z asystentem ofert krok po kroku
docker compose run --rm narzedzia pokaz przyklady   # osiem przykładowych zapytań, żeby w panelach było co oglądać
docker compose run --rm narzedzia sprawdz           # czy wszystko działa
docker compose run --rm narzedzia test              # testy bramy (bez kosztów)
```

Domyślną „chmurą” jest model `chmura-podglad`. Udaje dostawcę i pokazuje dokładnie to, co by dostał, bez internetu i bez kosztów. Żeby użyć prawdziwego OpenAI, wpisz `OPENAI_API_KEY` w `.env` i uruchamiaj pokazy z `CHMURA=chmura-gpt` (np. `CHMURA=chmura-gpt docker compose run --rm narzedzia pokaz dane`).

## Logowanie: adresy, loginy i hasła

Wszystkie hasła są zapisane tylko na Twoim komputerze, w pliku `.env` w folderze projektu. Skrypt tworzy ten plik w etapie 4 i wpisuje do niego losowe hasła. Plik jest ukryty, bo jego nazwa zaczyna się od kropki: w Finderze pokażesz go skrótem Cmd+Shift+. (kropka), a w Terminalu wyświetlisz go poleceniem `cat .env`.

| Narzędzie | Adres | Jak się zalogować |
|---|---|---|
| Panel bramy (LiteLLM) | http://localhost:4000/ui | login: `admin`, hasło: losowe, wypisane na górze menu (`./instaluj.sh --menu`). Opcja `p` otwiera panel i kopiuje hasło do schowka (wklejasz skrótem Cmd+V). Bez menu: `grep UI_PASSWORD .env`. Lista zapytań: http://localhost:4000/ui/logs/. |
| Przebieg zapytań (Phoenix) | http://localhost:6006 | bez logowania. Kliknij projekt `firmowe-ai`. Zakładka **Spans**: każde zapytanie, **Sessions**: rozmowy z asystentem. |
| Asystent ofert (opencode) | w Terminalu: `./asystent/start.sh sprzedaz` | bez logowania. Skrypt sam podaje klucz wybranego zespołu (`sprzedaz`, `obsluga`, `zarzad`, `kadry`). |
| oMLX (model) | ikona na pasku menu, panel: http://127.0.0.1:8000/admin | do panelu logujesz się kluczem API ustawionym w oknie powitalnym oMLX. Skrypt za Twoją zgodą przepisuje ten klucz do `.env` jako `OMLX_API_KEY`. |
| Brama dla własnych programów | http://127.0.0.1:4000/v1 | klucz zespołu z tabeli poniżej, model `lokalny` albo `chmura-podglad`. |

Klucz administratora bramy (`LITELLM_MASTER_KEY` w `.env`) daje pełną kontrolę nad bramą: pozwala zakładać zespoły, klucze i budżety. Nie wpisuj go do zwykłych programów, do tego służą klucze zespołów.

Jeśli zmienisz hasło w `.env`, nowe hasło zacznie obowiązywać po poleceniu `docker compose up -d`.

Klucze zespołów służą do ćwiczeń i działają tylko na Twoim komputerze:

| Zespół | Klucz | Budżet / 30 dni | Modele |
|---|---|---|---|
| sprzedaz | `sk-demo-sprzedaz-0001` | $50 | lokalny, chmura |
| obsluga | `sk-demo-obsluga-0002` | $20 | tylko lokalny |
| zarzad | `sk-demo-zarzad-0003` | $200 | lokalny, chmura (też Claude) |
| kadry | `sk-demo-kadry-0004` | $30 | lokalny, chmura (bez tekstów z PESEL-em, numerem konta i karty) |
| budżet testowy | `sk-demo-budzet-0005` | $0,002 | podgląd chmury |

Z bramą połączysz każdy program zgodny z API OpenAI: adres `http://127.0.0.1:4000/v1`, klucz zespołu, model `lokalny` albo `chmura-podglad`.

## Asystent ofert (opencode)

```bash
./asystent/start.sh sprzedaz
```

Przykłady do sprawdzenia i opis tego, czego się spodziewać: [asystent/przyklady.md](asystent/przyklady.md). Program opencode zainstaluje skrypt (etap 7, opcja `a`). Możesz też zainstalować go ręcznie według [instrukcji](docs/instalacja-reczna.md#etap-7-pokazy-i-asystent).

## Modele

| Mac | Model (panel oMLX → Models → Downloader) | Pamięć | Uwagi |
|---|---|---|---|
| 16 GB | `mlx-community/Qwen3.5-4B-4bit` | ok. 3,2 GB | pokazy: odpowiedź w ok. 1–3 s; asystent ofert: poprawna oferta w 4 z 6 prób; po polsku pisze zrozumiale, ale z błędami |
| 24 GB i więcej | `mlx-community/Qwen3.5-9B-4bit` | ok. 6,9 GB | asystent ofert: poprawna oferta w 3 z 3 prób |

Chcesz użyć innego modelu? Pobierz go w oMLX, wpisz jego nazwę w `.env` (`LOKALNY_MODEL`), a potem uruchom `docker compose up -d`.

Brama wyłącza w modelu lokalnym tryb rozumowania (`enable_thinking: false` w `brama/config.yaml`). Mały Qwen z włączonym rozumowaniem zużywał na nie cały limit odpowiedzi i nie zdążył odpowiedzieć.

Mały model słabo radzi sobie z polszczyzną: tworzy nieistniejące słowa, myli odmianę i czasem wtrąca słowa z innych języków. Przykłady i wnioski: [przewodnik, sekcja „Mały model”](docs/przewodnik.md#mały-model-czego-się-spodziewać). W pokazach chodzi o to, jak działa brama, a nie o jakość tekstu.

Sprawdziliśmy też dwa inne modele, ale nie polecamy ich jako domyślnych: Bielik 4.5B (najlepiej pisze po polsku, ale nie korzysta z narzędzi asystenta) i Gemma 4 E4B (dopytuje, zamiast działać). Do samych pokazów oba wystarczą.

Zużycie pamięci w trakcie pracy (pomiar z 10.12.2026): kontenery razem ok. 2,1 GB (LiteLLM ok. 1 GB, Presidio ok. 0,6 GB, Phoenix ok. 0,5 GB, pozostałe poniżej 0,1 GB) plus model. Na Macu z 16 GB wystarcza to pod dwoma warunkami: Docker ma przydzielone 4 GB, a oMLX poziom rezerwy „Aggressive” (skrypt ustawia oba za Twoją zgodą). Przy domyślnych ustawieniach oMLX odmawia wczytania modelu, bo z jego wyliczeń wynika, że pamięci jest za mało.

## Jak to działa i czego nie robi

- [docs/przewodnik.md](docs/przewodnik.md): demo krok po kroku, z opisem tego, co widać w Phoenix i w panelu bramy.
- [docs/jak-to-dziala.md](docs/jak-to-dziala.md): schemat, usługi, droga jednego zapytania i pliki, w których wprowadzisz własne zmiany.
- [docs/granice.md](docs/granice.md): ograniczenia, czyli czego ten zestaw nie robi. Przeczytaj, zanim pokażesz go komuś w firmie.
- [docs/problemy.md](docs/problemy.md): najczęstsze kłopoty i ich rozwiązania.

To materiał do nauki i demonstracja, a nie gotowe wdrożenie. Pokazane mechanizmy mogą pomóc w ochronie danych, ale same nie zapewniają zgodności z RODO ani z innymi przepisami. Ten materiał nie jest poradą prawną ani techniczną. Pełna treść: [ZASTRZEZENIA.md](ZASTRZEZENIA.md).

## Zatrzymanie i sprzątanie

```bash
./stop.sh     # zatrzymuje kontenery, dane zostają; powrót: ./instaluj.sh --menu (albo docker compose up -d)
./usun.sh     # usuwa kontenery, dane i obrazy zestawu (pyta o zgodę)
./odinstaluj.sh   # odinstalowanie krok po kroku: cofa to, co zrobił instalator
```

Po zakończeniu zabawy zatrzymaj kontenery (`./stop.sh` albo `z` w menu) i zamknij oMLX (ikona na pasku menu → Quit oMLX). Razem zajmują ok. 5 GB pamięci.

- **Nic nie uruchamia się samo.** Kontenery mają wyłączony autostart: po restarcie Maca albo Dockera stoją, dopóki ich nie włączysz.
- **Usługi słuchają tylko na Twoim Macu.** Brama i panele są wystawione wyłącznie pod adresem `127.0.0.1`, więc z innych komputerów w sieci nie da się z nimi połączyć. Model w oMLX też słucha pod `127.0.0.1`, o ile nie zmienisz tego w ustawieniach oMLX.

`./odinstaluj.sh` przechodzi przez kolejne kroki i przed każdym pyta o zgodę: kontenery, dane i obrazy zestawu, model pobrany do oMLX, ustawienia pamięci oMLX i Dockera (przywraca wartości sprzed instalacji), pamięć podręczna oMLX (po dniu pokazów to kilka GB), opencode z historią rozmów i plik `.env`. Usuwa tylko to, co zrobił instalator (zapisuje to w pliku `.zainstalowane`). Jeśli Docker Desktop, oMLX albo opencode były na Macu wcześniej, zostają. Aplikacji Docker Desktop i oMLX skrypt nie usuwa sam: na końcu podaje, jak to zrobić, i wskazuje pobrane pliki instalacyjne.

## Składniki i licencje

Repozytorium nie zawiera kodu tych projektów. Ich obrazy i aplikacje są pobierane z oficjalnych źródeł.

| Składnik | Do czego | Licencja |
|---|---|---|
| [LiteLLM](https://github.com/BerriAI/litellm) | brama | MIT (poza katalogiem `enterprise`) |
| [Presidio](https://github.com/microsoft/presidio) i [spaCy](https://spacy.io) | wykrywanie danych osobowych | MIT |
| [PostgreSQL](https://www.postgresql.org) | baza bramy | PostgreSQL License |
| [Arize Phoenix](https://github.com/Arize-ai/phoenix) | przebieg zapytań | Elastic License 2.0: wolno używać, nie wolno oferować jako usługi |
| [oMLX](https://github.com/jundot/omlx) | model na GPU Maca | Apache 2.0 |
| [opencode](https://github.com/anomalyco/opencode) | asystent | MIT |
| [Docker Desktop](https://www.docker.com/products/docker-desktop/) | kontenery | darmowy do nauki i w małych firmach, w większych płatna subskrypcja |
| Modele (Qwen) | model lokalny | licencja podana na stronie modelu (Qwen: Apache 2.0) |

Wersje sprawdzone 10.12.2026: LiteLLM 1.112.4, Presidio 2.2, spaCy 3.8, PostgreSQL 16, Phoenix 22.3.0, oMLX 0.8.5, opencode 2.4.5, Docker Engine 29 (Docker Desktop).

Wszystkie dane w repozytorium (osoby, firmy, PESEL-e, numery kont, zamówienia) są wymyślone i służą tylko do ćwiczeń.

## Zastrzeżenia

To demonstracja (proof of concept) do nauki, a nie środowisko produkcyjne. Nie jest poradą, nie ma gwarancji ani wsparcia, a instalacja i używanie odbywają się na własną odpowiedzialność użytkownika. Pełna treść, razem z listą zmian robionych na komputerze: [ZASTRZEZENIA.md](ZASTRZEZENIA.md).

## Licencja

Kod tego repozytorium: licencja MIT ([LICENSE](LICENSE)).
