#!/bin/bash
# Firmowe AI na Macu: instalacja i uruchomienie krok po kroku, pod Twoim nadzorem.
#
#   ./instaluj.sh             wszystkie etapy po kolei, potem menu
#   ./instaluj.sh --etap N    tylko etap N (1–7), np. po poprawieniu czegoś ręcznie
#   ./instaluj.sh --menu      od razu menu (gdy wszystko już działa)
#
# Docker Desktop i oMLX instalujesz sam ze stron producentów (skrypt je otwiera i sprawdza wynik). Przed każdym
# pobraniem skrypt mówi, co zrobi, i czeka na „t”. Etapy już zrobione pomija,
# więc można go uruchamiać wiele razy. Te same etapy, ręcznie: docs/instalacja-reczna.md (ta sama numeracja).
# bash 3.2 (wbudowany w macOS): bez tablic asocjacyjnych.

set -u
cd "$(dirname "$0")" || exit 1

# --- wersje sprawdzone dla tego materiału -------------------------------------------------------------------
OMLX_WERSJA=0.8.5
OMLX_TEAM_ID=PSK5Q5T46L                     # podpis wydawcy oMLX (Developer ID), sprawdzany przed instalacją
OMLX_WYDANIA=https://github.com/jundot/omlx/releases
OPENCODE_WERSJA=2.4.5
OPENCODE_SHA256=97077ee772f5ec5f6a5ab9c8365b1022c3fe83368f4aec83d38eb544dfb3400e   # opencode-darwin-arm64.zip v2.4.5
OPENCODE_URL=https://github.com/anomalyco/opencode/releases/download/v$OPENCODE_WERSJA/opencode-darwin-arm64.zip
MODEL_16GB=mlx-community/Qwen3.5-4B-4bit     # domyślny dla Maców z 16 GB
MODEL_24GB=mlx-community/Qwen3.5-9B-4bit     # dla 24 GB i więcej
MIEJSCE_GB=20                               # obrazy Dockera (~6,5 GB) + model (~3–6 GB) + zapas
PORTY=${FAM_PORTY:-"4000 6006"}

B=$'\033[1m'; R=$'\033[31m'; G=$'\033[32m'; Y=$'\033[33m'; X=$'\033[0m'

etap()  { echo; echo "${B}== Etap $1: $2${X}"; }
ok()    { echo "  ${G}✓${X} $*"; }
info()  { echo "  · $*"; }
uwaga() { echo "  ${Y}!${X} $*"; }
blad()  { echo "  ${R}✗${X} $*"; echo "  Instrukcja ręczna: docs/instalacja-reczna.md, etap ${ETAP:-?}."; exit 1; }
udaj_brak() { case ",${FAM_UDAJ_BRAK:-}," in *",$1,"*) return 0 ;; esac; return 1; }   # tryb próby (testy)

pytaj() {  # pytaj "pytanie" → 0 gdy „t”
  local odp
  if [ -n "${FAM_ODPOWIEDZ:-}" ]; then odp=$FAM_ODPOWIEDZ; else read -r -p "  $1 [t/N] " odp; fi
  case "$odp" in t|T|tak|y|Y) return 0 ;; esac
  return 1
}

czekaj() {  # czekaj "opis" sekundy komenda...
  local opis=$1 ile=$2 i; shift 2
  printf "  … %s " "$opis"
  for ((i = 0; i < ile; i += 3)); do
    if "$@" >/dev/null 2>&1; then echo "${G}gotowe${X}"; return 0; fi
    printf "."; sleep 3
  done
  echo; return 1
}

APLIKACJE=${FAM_APLIKACJE:-/Applications}
POBRANE=${FAM_POBRANE:-$HOME/Downloads}
czekaj_na_aplikacje() {  # czekaj_na_aplikacje "oMLX" oMLX.app 'oMLX-*.dmg': bez Entera; pobrany plik otwiera sam
  local nazwa=$1 app="$APLIKACJE/$2" wzor=$3 limit=${FAM_CZEKAJ_S:-1800} i otwarty="" plik rozm poprz=""
  echo "  Skrypt czeka sam i nic nie musisz tu naciskać. Gdy plik się pobierze, skrypt go otworzy."
  printf "  … czekam na %s w Aplikacjach (do 30 min) " "$nazwa"
  for ((i = 0; i < limit; i += 3)); do
    if [ -f "$app/Contents/Info.plist" ]; then   # jest; czekam jeszcze, aż Finder skończy kopiować (rozmiar stoi)
      rozm=$(du -sk "$app" 2>/dev/null | cut -f1)
      if [ "$rozm" = "$poprz" ]; then echo "${G}gotowe${X}"; return 0; fi
      poprz=$rozm
    elif [ -z "$otwarty" ]; then
      # shellcheck disable=SC2086
      plik=$(ls -t "$POBRANE"/$wzor 2>/dev/null | head -1)
      if [ -n "$plik" ]; then
        otwarty=1; echo
        echo "  Plik $(basename "$plik") jest pobrany, otwieram go. W oknie, które się pokaże,"
        echo "  ${B}przeciągnij ikonę ${nazwa} na folder Applications${X}. Potem skrypt sam pójdzie dalej."
        open "$plik"
        printf "  … czekam na %s w Aplikacjach " "$nazwa"
      fi
    fi
    printf "."; sleep 3
  done
  echo; return 1
}

env_get() { [ -f .env ] && grep -E "^$1=" .env | tail -1 | cut -d= -f2-; }
env_set() {  # env_set NAZWA wartość (bez wypisywania wartości)
  local tmp; tmp=$(mktemp)
  if grep -qE "^$1=" .env; then
    awk -v k="$1" -v v="$2" 'BEGIN{FS=OFS="="} $1==k {print k "=" v; next} {print}' .env > "$tmp"
  else
    cat .env > "$tmp"; echo "$1=$2" >> "$tmp"
  fi
  cat "$tmp" > .env; rm -f "$tmp"
}

omlx_port() {  # kolejność: FAM_OMLX_PORT > .env > ustawienia oMLX > 8000
  [ -n "${FAM_OMLX_PORT:-}" ] && { echo "$FAM_OMLX_PORT"; return; }
  [ -n "$(env_get OMLX_PORT)" ] && { env_get OMLX_PORT; return; }
  plutil -extract server.port raw -o - "$HOME/.omlx/settings.json" 2>/dev/null || echo 8000
}
omlx_klucz_z_ustawien() { plutil -extract auth.api_key raw -o - "$HOME/.omlx/settings.json" 2>/dev/null; }
omlx_api() {  # omlx_api METODA ścieżka [json]
  curl -s -m 30 -X "$1" "http://127.0.0.1:$(omlx_port)$2" -H "Authorization: Bearer $(env_get OMLX_API_KEY)" \
       -H 'Content-Type: application/json' ${3:+-d "$3"}
}
omlx_dziala() { ! udaj_brak omlx && curl -s -m 3 -o /dev/null "http://127.0.0.1:$(omlx_port)/health"; }
docker_dziala() { ! udaj_brak docker && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; }
model_nazwa() { basename "$1"; }
# Ślad instalacji: co zrobił ten skrypt (i jakie były ustawienia przed zmianą). Czyta go ./odinstaluj.sh,
# żeby cofnąć tylko nasze zmiany, a nie to, co było na Macu wcześniej.
SLAD=.zainstalowane
slad() { grep -q "^$1=" "$SLAD" 2>/dev/null || echo "$1=$2" >> "$SLAD"; }          # pierwsza wartość zostaje
slad_dodaj() { grep -qxF "$1=$2" "$SLAD" 2>/dev/null || echo "$1=$2" >> "$SLAD"; }  # lista (np. obrazy)
ram_gb() { echo "${FAM_RAM_GB:-$(( $(sysctl -n hw.memsize) / 1073741824 ))}"; }
DOCKER_PAMIEC_GB=4                          # na Macu z ≤ 24 GB: tyle wystarcza kontenerom, reszta zostaje dla modelu
DOCKER_USTAWIENIA="$HOME/Library/Group Containers/group.com.docker/settings-store.json"
json_pole() { plutil -extract "$1" raw -o - - 2>/dev/null; }   # json_pole ścieżka.klucza < plik.json
blad_pamieci() {  # zamienia angielski komunikat oMLX o pamięci na wskazówkę po polsku
  case "$1" in *"memory ceiling"*|*"memory guard"*|*"does not fit"*)
    blad "Modelowi zabrakło pamięci: oMLX uznał, że model się nie zmieści. Uruchom ./instaluj.sh --etap 2, a potem --etap 5,
    żeby zmniejszyć pamięć Dockera do ${DOCKER_PAMIEC_GB} GB i ustawić w oMLX poziom rezerwy „Aggressive”. Zamknij też programy, które zajmują dużo pamięci
    (np. przeglądarkę z wieloma kartami). Ręcznie: Docker Desktop → Settings → Resources → Memory oraz panel oMLX → Settings → Reserve level." ;;
  esac
}

# --- Etap 1: sprawdzenie Maca ---------------------------------------------------------------------------------
etap1() {
  ETAP=1; etap 1 "sprawdzenie Maca"
  [ "$(uname -m)" = arm64 ] || blad "Ten zestaw wymaga Maca z procesorem Apple (M1 lub nowszy): model działa na GPU Apple."
  ok "procesor Apple ($(sysctl -n machdep.cpu.brand_string 2>/dev/null))"
  MACOS=$(sw_vers -productVersion); MACOS_GL=${MACOS%%.*}
  [ "$MACOS_GL" -ge 15 ] || blad "oMLX wymaga macOS 15 (Sequoia) lub nowszego, a masz $MACOS."
  ok "macOS $MACOS"
  RAM_GB=$(ram_gb)
  WOLNE_GB=$(df -g "$HOME" | awk 'NR==2 {print $4}')
  ok "pamięć: ${RAM_GB} GB, wolne miejsce na dysku: ${WOLNE_GB} GB"
  [ "$WOLNE_GB" -ge "$MIEJSCE_GB" ] || uwaga "Zalecane co najmniej ${MIEJSCE_GB} GB wolnego miejsca. Zwolnij miejsce, bo inaczej pobieranie może się nie udać."
  if [ "$RAM_GB" -lt 16 ]; then
    uwaga "Mniej niż 16 GB pamięci: brama zadziała, ale dla modelu lokalnego może zabraknąć pamięci."
  fi
  if [ "$RAM_GB" -le 24 ]; then
    info "przy ${RAM_GB} GB pamięć trzeba podzielić między kontenery i model. W etapach 2 i 5 skrypt zaproponuje:"
    info "  Docker: ${DOCKER_PAMIEC_GB} GB pamięci; oMLX: poziom rezerwy „Aggressive” (więcej pamięci dla modelu)."
  fi
  if [ -z "$(env_get LOKALNY_MODEL_REPO)" ]; then
    if [ "$RAM_GB" -ge 24 ]; then MODEL_REPO=$MODEL_24GB; else MODEL_REPO=$MODEL_16GB; fi
  else
    MODEL_REPO=$(env_get LOKALNY_MODEL_REPO)
  fi
  info "proponowany model lokalny: $MODEL_REPO"
}

# --- Etap 2: Docker Desktop -----------------------------------------------------------------------------------
etap2() {
  ETAP=2; etap 2 "Docker Desktop"
  if docker_dziala; then ok "Docker działa ($(docker version --format '{{.Server.Version}}' 2>/dev/null))"; docker_pamiec; return; fi
  if ! udaj_brak docker && [ -d /Applications/Docker.app ]; then
    info "Docker Desktop jest zainstalowany, uruchamiam go."
    open -a Docker
    czekaj "czekam na Dockera (do 3 min)" 180 docker info || blad "Docker się nie uruchomił. Otwórz Docker Desktop ręcznie i uruchom ten etap jeszcze raz."
    docker_pamiec; return
  fi
  echo "  Docker Desktop uruchamia bramę, ochronę danych i bazę w kontenerach."
  echo "  Pobierz go ze strony: ${B}https://www.docker.com/products/docker-desktop/${X} (wersja „Apple Silicon”)."
  echo "  Licencja: darmowy do nauki i w małych firmach; w większych firmach wymaga płatnej subskrypcji."
  echo "  Zainstalujesz go sam: skrypt otworzy stronę pobierania i poczeka. Przy pierwszym uruchomieniu Dockera zaakceptuj"
  echo "  licencję i wybierz zalecane ustawienia (macOS zapyta o hasło do Maca). Logowanie do konta Docker możesz pominąć."
  pytaj "Otworzyć stronę pobierania Dockera w przeglądarce?" || blad "Bez Dockera nie da się przejść dalej. Zainstaluj go i uruchom ten etap jeszcze raz."
  udaj_brak docker || open "https://www.docker.com/products/docker-desktop/"
  echo "  Na stronie wybierz wersję „Apple Silicon”."
  udaj_brak docker && blad "Docker nie jest zainstalowany (tryb próby)."
  czekaj_na_aplikacje Docker Docker.app 'Docker*.dmg' \
    || blad "Nie widzę Dockera w Aplikacjach. Pobierz Docker.dmg, otwórz go, przeciągnij Docker na folder Applications i uruchom ten etap jeszcze raz."
  slad docker_app strona
  open -a Docker 2>/dev/null
  czekaj "czekam na Dockera (do 3 min)" 180 docker info || blad "Docker nie odpowiada. Uruchom Docker Desktop, a potem ten etap jeszcze raz."
  docker_pamiec
}

docker_pamiec() {  # na Macu z ≤ 24 GB: Docker domyślnie bierze połowę pamięci, a model potrzebuje jej więcej
  local ram mem_gb
  ram=$(ram_gb); [ "$ram" -le 24 ] || return 0
  mem_gb=$(( $(docker info --format '{{.MemTotal}}' 2>/dev/null || echo 0) / 1000000000 ))
  if [ "$mem_gb" -le $((DOCKER_PAMIEC_GB + 1)) ]; then ok "Docker ma przydzielone ok. ${mem_gb} GB pamięci"; return 0; fi
  echo "  Docker Desktop ma przydzielone ok. ${mem_gb} GB z ${ram} GB pamięci Maca. Kontenerom wystarczy ${DOCKER_PAMIEC_GB} GB,"
  echo "  a bez tej zmiany dla modelu lokalnego zabraknie pamięci."
  echo "  Uwaga: Docker uruchomi się ponownie. Jeśli masz w nim inne działające kontenery, zostaną zatrzymane,"
  echo "  a limit ${DOCKER_PAMIEC_GB} GB obejmie także je. Zmianę cofa ./odinstaluj.sh."
  if pytaj "Zmniejszyć pamięć Dockera do ${DOCKER_PAMIEC_GB} GB? Docker uruchomi się ponownie (ok. minuty)."; then
    osascript -e 'quit app "Docker"' >/dev/null 2>&1
    czekaj "zamykam Dockera" 90 sh -c '! pgrep -xq com.docker.backend' || blad "Docker się nie zamknął. Zamknij go ręcznie i uruchom ten etap jeszcze raz."
    [ -f "$DOCKER_USTAWIENIA" ] || echo '{}' > "$DOCKER_USTAWIENIA"
    slad docker_pamiec_przed "$(plutil -extract MemoryMiB raw -o - "$DOCKER_USTAWIENIA" 2>/dev/null || echo domyslna)"
    plutil -replace MemoryMiB -integer $((DOCKER_PAMIEC_GB * 1024)) "$DOCKER_USTAWIENIA" \
      || blad "Nie udało się zapisać ustawień Dockera. Ustaw ręcznie: Docker Desktop → Settings → Resources → Memory: ${DOCKER_PAMIEC_GB} GB."
    open -a Docker
    czekaj "czekam na Dockera (do 3 min)" 180 docker info || blad "Docker się nie uruchomił. Otwórz Docker Desktop ręcznie i uruchom ten etap jeszcze raz."
    ok "Docker ma teraz ok. $(( $(docker info --format '{{.MemTotal}}') / 1000000000 )) GB pamięci"
  else
    uwaga "Zmień to ręcznie: Docker Desktop → Settings → Resources → Memory: ${DOCKER_PAMIEC_GB} GB, potem „Apply & restart”."
  fi
}

# --- Etap 3: oMLX ---------------------------------------------------------------------------------------------
etap3() {
  ETAP=3; etap 3 "oMLX (serwer modeli na GPU Maca)"
  if ! udaj_brak omlx && [ -d "$APLIKACJE/oMLX.app" ]; then
    ok "oMLX jest zainstalowany"
  else
    echo "  oMLX to darmowa aplikacja (licencja Apache 2.0), która uruchamia modele na GPU Maca: $OMLX_WYDANIA"
    if [ "${MACOS_GL:-$(sw_vers -productVersion | cut -d. -f1)}" -ge 26 ]; then WAR=macos26-27; else WAR=macos15-sequoia; fi
    PLIK="oMLX-$OMLX_WERSJA-$WAR.dmg"
    echo "  Zainstalujesz go sam: skrypt otworzy stronę wydania $OMLX_WERSJA. Na dole strony (część „Assets”) kliknij plik"
    echo "  ${B}$PLIK${X}, żeby go pobrać. Resztę skrypt podpowie. oMLX uruchomi skrypt, nie Ty."
    pytaj "Otworzyć stronę pobierania oMLX w przeglądarce?" || blad "Zainstaluj oMLX ręcznie: $OMLX_WYDANIA (plik $PLIK), potem uruchom ten etap jeszcze raz."
    udaj_brak omlx && blad "oMLX nie jest zainstalowany (tryb próby)."
    open "$OMLX_WYDANIA/tag/v$OMLX_WERSJA"
    czekaj_na_aplikacje oMLX oMLX.app 'oMLX-*.dmg' \
      || blad "Nie widzę oMLX w Aplikacjach. Pobierz plik $PLIK, otwórz go, przeciągnij oMLX na folder Applications i uruchom ten etap jeszcze raz."
    TEAM=$(codesign -dv "$APLIKACJE/oMLX.app" 2>&1 | sed -n 's/^TeamIdentifier=//p')
    if [ "$TEAM" != "$OMLX_TEAM_ID" ] || ! spctl -a "$APLIKACJE/oMLX.app" 2>/dev/null; then
      blad "Podpis aplikacji oMLX się nie zgadza (oczekiwany $OMLX_TEAM_ID). Nie uruchamiaj jej: usuń ją i pobierz ponownie z $OMLX_WYDANIA."
    fi
    slad omlx_app zainstalowany
    ok "oMLX zainstalowany (podpis $OMLX_TEAM_ID, poświadczony przez Apple)"
  fi
  if omlx_dziala; then ok "serwer oMLX działa na porcie $(omlx_port)"; return; fi
  udaj_brak omlx && blad "oMLX nie działa (tryb próby)."
  info "uruchamiam oMLX"
  open -a oMLX
  if ! czekaj "czekam na serwer oMLX" 15 omlx_dziala; then
    echo "  Przy pierwszym uruchomieniu oMLX pokazuje okno powitalne. Przejdź je tak:"
    echo "   1. „Get Started”."
    echo "   2. Port zostaw 8000, folder na modele zostaw domyślny."
    echo "   3. API Key: kliknij przycisk generowania losowego klucza obok pola. Ten klucz jest też"
    echo "      hasłem do panelu oMLX. Nie musisz go przepisywać: skrypt odczyta go za Twoją zgodą."
    echo "   4. „Start Server” i poczekaj na „All set!”. Okno możesz potem zamknąć."
    echo "  Skrypt czeka sam: pójdzie dalej, gdy serwer oMLX wystartuje."
    until czekaj "czekam na serwer oMLX (do 5 min)" 300 omlx_dziala; do
      pytaj "Serwer oMLX jeszcze nie odpowiada. Czekać dalej?" \
        || blad "Serwer oMLX nie odpowiada. Otwórz oMLX z paska menu, włącz serwer (Start Server) i uruchom ten etap jeszcze raz."
    done
  fi
  ok "serwer oMLX działa na porcie $(omlx_port)"
}

omlx_pamiec() {  # na Macu z ≤ 24 GB: poziom rezerwy „Aggressive” zostawia macOS mniej, a modelowi więcej pamięci
  local ram poziom klucz
  ram=$(ram_gb); [ "$ram" -le 24 ] || return 0
  klucz=$(env_get OMLX_API_KEY)
  [ -n "$klucz" ] || return 0
  poziom=$(curl -s -m 10 "http://127.0.0.1:$(omlx_port)/admin/api/global-settings" -H "Authorization: Bearer $klucz" | json_pole memory.memory_guard_tier)
  case "$poziom" in
    aggressive|custom) ok "oMLX: poziom rezerwy pamięci „${poziom}”"; return 0 ;;
    "") return 0 ;;
  esac
  echo "  oMLX ma poziom rezerwy „${poziom}”: zostawia dużo pamięci dla macOS i innych programów. Przy ${ram} GB i działających"
  echo "  kontenerach model się wtedy nie mieści. Poziom „Aggressive” oddaje modelowi prawie całą wolną pamięć"
  echo "  (przy wielu otwartych programach Mac może wtedy zwolnić)."
  if pytaj "Ustawić w oMLX poziom rezerwy „Aggressive”?"; then
    curl -s -m 10 -X POST "http://127.0.0.1:$(omlx_port)/admin/api/global-settings" -H "Authorization: Bearer $klucz" \
         -H 'Content-Type: application/json' -d '{"memory_guard_tier":"aggressive"}' | grep -q '"success": *true' \
      && { slad omlx_poziom_przed "$poziom"; ok "oMLX: poziom rezerwy „Aggressive”"; } \
      || uwaga "Nie udało się. Ustaw ręcznie: panel oMLX (http://127.0.0.1:$(omlx_port)/admin) → Settings → Reserve level: Aggressive."
  else
    uwaga "Ustawisz to później w panelu oMLX (http://127.0.0.1:$(omlx_port)/admin) → Settings → Reserve level: Aggressive."
  fi
}

# --- Etap 5: model --------------------------------------------------------------------------------------------
etap5() {
  ETAP=5; etap 5 "model lokalny"
  [ -f .env ] || utworz_env
  [ -n "$(env_get OMLX_API_KEY)" ] || blad "Brak OMLX_API_KEY w .env (etap 4)."
  omlx_pamiec
  WLASNY=$(env_get LOKALNY_MODEL)
  if [ -n "$WLASNY" ] && omlx_api GET /v1/models | grep -q "\"$WLASNY\""; then   # model wybrany wcześniej zostaje
    M=$WLASNY; MODEL_REPO=$(env_get LOKALNY_MODEL_REPO)
  else
    MODEL_REPO=${MODEL_REPO:-$(env_get LOKALNY_MODEL_REPO)}; MODEL_REPO=${MODEL_REPO:-$MODEL_16GB}
    M=$(model_nazwa "$MODEL_REPO")
  fi
  if omlx_api GET /v1/models | grep -q "\"$M\""; then
    ok "model $M jest w oMLX"
  else
    pytaj "Pobrać model $MODEL_REPO (ok. 3–7 GB) z Hugging Face do oMLX?" \
      || blad "Pobierz model w panelu oMLX (http://127.0.0.1:$(omlx_port)/admin → Models → Downloader: $MODEL_REPO) i uruchom ten etap jeszcze raz."
    omlx_api POST /admin/api/hf/download "{\"repo_id\":\"$MODEL_REPO\"}" | grep -q '"success":true' \
      || blad "oMLX nie przyjął pobierania. Pobierz model w panelu oMLX (Models → Downloader): $MODEL_REPO"
    slad_dodaj model "$M"
    printf "  … pobieram "
    START=$(date +%s); OSTATNI=-1; ZMIANA=$START
    while :; do
      ST=$(omlx_api GET /admin/api/hf/tasks | tr '{' '\n' | grep "\"repo_id\":\"$MODEL_REPO\"" | tail -1)
      case "$ST" in
        *'"status":"completed"'*) echo "${G}gotowe${X}"; break ;;
        *'"status":"failed"'*|*'"status":"error"'*) echo; blad "Pobieranie się nie udało (szczegóły w panelu oMLX: Models → Downloader)." ;;
      esac
      P=$(echo "$ST" | sed -n 's/.*"progress":\([0-9]*\).*/\1/p'); printf "\r  … pobieram %s%% " "${P:-0}"
      [ "${P:-0}" != "$OSTATNI" ] && { OSTATNI=${P:-0}; ZMIANA=$(date +%s); }
      if [ $(( $(date +%s) - ZMIANA )) -gt 600 ] || [ $(( $(date +%s) - START )) -gt 5400 ]; then
        echo; blad "Pobieranie nie posuwa się od 10 minut (albo trwa już ponad 1,5 godziny). Sprawdź panel oMLX (Models → Downloader) i uruchom ten etap jeszcze raz."
      fi
      sleep 5
    done
  fi
  env_set LOKALNY_MODEL "$M"; [ -n "$MODEL_REPO" ] && env_set LOKALNY_MODEL_REPO "$MODEL_REPO"
  printf "  … próba odpowiedzi modelu (pierwsze ładowanie do pamięci trwa do minuty) "
  ODP=$(curl -s -m 180 "http://127.0.0.1:$(omlx_port)/v1/chat/completions" -H "Authorization: Bearer $(env_get OMLX_API_KEY)" \
        -H 'Content-Type: application/json' -d "{\"model\":\"$M\",\"messages\":[{\"role\":\"user\",\"content\":\"Powiedz: działa\"}],\"max_tokens\":200}")
  echo "$ODP" | grep -q '"choices"' && echo "${G}odpowiada${X}" || { echo; blad_pamieci "$ODP"; blad "Model nie odpowiada: $(echo "$ODP" | head -c 200)"; }
}

# --- Etap 4: konfiguracja (.env) ------------------------------------------------------------------------------
utworz_env() {
  if [ -f .env ]; then return; fi
  umask 077
  sed -e "s/^LITELLM_MASTER_KEY=.*/LITELLM_MASTER_KEY=sk-$(openssl rand -hex 24)/" \
      -e "s/^LITELLM_SALT_KEY=.*/LITELLM_SALT_KEY=$(openssl rand -hex 24)/" \
      -e "s/^POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$(openssl rand -hex 24)/" \
      -e "s/^UI_PASSWORD=.*/UI_PASSWORD=$(openssl rand -hex 12)/" .env.example > .env
  chmod 600 .env
  ok "utworzono .env z losowymi hasłami (tylko na tym komputerze)"
}

etap4() {
  ETAP=4; etap 4 "konfiguracja (.env)"
  if [ -f .env ]; then
    ok "plik .env już istnieje: hasła zostają bez zmian"
    local n v zmiana=0
    for n in LITELLM_MASTER_KEY LITELLM_SALT_KEY POSTGRES_PASSWORD UI_PASSWORD; do   # wzory z .env.example → losowe
      v=$(env_get "$n")
      case "$v" in ""|*wpisz-losowa-wartosc*)
        if [ "$n" = LITELLM_MASTER_KEY ]; then env_set "$n" "sk-$(openssl rand -hex 24)"; else env_set "$n" "$(openssl rand -hex 24)"; fi
        zmiana=1 ;;
      esac
    done
    [ $zmiana -eq 1 ] && ok "przykładowe wartości w .env zastąpione losowymi hasłami"
  else
    utworz_env
  fi
  [ -n "$(env_get OMLX_PORT)" ] || env_set OMLX_PORT "$(omlx_port)"
  if [ -z "$(env_get OMLX_API_KEY)" ]; then
    K=${FAM_OMLX_KLUCZ:-}
    if [ -z "$K" ] && [ -n "$(omlx_klucz_z_ustawien)" ] && pytaj "Odczytać klucz API z ustawień oMLX (~/.omlx/settings.json) i zapisać go tylko w .env?"; then
      K=$(omlx_klucz_z_ustawien)
    fi
    if [ -z "$K" ] && [ -z "${FAM_ODPOWIEDZ:-}" ]; then
      read -r -s -p "  Wklej klucz API ustawiony w oknie powitalnym oMLX (nie będzie widoczny): " K; echo
    fi
    if [ -n "$K" ]; then env_set OMLX_API_KEY "$K"; ok "klucz oMLX zapisany w .env"
    else uwaga "Brak klucza oMLX: wpisz OMLX_API_KEY w .env przed etapem 5 (klucz znajdziesz w panelu oMLX: http://127.0.0.1:8000/admin → Settings)."; fi
  else
    ok "klucz oMLX jest już w .env"
  fi
  if [ -z "$(env_get OPENAI_API_KEY)" ] && pytaj "Dodać klucz OpenAI (opcjonalnie; bez niego działa wszystko poza modelem chmura-gpt)?"; then
    uwaga "Najpierw ustaw limit wydatków na platform.openai.com → Limits."
    read -r -s -p "  Wklej klucz OpenAI (nie będzie widoczny): " K; echo
    [ -n "$K" ] && env_set OPENAI_API_KEY "$K" && ok "klucz OpenAI zapisany w .env"
  fi
}

# --- Etap 6: start ------------------------------------------------------------------------------------------
porty() {
  local zajete=0 p
  for p in $PORTY; do
    if { lsof -nP -iTCP:"$p" -sTCP:LISTEN >/dev/null 2>&1 || nc -z 127.0.0.1 "$p" >/dev/null 2>&1; } && ! docker ps --format '{{.Names}} {{.Ports}}' 2>/dev/null | grep -q "firmowe-ai.*:$p->"; then
      echo "  ${R}✗${X} Port $p jest zajęty przez inny program ($(lsof -nP -iTCP:"$p" -sTCP:LISTEN 2>/dev/null | awk 'NR==2 {print $1}')). Zamknij ten program (więcej w docs/problemy.md)."
      zajete=1
    fi
  done
  return $zajete
}

etap6() {
  ETAP=6; etap 6 "uruchomienie zestawu"
  docker_dziala || blad "Docker nie działa (etap 2)."
  porty || blad "Zwolnij porty i uruchom ten etap jeszcze raz."
  docker image inspect firmowe-ai/presidio:1 >/dev/null 2>&1 \
    || info "pierwsze uruchomienie pobiera i buduje obrazy (ok. 6,5 GB, kilka minut)"
  for OBRAZ in $(docker compose --profile narzedzia config --images 2>/dev/null | grep -v '^firmowe-ai/'); do
    docker image inspect "$OBRAZ" >/dev/null 2>&1 || slad_dodaj obraz "$OBRAZ"   # zapamiętaj tylko obrazy, których nie było
  done
  docker compose build -q 2>&1 | grep -iv "^ *image .* \(built\|building\)" || true
  docker compose up -d --quiet-pull 2>&1 | grep -v "Container\|Network\|Volume\|level=warning" || true
  docker compose ps --services --status running | grep -q litellm || blad "Zestaw się nie uruchomił. Szczegóły: docker compose up -d"
  stare_dane
  czekaj "czekam na bramę i ochronę danych (do 5 min)" 300 sh -c 'docker compose ps --format "{{.Service}}={{.Health}}" | grep -q "litellm=healthy"' \
    || blad "Brama się nie uruchomiła. Szczegóły: docker compose logs litellm"
  docker compose --progress quiet run --rm -T narzedzia klucze </dev/null >/dev/null 2>&1 && ok "klucze zespołów założone" || blad "Nie udało się założyć kluczy: docker compose run --rm narzedzia klucze"
  czekaj "czekam na Presidio (wczytuje modele językowe)" 180 docker compose exec -T presidio python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5002/health', timeout=3)"
  docker compose --progress quiet run --rm -T narzedzia sprawdz </dev/null || blad "Kontrola zestawu wykazała problemy (lista wyżej)."
  echo; docker compose --progress quiet run --rm -T narzedzia pokaz przyklady </dev/null \
    || uwaga "Nie udało się dodać przykładowych zapytań. Dodasz je później: w menu opcja „d”."
}

baza_przyjmuje_haslo() {  # hasło z .env pasuje do bazy? (połączenie przez sieć kontenera, bo lokalne nie pyta o hasło)
  docker compose exec -T postgres sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" psql -h "$(hostname -i)" -U litellm -d litellm -tAc "select 1"' 2>&1
}
stare_dane() {  # dane z poprzedniej instalacji mają hasła ze starego .env: z nowym .env brama się nie połączy
  local wynik
  czekaj "czekam na bazę" 60 sh -c 'docker compose ps --format "{{.Service}}={{.Health}}" | grep -q "postgres=healthy"' || return 0
  wynik=$(baza_przyjmuje_haslo)
  case "$wynik" in *"password authentication failed"*) ;; *) return 0 ;; esac
  echo "  W Dockerze zostały dane z poprzedniej instalacji zestawu. Mają inne hasła niż obecny plik .env"
  echo "  (np. po usunięciu .env albo pobraniu repozytorium do nowego folderu), więc brama nie połączy się z bazą."
  echo "  To dane pokazowe: klucze zespołów, koszty i przebieg zapytań. Skrypt założy je od nowa."
  pytaj "Usunąć stare dane zestawu i zacząć od czystej bazy?" \
    || blad "Bez tego brama się nie uruchomi. Możesz też przywrócić stary plik .env, jeśli go masz."
  docker compose --profile narzedzia down --volumes >/dev/null 2>&1
  # wolumeny bez etykiet Compose (np. po przywróceniu stanu Dockera) „down” pomija: usuń je po nazwie
  docker volume ls -q | grep '^firmowe-ai_' | while read -r W; do docker volume rm "$W" >/dev/null 2>&1; done
  docker volume ls -q | grep -q '^firmowe-ai_' \
    && blad "Nie udało się usunąć starych danych. Usuń je ręcznie: docker volume ls (nazwy zaczynają się od firmowe-ai_), potem docker volume rm NAZWA."
  docker compose up -d --quiet-pull 2>&1 | grep -v "Container\|Network\|Volume" || true
  czekaj "czekam na bazę" 60 sh -c 'docker compose ps --format "{{.Service}}={{.Health}}" | grep -q "postgres=healthy"'
  case "$(baza_przyjmuje_haslo)" in *"password authentication failed"*) blad "Baza nadal odrzuca hasło z .env. Szczegóły: docker compose logs postgres" ;; esac
  ok "stare dane usunięte, zestaw uruchomiony od nowa"
}

# --- Etap 7: menu ---------------------------------------------------------------------------------------------
opencode_bin() {
  command -v opencode 2>/dev/null || { for c in "$HOME/.opencode/bin/opencode" "$HOME/.local/bin/opencode"; do [ -x "$c" ] && { echo "$c"; return; }; done; }
}

instaluj_opencode() {
  [ -n "$(opencode_bin)" ] && return 0
  pytaj "Asystent działa w opencode (MIT). Pobrać opencode $OPENCODE_WERSJA z GitHuba do ~/.local/bin?" || return 1
  local tmp; tmp=$(mktemp -d)
  curl -fL --progress-bar -o "$tmp/oc.zip" "$OPENCODE_URL" || { rm -rf "$tmp"; uwaga "Nie udało się pobrać opencode."; return 1; }
  if [ "$(shasum -a 256 "$tmp/oc.zip" | cut -d' ' -f1)" != "$OPENCODE_SHA256" ]; then
    rm -rf "$tmp"; uwaga "Plik opencode ma inną sumę kontrolną niż sprawdzona wersja $OPENCODE_WERSJA. Nie instaluję."; return 1
  fi
  unzip -oq "$tmp/oc.zip" -d "$tmp" \
    && mkdir -p "$HOME/.local/bin" && mv "$tmp/opencode" "$HOME/.local/bin/opencode" && chmod +x "$HOME/.local/bin/opencode"
  rm -rf "$tmp"
  [ -n "$(opencode_bin)" ] && { slad opencode zainstalowany; ok "opencode zainstalowany: ~/.local/bin/opencode"; }
}

panele() {  # adresy i dane logowania na widoku: to zestaw do nauki, panele słuchają tylko na tym komputerze
  echo "  ${B}Panele w przeglądarce${X} (zostaw je otwarte obok Terminala i odświeżaj po każdym pokazie):"
  echo "   Panel bramy (LiteLLM)  http://localhost:4000/ui   login: $(env_get UI_USERNAME)   hasło: $(env_get UI_PASSWORD)"
  echo "     po zalogowaniu:      http://localhost:4000/ui/logs/   (lista zapytań: kto, jaki model, wynik, koszt)"
  echo "   Phoenix (przebieg)     http://localhost:6006      bez logowania, projekt: firmowe-ai"
}
zestaw_dziala() { docker compose ps --services --status running 2>/dev/null | grep -q litellm; }
uruchom_gdy_stoi() {  # kontenery nie startują same (restart: "no"), więc menu proponuje ich uruchomienie
  docker_dziala || { uwaga "Docker nie działa. Otwórz Docker Desktop i uruchom ./instaluj.sh --menu jeszcze raz."; return; }
  zestaw_dziala && return
  pytaj "Zestaw jest zatrzymany. Uruchomić kontenery?" || return
  docker compose up -d 2>&1 | grep -v "Container\|Network\|Volume\|level=warning" || true
  czekaj "czekam na bramę (do 5 min)" 300 sh -c 'docker compose ps --format "{{.Service}}={{.Health}}" | grep -q "litellm=healthy"' \
    || uwaga "Brama jeszcze nie odpowiada. Szczegóły: docker compose logs litellm"
}
koniec_menu() {  # co zostaje włączone po wyjściu z menu
  echo
  if docker_dziala && zestaw_dziala; then
    echo "  ${B}Kontenery zestawu nadal działają${X} (zajmują ok. 2 GB pamięci)."
    if pytaj "Zatrzymać je teraz? Dane zostaną, a wrócisz poleceniem ./instaluj.sh --menu."; then ./stop.sh; fi
  fi
  echo "  Jak to wyłączyć i włączyć:"
  echo "   zatrzymanie kontenerów:  ./stop.sh               (dane zostają)"
  echo "   powrót do pokazów:       ./instaluj.sh --menu    (zaproponuje uruchomienie kontenerów)"
  echo "   model:                   ikona oMLX na pasku menu → Quit oMLX (zwalnia pamięć zajętą przez model)"
  echo "  Kontenery nie uruchamiają się same: po restarcie Maca albo Dockera zestaw stoi, dopóki go nie włączysz."
  echo "  Brama, panele i model są dostępne tylko z tego Maca (adres 127.0.0.1), nie z sieci."
  echo "  Usunięcie wszystkiego krok po kroku: ./odinstaluj.sh"
}
narzedzia() { docker compose --progress quiet run --rm narzedzia "$@" </dev/null; }   # bez wejścia: pokaz nie zjada odpowiedzi wpisanych do menu
menu() {
  ETAP=7
  uruchom_gdy_stoi
  while :; do
    echo; echo "${B}== Etap 7: co chcesz zobaczyć?${X}"
    panele
    echo "  ${B}Pokazy${X} (po każdym skrypt podpowie, co obejrzeć w panelach):"
    echo "   1) modele     to samo pytanie: model lokalny i chmura"
    echo "   2) dane       co dostaje dostawca chmurowy, a co wraca do pracownika"
    echo "   3) kadry      ten sam tekst z działu kadr: brama go zatrzymuje"
    echo "   4) dostep     zespół bez dostępu do chmury"
    echo "   5) jailbreak  próba obejścia zasad"
    echo "   6) budzet     klucz z małym budżetem"
    echo "   7) koszty     wydatki zespołów"
    echo "   a) asystent ofert w opencode (zespół sprzedaży)     k) kroki ostatniej rozmowy z asystentem"
    echo "   p) otwórz panel bramy (hasło trafi też do schowka)   f) otwórz Phoenix"
    echo "   d) dodaj przykładowe zapytania (żeby w panelach było co oglądać)"
    echo "   s) sprawdź zestaw   t) testy   z) zatrzymaj kontenery i wyjdź   q) wyjdź"
    read -r -p "  Wybór: " w || { echo; koniec_menu; return; }   # koniec wejścia (Ctrl+D, potok)
    case "$w" in
      1) narzedzia pokaz modele ;;
      2) narzedzia pokaz dane ;;
      3) narzedzia pokaz kadry ;;
      4) narzedzia pokaz dostep ;;
      5) narzedzia pokaz jailbreak ;;
      6) narzedzia pokaz budzet ;;
      7) narzedzia pokaz koszty ;;
      a) if instaluj_opencode; then
           ./asystent/start.sh sprzedaz || true
           echo; narzedzia pokaz asystent   # po wyjściu z opencode: co asystent zrobił, krok po kroku
         fi ;;
      k) narzedzia pokaz asystent ;;
      d) narzedzia pokaz przyklady ;;
      p) env_get UI_PASSWORD | tr -d '\n' | pbcopy
         echo "  Otwieram http://localhost:4000/ui   login: $(env_get UI_USERNAME)   hasło: $(env_get UI_PASSWORD)   (hasło jest też w schowku: Cmd+V)"
         echo "  Po zalogowaniu otworzy się lista zapytań (Logs): każde zapytanie to jeden wiersz."
         open http://localhost:4000/ui/logs/ ;;
      f) echo "  Otwieram http://localhost:6006 (bez logowania). Kliknij projekt „firmowe-ai”: każde zapytanie to jeden wiersz."
         open http://localhost:6006 ;;
      s) narzedzia sprawdz ;;
      t) narzedzia test ;;
      z) ./stop.sh; koniec_menu; return ;;
      q) koniec_menu; return ;;
    esac
  done
}

# --- główna część ---------------------------------------------------------------------------------------------
case "${1:-}" in
  --etap)
    case "${2:-}" in
      1) etap1 ;; 2) etap2 ;; 3) etap3 ;; 4) etap4 ;; 5) etap1 >/dev/null; etap5 ;; 6) etap6 ;; 7) menu ;;
      *) echo "Użycie: $0 --etap 1..7"; exit 2 ;;
    esac ;;
  --porty) porty ;;
  --menu) menu ;;
  "")
    echo "${B}Firmowe AI na Macu${X}: brama AI z ochroną danych i model lokalny, wszystko na tym komputerze."
    echo "Docker Desktop i oMLX instalujesz sam ze stron producentów, a skrypt Cię przez to prowadzi. Przed każdym pobraniem"
    echo "(model, obrazy kontenerów) skrypt pyta o zgodę: odpowiedz „t”. Przerwiesz go w każdej chwili skrótem Ctrl+C."
    echo
    echo "${B}Zanim zaczniesz${X} (pełna treść: ZASTRZEZENIA.md):"
    echo "  • To demonstracja (proof of concept) do nauki. Nie jest to środowisko produkcyjne ani porada."
    echo "  • Instalujesz i używasz jej na własną odpowiedzialność, bez gwarancji i bez wsparcia. Autor i organizatorzy"
    echo "    nie odpowiadają za przebieg instalacji ani jej skutki (dane, ustawienia, koszty, programy innych firm)."
    echo "  • Skrypt pobierze ok. 10 GB i za Twoją zgodą zmieni ustawienia pamięci Docker Desktop i oMLX."
    echo "  • Nie wprowadzaj do zestawu prawdziwych danych osobowych ani danych firmy."
    pytaj "Rozumiem i chcę kontynuować?" || { echo "  Nic nie zostało zmienione."; exit 1; }
    etap1; etap2; etap3; etap4; etap5; etap6; menu ;;
  *) sed -n '2,10p' "$0"; exit 2 ;;
esac
