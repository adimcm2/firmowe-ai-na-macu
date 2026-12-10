# Zastrzeżenia

Przeczytaj przed instalacją. Uruchamiając skrypty z tego repozytorium, przyjmujesz poniższe warunki.

## Czym jest ten materiał

- To **demonstracja (proof of concept)** i materiał do nauki po prelekcji. **Nie jest to środowisko produkcyjne** ani gotowe wdrożenie dla firmy.
- Pokazuje, jak mogą działać pewne mechanizmy (brama do modeli, ukrywanie danych, budżety, asystent). Nie pokazuje wszystkiego, czego wymaga prawdziwe wdrożenie. Lista ograniczeń: [docs/granice.md](docs/granice.md).
- Wszystkie dane w repozytorium są wymyślone. **Nie wprowadzaj do zestawu prawdziwych danych osobowych ani danych firmy.**

## To nie są porady

Treści w tym repozytorium, na slajdach i w odpowiedziach modeli **nie są poradą** prawną, podatkową, finansową, techniczną ani z zakresu bezpieczeństwa czy ochrony danych (RODO). Nie zastępują analizy wykonanej dla konkretnej firmy przez osoby do tego uprawnione. Decyzje podjęte na ich podstawie podejmujesz na własną odpowiedzialność.

## Brak gwarancji i odpowiedzialności

- Materiał jest udostępniany bezpłatnie, w stanie „tak, jak jest”, **bez żadnych gwarancji**: działania, przydatności do określonego celu, bezpieczeństwa, zgodności z przepisami ani tego, że instalacja powiedzie się na Twoim komputerze.
- **Instalujesz i używasz go na własną odpowiedzialność.** W zakresie dozwolonym przez prawo autor i organizatorzy wydarzenia nie odpowiadają za przebieg instalacji i odinstalowania ani za ich skutki, w tym za utratę danych, przerwy w pracy, zmiany ustawień komputera i programów, zajęte miejsce na dysku, koszty u zewnętrznych dostawców oraz działanie programów innych firm.
- Nie ma tu wsparcia technicznego ani obowiązku naprawiania błędów, aktualizacji czy odpowiadania na zgłoszenia. Pytania i uwagi są mile widziane, ale odpowiedź nie jest gwarantowana.
- Zestaw sprawdziliśmy na jednej konfiguracji: MacBook Pro 14 z Apple M2 Pro i 16 GB pamięci, macOS 27.2, wersje programów podane w README. Na innym sprzęcie, systemie albo z nowszymi wersjami programów może działać inaczej albo wcale.

## Co skrypty zmieniają na komputerze

Instalator pyta o zgodę przed każdą z tych zmian, ale warto wiedzieć o nich z góry:

- pobiera ok. 10 GB danych (model i obrazy kontenerów) i zajmuje miejsce na dysku; w trakcie używania oMLX dopisuje na dysk pamięć podręczną, która może urosnąć do kilku GB;
- na Macu z 16–24 GB zmniejsza pamięć Docker Desktop do 4 GB i **uruchamia Dockera ponownie**: inne Twoje kontenery zostaną wtedy zatrzymane, a nowy limit pamięci obejmie także je;
- zmienia w oMLX poziom rezerwy pamięci na „Aggressive”, przez co przy wielu otwartych programach Mac może zwolnić;
- odczytuje klucz API z ustawień oMLX i zapisuje go w pliku `.env` w folderze projektu;
- instaluje program opencode w `~/.local/bin`;
- `./odinstaluj.sh` i `./usun.sh` **trwale usuwają** kontenery, dane i obrazy zestawu, a `./odinstaluj.sh` także model, pamięć podręczną oMLX i historię opencode.

Zalecenie: instaluj na komputerze, na którym przerwa w pracy nie jest problemem, i miej aktualną kopię zapasową (np. Time Machine).

## Programy innych firm

Docker Desktop, oMLX, opencode, LiteLLM, Presidio, Phoenix, PostgreSQL i modele językowe to produkty innych autorów. Pobierasz je z ich źródeł i używasz na ich licencjach i warunkach (lista w README). Za ich działanie, bezpieczeństwo i zmiany w kolejnych wersjach odpowiadają ich autorzy. Docker Desktop w większych firmach wymaga płatnej subskrypcji: sprawdź warunki Dockera.

## Koszty

Zestaw domyślnie nie generuje kosztów: „chmurę” udaje lokalny podgląd. Jeśli wpiszesz własny klucz dostawcy chmurowego (np. OpenAI), **koszty jego użycia ponosisz Ty**. Budżety w bramie są mechanizmem pokazowym i nie zastępują limitu wydatków ustawionego u dostawcy.

## Odpowiedzi modeli

Modele językowe się mylą. Mały model lokalny myli się często, także w kwotach i w języku polskim. Niczego, co wygeneruje model albo asystent (w tym „ofert”), nie traktuj jako sprawdzonej informacji ani gotowego dokumentu.

## Licencja

Kod jest udostępniony na licencji MIT ([LICENSE](LICENSE)), która również wyłącza gwarancje i odpowiedzialność. Zastrzeżenia powyżej ją uzupełniają i jej nie ograniczają.
