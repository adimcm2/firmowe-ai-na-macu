#!/bin/bash
# Tests of instaluj.sh in a throwaway copy of the repository (nothing is installed, nothing on this Mac changes).
# Run: bash narzedzia/test_instaluj.sh
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"; [ -n "${SRV:-}" ] && kill "$SRV" 2>/dev/null' EXIT
cp "$REPO"/instaluj.sh "$REPO"/odinstaluj.sh "$REPO"/stop.sh "$REPO"/usun.sh "$REPO"/.env.example "$REPO"/compose.yaml "$T"/
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

for f in instaluj.sh odinstaluj.sh stop.sh usun.sh; do check "składnia $f" "bash -n '$T/$f'"; done
# bash 3.2 w macOS bierze bajty polskich znaków za część nazwy zmiennej („$x”) → „unbound variable”; wymagane ${x}
WZOR='[$][A-Za-z_][A-Za-z0-9_]*[^ -~]'
check "zmienne przed polskimi znakami w klamrach" "! LC_ALL=C grep -nE \"\$WZOR\" '$T'/instaluj.sh '$T'/odinstaluj.sh '$T'/stop.sh '$T'/usun.sh"
if command -v shellcheck >/dev/null; then check "shellcheck" "shellcheck -S warning '$T'/instaluj.sh '$T'/stop.sh '$T'/usun.sh"; fi

out=$(cd "$T" && FAM_RAM_GB=16 ./instaluj.sh --etap 1 2>&1)
check "16 GB: zapowiedź zmian pamięci (Docker i oMLX)" "echo \"\$out\" | grep -q 'Docker: 4 GB' && echo \"\$out\" | grep -q 'Aggressive'"
check "16 GB: mniejszy model" "echo \"\$out\" | grep -q 'Qwen3.5-4B-4bit'"
out=$(cd "$T" && FAM_RAM_GB=64 ./instaluj.sh --etap 1 2>&1)
check "64 GB: bez zmian pamięci" "! echo \"\$out\" | grep -q 'Aggressive'"

out=$(cd "$T" && FAM_UDAJ_BRAK=docker FAM_ODPOWIEDZ=n ./instaluj.sh --etap 2 2>&1); rc=$?
check "brak Dockera: link do pobrania" "echo \"\$out\" | grep -q 'docker.com'"
check "brak Dockera: kod wyjścia różny od 0" "[ $rc -ne 0 ]"

# pełna instalacja zaczyna się od zastrzeżeń i rusza dopiero po „t”
out=$(cd "$T" && FAM_UDAJ_BRAK=docker,omlx FAM_ODPOWIEDZ=n ./instaluj.sh 2>&1 </dev/null); rc=$?
check "zastrzeżenia: pokazane przed instalacją (demonstracja, własna odpowiedzialność)" "echo \"\$out\" | grep -q 'na własną odpowiedzialność' && echo \"\$out\" | grep -qi 'nie jest to środowisko produkcyjne'"
check "zastrzeżenia: bez „t” instalacja się nie zaczyna" "[ $rc -ne 0 ] && ! echo \"\$out\" | grep -q 'Etap 1'"
check "zastrzeżenia: README ma sekcję z zastrzeżeniami" "grep -q '^## Zastrzeżenia' '$REPO/README.md' && grep -q 'ZASTRZEZENIA.md' '$REPO/README.md' && [ -f '$REPO/ZASTRZEZENIA.md' ]"
# Docker instaluje użytkownik sam ze strony Dockera, także gdy ma Homebrew
mkdir -p "$T/fbin"; printf '#!/bin/sh\n[ "$1" = --prefix ] && echo /tmp\nexit 0\n' > "$T/fbin/brew"; chmod +x "$T/fbin/brew"
out=$(cd "$T" && PATH="$T/fbin:$PATH" FAM_UDAJ_BRAK=docker FAM_ODPOWIEDZ=n ./instaluj.sh --etap 2 2>&1)
check "Docker: tylko strona pobierania, bez instalacji przez skrypt (nawet z Homebrew)" "! echo \"\$out\" | grep -qi 'brew install'"

out=$(cd "$T" && FAM_UDAJ_BRAK=omlx FAM_ODPOWIEDZ=n ./instaluj.sh --etap 3 2>&1); rc=$?
check "brak oMLX: link do wydań" "echo \"\$out\" | grep -q 'github.com/jundot/omlx/releases'"
check "brak oMLX bez zgody: kod wyjścia różny od 0" "[ $rc -ne 0 ]"
check "brak oMLX: wskazany plik .dmg dla tej wersji" "echo \"\$out\" | grep -q 'oMLX-0.8.5-macos'"
check "brak oMLX: skrypt sam nie pobiera ani nie instaluje" "! echo \"\$out\" | grep -q 'zainstalować w /Applications'"
# po otwarciu strony skrypt czeka sam (bez Entera): otwiera pobrany plik i rusza dalej, gdy aplikacja jest w Aplikacjach
T4=$(mktemp -d); mkdir -p "$T4/apps" "$T4/pob" "$T4/bin"; : > "$T4/pob/oMLX-0.8.5-macos26-27.dmg"
cat > "$T4/bin/open" <<FAKE
#!/bin/sh
echo "\$*" >> "$T4/open.log"
case "\$1" in *.dmg) mkdir -p "$T4/apps/oMLX.app/Contents"; : > "$T4/apps/oMLX.app/Contents/Info.plist" ;; esac
FAKE
chmod +x "$T4/bin/open"
out=$(cd "$T" && PATH="$T4/bin:$PATH" FAM_APLIKACJE="$T4/apps" FAM_POBRANE="$T4/pob" FAM_CZEKAJ_S=30 FAM_ODPOWIEDZ=t ./instaluj.sh --etap 3 2>&1 </dev/null)
check "oMLX: pobrany plik .dmg skrypt otwiera sam" "grep -q 'pob/oMLX-0.8.5-macos26-27.dmg' '$T4/open.log'"
check "oMLX: podpowiedź, co przeciągnąć" "echo \"\$out\" | grep -q 'przeciągnij ikonę oMLX'"
check "oMLX: skrypt rusza dalej, gdy aplikacja się pojawi (dochodzi do kontroli podpisu)" "echo \"\$out\" | grep -q 'Podpis aplikacji oMLX'"
rm -rf "$T4/apps/oMLX.app" "$T4/pob/oMLX-0.8.5-macos26-27.dmg"
out=$(cd "$T" && PATH="$T4/bin:$PATH" FAM_APLIKACJE="$T4/apps" FAM_POBRANE="$T4/pob" FAM_CZEKAJ_S=1 FAM_ODPOWIEDZ=t ./instaluj.sh --etap 3 2>&1 </dev/null); rc=$?
check "oMLX: gdy aplikacja się nie pojawi, jasny komunikat i kod różny od 0" "[ $rc -ne 0 ] && echo \"\$out\" | grep -q 'Nie widzę oMLX w Aplikacjach'"
rm -rf "$T4"

(cd "$T" && FAM_ODPOWIEDZ=n FAM_OMLX_KLUCZ=test-klucz ./instaluj.sh --etap 4 >/dev/null 2>&1)
check ".env utworzony z trybem 600" "[ -f '$T/.env' ] && [ \"\$(stat -f %Lp '$T/.env')\" = 600 ]"
check ".env ma losowy master key" "grep -Eq '^LITELLM_MASTER_KEY=sk-[0-9a-f]{48}$' '$T/.env'"
sum1=$(shasum "$T/.env")
(cd "$T" && FAM_ODPOWIEDZ=n FAM_OMLX_KLUCZ=test-klucz ./instaluj.sh --etap 4 >/dev/null 2>&1)
check "drugi przebieg nie zmienia .env" "[ \"\$(shasum '$T/.env')\" = \"$sum1\" ]"

# .env skopiowany ręcznie z .env.example: skrypt podmienia wartości-wzory na losowe
T2=$(mktemp -d); cp "$T"/instaluj.sh "$T"/.env.example "$T2"/; cp "$T2"/.env.example "$T2"/.env
(cd "$T2" && HOME="$T2" FAM_ODPOWIEDZ=n FAM_OMLX_KLUCZ=k ./instaluj.sh --etap 4 >/dev/null 2>&1)
check "wzory z .env.example zastąpione" "! grep -q 'wpisz-losowa-wartosc' '$T2/.env' && grep -Eq '^LITELLM_MASTER_KEY=sk-[0-9a-f]{48}$' '$T2/.env'"
# własny port oMLX w .env zostaje, gdy nie ma ustawień oMLX
sed -i '' 's/^OMLX_PORT=.*/OMLX_PORT=8081/' "$T2/.env"
(cd "$T2" && HOME="$T2" FAM_ODPOWIEDZ=n ./instaluj.sh --etap 4 >/dev/null 2>&1)
check "OMLX_PORT z .env nie jest nadpisywany" "grep -q '^OMLX_PORT=8081$' '$T2/.env'"
rm -rf "$T2"

# odinstaluj.sh: usuwa tylko to, co zapisał instalator, i tylko po „t”
T3=$(mktemp -d); cp "$T"/odinstaluj.sh "$T"/compose.yaml "$T3"/
przygotuj() {  # $1: czy instalator zapisał opencode i Dockera w śladzie
  rm -rf "$T3/dom" "$T3/.env" "$T3/.zainstalowane"; mkdir -p "$T3/dom/.local/bin"
  mkdir -p "$T3/dom/.omlx/cache/a" "$T3/dom/.local/share/opencode" "$T3/dom/Downloads"
  : > "$T3/dom/.omlx/cache/a/plik"; : > "$T3/dom/.omlx/settings.json"; : > "$T3/dom/.local/share/opencode/opencode.db"
  : > "$T3/dom/Downloads/Docker.dmg"; : > "$T3/dom/Downloads/oMLX-0.8.5-macos26-27.dmg"
  echo '#!/bin/sh' > "$T3/dom/.local/bin/opencode"; echo "OMLX_API_KEY=k" > "$T3/.env"
  [ "$1" = slad ] && printf 'opencode=zainstalowany\ndocker_app=strona\n' > "$T3/.zainstalowane"
  return 0
}
przygotuj slad
out=$(cd "$T3" && HOME="$T3/dom" FAM_UDAJ_BRAK=docker,omlx FAM_ODPOWIEDZ=n ./odinstaluj.sh 2>&1)
check "odinstaluj, odpowiedź „n”: nic nie usunięte" "[ -f '$T3/.env' ] && [ -f '$T3/dom/.local/bin/opencode' ] && [ -f '$T3/.zainstalowane' ]"
check "odinstaluj: opis usunięcia Docker Desktop" "echo \"\$out\" | grep -q 'Docker Desktop'"
check "odinstaluj, „n”: pamięć podręczna oMLX i historia opencode zostają" "[ -f '$T3/dom/.omlx/cache/a/plik' ] && [ -f '$T3/dom/.local/share/opencode/opencode.db' ]"
check "odinstaluj: wskazuje pobrane pliki instalacyjne" "echo \"\$out\" | grep -q 'Docker.dmg' && echo \"\$out\" | grep -q 'oMLX-0.8.5-macos26-27.dmg'"
out=$(cd "$T3" && HOME="$T3/dom" FAM_UDAJ_BRAK=docker,omlx FAM_ODPOWIEDZ=t ./odinstaluj.sh 2>&1)
check "odinstaluj, „t”: opencode z instalatora usunięty" "[ ! -e '$T3/dom/.local/bin/opencode' ]"
check "odinstaluj, „t”: .env usunięty" "[ ! -e '$T3/.env' ]"
check "odinstaluj, „t”: pamięć podręczna oMLX usunięta, ustawienia oMLX zostają" "[ ! -e '$T3/dom/.omlx/cache' ] && [ -f '$T3/dom/.omlx/settings.json' ]"
check "odinstaluj, „t”: historia opencode z instalatora usunięta" "[ ! -e '$T3/dom/.local/share/opencode' ]"
check "odinstaluj: bez Dockera nie próbuje go uruchamiać" "! echo \"\$out\" | grep -q 'czekam na Dockera'"
check "odinstaluj, „t”: w śladzie zostaje tylko to, czego skrypt nie cofnął" "[ \"\$(cat '$T3/.zainstalowane')\" = 'docker_app=strona' ]"
przygotuj bez
out=$(cd "$T3" && HOME="$T3/dom" FAM_UDAJ_BRAK=docker,omlx FAM_ODPOWIEDZ=t ./odinstaluj.sh 2>&1)
check "odinstaluj: cudzy opencode zostaje" "[ -f '$T3/dom/.local/bin/opencode' ] && [ -f '$T3/dom/.local/share/opencode/opencode.db' ]"
check "odinstaluj: Docker sprzed instalacji zostaje" "echo \"\$out\" | grep -q 'był na tym Macu przed instalacją'"
rm -rf "$T3"

python3 -m http.server 4999 --bind 127.0.0.1 >/dev/null 2>&1 & SRV=$!
sleep 1
out=$(cd "$T" && FAM_PORTY=4999 ./instaluj.sh --porty 2>&1); rc=$?
check "zajęty port: komunikat" "echo \"\$out\" | grep -q 'Port 4999 jest zajęty'"
check "zajęty port: kod wyjścia różny od 0" "[ $rc -ne 0 ]"

( cd "$T" && ./instaluj.sh --menu </dev/null >/dev/null 2>&1 ) & MP=$!
for _ in 1 2 3 4 5; do kill -0 $MP 2>/dev/null || break; sleep 1; done
if kill -0 $MP 2>/dev/null; then kill $MP; echo "FAIL menu kończy się przy końcu wejścia"; fail=1; else echo "ok   menu kończy się przy końcu wejścia"; fi

printf 'UI_USERNAME=admin\nUI_PASSWORD=haslo-testowe-123\n' > "$T/.env"
out=$(cd "$T" && ./instaluj.sh --menu </dev/null 2>&1)
check "menu: adres panelu bramy z loginem i hasłem" "echo \"\$out\" | grep -q 'http://localhost:4000/ui' && echo \"\$out\" | grep -q 'login: admin' && echo \"\$out\" | grep -q 'haslo-testowe-123'"
check "menu: adres Phoenix i nazwa projektu" "echo \"\$out\" | grep 'http://localhost:6006' | grep -q 'firmowe-ai'"
check "menu przy wyjściu: jak zatrzymać i że nic nie startuje samo" "echo \"\$out\" | grep -q './stop.sh' && echo \"\$out\" | grep -q 'nie uruchamiają się same'"
check "menu przy wyjściu: dostęp tylko z tego Maca" "echo \"\$out\" | grep -q 'tylko z tego Maca'"
rm -f "$T/.env"
check "kontenery bez autostartu (restart: \"no\")" "! grep -n 'restart:' '$T/compose.yaml' | grep -v 'restart: \"no\"'"
check "porty tylko na 127.0.0.1" "! grep -n 'ports:' '$T/compose.yaml' | grep -v '\"127.0.0.1:'"

[ $fail -eq 0 ] && echo "wszystkie testy przeszły" || echo "SĄ BŁĘDY"
exit $fail
