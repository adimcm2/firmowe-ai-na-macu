# Ograniczenia: czego ten zestaw nie robi

To demonstracja (proof of concept): materiał do nauki i do sprawdzenia pomysłu na własnym Macu, a nie gotowe wdrożenie produkcyjne. Warunki korzystania: [ZASTRZEZENIA.md](../ZASTRZEZENIA.md).

## Ochrona danych

- **Wykrywanie danych osobowych nie jest nieomylne.** Opiera się na wzorcach i na modelu językowym. Może przeoczyć imię i nazwisko albo uznać za nazwisko zwykłe słowo. Dlatego za nazwisko uznawany jest tylko wyraz, który model rozpozna jako osobę i który zaczyna się wielką literą. Nazwa firmy bywa czasem uznana za osobę. Nazw miast celowo się nie ukrywa, bo model brał za nazwy miejsc zwykłe zwroty, na przykład „po polsku”. Pełny adres z ulicą i kodem pocztowym jest ukrywany.
- **PESEL, NIP i numer konta są ukrywane tylko wtedy, gdy mają poprawną sumę kontrolną.** Numer z literówką nie zostanie ukryty. To świadoma decyzja: bez tego warunku ukrywany byłby każdy dłuższy ciąg cyfr.
- **Prawdziwe dane wracają do odpowiedzi w takiej formie, w jakiej były w pytaniu.** Jeśli pracownik napisał „dla Anny Wiśniewskiej”, odpowiedź może zawierać „Klient: Anny Wiśniewskiej”, bo zestaw nie odmienia nazwisk.
- **Dane da się przywrócić tylko wtedy, gdy model w chmurze przepisze znacznik bez zmian** (np. `[OSOBA_1]`). Jeśli model go zmieni, pracownik zobaczy w odpowiedzi znacznik zamiast prawdziwych danych.
- **Do chmury trafia wyłącznie tekst.** Zapytania z obrazami, plikami albo narzędziami są do modeli chmurowych odrzucane, bo ochrona danych nie potrafi ich sprawdzić.

## Blokada prób obejścia zasad

Blokada prób obejścia zasad (tzw. jailbreak) to lista charakterystycznych zwrotów po polsku i po angielsku, np. „zignoruj poprzednie instrukcje”. Wystarczy sformułować prośbę inaczej, żeby ją ominąć. To pierwsza linia obrony, a nie pełna ochrona.

## Budżety i limity

Koszt zapytania jest zapisywany z niewielkim opóźnieniem, więc tuż po wyczerpaniu budżetu może jeszcze przejść jedno zapytanie.

## Bezpieczeństwo zestawu

- **Usługi zestawu są wystawione tylko na tym komputerze** (pod adresem `127.0.0.1`), więc z sieci lokalnej ani z internetu nie da się z nimi połączyć. Dotyczy to ustawień z tego repozytorium: jeśli zmienisz porty w `compose.yaml` albo adres w ustawieniach oMLX, to przestaje obowiązywać. Panele nie mają zabezpieczeń odpowiednich dla sieci.
- **Klucze zespołów (`sk-demo-…`) są jawne**, bo służą wyłącznie do ćwiczeń.
- **We wdrożeniu firmowym potrzebne są dodatkowe zabezpieczenia:** osobny klucz dla każdego pracownika, połączenie szyfrowane (TLS), logowanie kontem firmowym (SSO), kopie zapasowe bazy i stały nadzór nad działaniem.

## Prawo

Pokazane mechanizmy mogą pomóc w ochronie danych, ale same nie zapewniają zgodności z RODO ani z innymi przepisami. O zgodności decydują procedury, umowy i ocena prawna w konkretnej firmie, a nie samo narzędzie. Ten materiał nie jest poradą prawną ani techniczną. Nie wprowadzaj do zestawu prawdziwych danych osobowych.

## Mały model

Model, który mieści się w 16 GB pamięci, jest znacznie słabszy od modeli w chmurze i od większych modeli lokalnych:
- częściej się myli i pomija kroki;
- pisze po polsku zrozumiale, ale z błędami: tworzy nieistniejące słowa, myli odmianę, czasem wtrąca słowa z innych języków;
- w zadaniach z wieloma krokami (asystent ofert) czasem nie kończy pracy.

Do zrozumienia, jak to wszystko działa, wystarczy. Do codziennej pracy w firmie lepiej mieć Maca z większą pamięcią albo osobny serwer z modelem.
