#!/bin/bash
# Odinstalowanie Firmowego AI na Macu, krok po kroku.
#
#   ./odinstaluj.sh
#
# Skrypt cofa tylko to, co zrobił ./instaluj.sh. Instalator zapisuje swoje zmiany w pliku .zainstalowane
# (np. „pobrałem model X”, „pamięć Dockera była Y”). Czego tam nie ma, tego skrypt nie rusza: jeśli Docker Desktop,
# oMLX albo opencode były na Macu wcześniej, zostają. Przed każdym krokiem skrypt mówi, co usunie, i czeka na „t”.
# Aplikacji (Docker Desktop, oMLX) nie usuwa sam: na końcu podaje, jak je usunąć ręcznie.
# bash 3.2 (wbudowany w macOS).

set -u
cd "$(dirname "$0")" || exit 1

SLAD=.zainstalowane
DOCKER_USTAWIENIA="$HOME/Library/Group Containers/group.com.docker/settings-store.json"
B=$'\033[1m'; G=$'\033[32m'; Y=$'\033[33m'; X=$'\033[0m'

krok()  { echo; echo "${B}== Krok $1: $2${X}"; }
ok()    { echo "  ${G}✓${X} $*"; }
info()  { echo "  · $*"; }
uwaga() { echo "  ${Y}!${X} $*"; }
udaj_brak() { case ",${FAM_UDAJ_BRAK:-}," in *",$1,"*) return 0 ;; esac; return 1; }   # tryb próby (testy)
pytaj() {  # pytaj "pytanie" → 0 gdy „t”
  local odp
  if [ -n "${FAM_ODPOWIEDZ:-}" ]; then odp=$FAM_ODPOWIEDZ; else read -r -p "  $1 [t/N] " odp || odp=n; fi
  case "$odp" in t|T|tak|y|Y) return 0 ;; esac
  return 1
}
slad_get()   { grep -E "^$1=" "$SLAD" 2>/dev/null | head -1 | cut -d= -f2-; }
slad_usun()  {  # slad_usun klucz [wartość]: skreśla wpis po cofnięciu zmiany (bez wartości: wszystkie wpisy klucza)
  [ -f "$SLAD" ] || return 0
  local tmp; tmp=$(mktemp)
  if [ $# -ge 2 ]; then grep -vxF "$1=$2" "$SLAD" > "$tmp"; else grep -v "^$1=" "$SLAD" > "$tmp"; fi
  cat "$tmp" > "$SLAD"; rm -f "$tmp"
}
slad_lista() { grep -E "^$1=" "$SLAD" 2>/dev/null | cut -d= -f2-; }
env_get()    { grep -E "^$1=" .env 2>/dev/null | tail -1 | cut -d= -f2-; }
docker_dziala() { ! udaj_brak docker && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; }
omlx_port()  { local p; p=$(env_get OMLX_PORT); echo "${p:-8000}"; }
omlx_dziala() { ! udaj_brak omlx && curl -s -m 3 -o /dev/null "http://127.0.0.1:$(omlx_port)/health"; }
omlx_api() {  # omlx_api METODA ścieżka [json]
  curl -s -m 30 -X "$1" "http://127.0.0.1:$(omlx_port)$2" -H "Authorization: Bearer $(env_get OMLX_API_KEY)" \
       -H 'Content-Type: application/json' ${3:+-d "$3"}
}

echo "${B}Odinstalowanie Firmowego AI na Macu${X}. Przed każdym krokiem skrypt pyta o zgodę (odpowiedz „t”)."
if [ -f "$SLAD" ]; then
  info "lista zmian instalatora: $SLAD"
else
  uwaga "Nie ma pliku $SLAD (instalacja starszą wersją skryptu albo ręczna). Usunę tylko kontenery, dane"
  uwaga "i obrazy zestawu oraz .env; resztę opiszę na końcu, żebyś sam zdecydował."
fi

zostalo_z_zestawu() {  # czy w Dockerze są jeszcze kontenery albo dane zestawu
  [ -n "$(docker ps -aq --filter label=com.docker.compose.project=firmowe-ai 2>/dev/null)" ] \
    || docker volume ls -q 2>/dev/null | grep -q '^firmowe-ai_'
}
usun_zestaw() {
  # wartości zastępcze: compose wymaga tych zmiennych także przy usuwaniu, a .env mogło już zniknąć
  LITELLM_MASTER_KEY=x LITELLM_SALT_KEY=x POSTGRES_PASSWORD=x UI_PASSWORD=x \
    docker compose --profile narzedzia down --volumes --rmi local --remove-orphans >/dev/null 2>&1
  docker image rm firmowe-ai/presidio:1 firmowe-ai/podglad:1 firmowe-ai/narzedzia:1 >/dev/null 2>&1
  # wolumeny bez etykiet Compose „down” pomija: usuń je po nazwie
  docker volume ls -q 2>/dev/null | grep '^firmowe-ai_' | while read -r W; do docker volume rm "$W" >/dev/null 2>&1; done
  ! zostalo_z_zestawu
}
USUNIETO_ZESTAW=

# --- Krok 1: kontenery, dane i obrazy zestawu -----------------------------------------------------------------
krok 1 "kontenery, dane i obrazy zestawu"
if ! udaj_brak docker && [ ! -d /Applications/Docker.app ]; then
  info "Docker Desktop nie jest zainstalowany, więc kontenery i obrazy zestawu zniknęły razem z nim."
elif ! docker_dziala; then
  info "Docker nie działa, więc pomijam ten krok. Uruchom Docker Desktop i ten skrypt jeszcze raz, jeśli chcesz je usunąć."
else
  echo "  Usunę kontenery zestawu (brama, Presidio, Phoenix, baza), ich dane (klucze zespołów, koszty, przebieg zapytań)"
  echo "  i obrazy zbudowane na tym Macu (firmowe-ai/…). Tego nie da się cofnąć."
  if pytaj "Usunąć kontenery, dane i zbudowane obrazy zestawu?"; then
    if usun_zestaw; then USUNIETO_ZESTAW=1; ok "kontenery, dane i zbudowane obrazy usunięte"
    else uwaga "Nie wszystko się usunęło. Sprawdź: docker ps -a i docker volume ls (nazwy zaczynają się od firmowe-ai)."; fi
  fi
  OBRAZY=$(slad_lista obraz)
  if [ -n "$OBRAZY" ]; then
    echo "  Instalator pobrał też te obrazy (wcześniej ich na Macu nie było):"
    for o in $OBRAZY; do echo "    $o"; done
    if pytaj "Usunąć je (ok. 3 GB)?"; then
      for o in $OBRAZY; do
        if docker image rm "$o" >/dev/null 2>&1; then slad_usun obraz "$o"; else uwaga "$o jest w użyciu przez inny kontener, zostaje."; fi
      done
      ok "pobrane obrazy usunięte"
    fi
  elif [ ! -f "$SLAD" ]; then
    info "Obrazy pobrane z sieci (LiteLLM, Postgres, Phoenix) zostają, bo nie wiem, czy były tu wcześniej."
    info "Gdy nie są Ci potrzebne: docker compose down --rmi all"
  fi
fi

# --- Krok 2: model lokalny w oMLX -----------------------------------------------------------------------------
krok 2 "model lokalny w oMLX"
MODELE=$(slad_lista model)
if [ -z "$MODELE" ]; then
  info "Instalator nie pobierał modelu (albo był już w oMLX), więc go nie usuwam."
elif ! omlx_dziala || [ -z "$(env_get OMLX_API_KEY)" ]; then
  info "oMLX nie działa albo brakuje klucza w .env. Model ($MODELE) usuniesz w panelu oMLX: Models → Manager."
else
  for m in $MODELE; do
    if pytaj "Usunąć model $m pobrany przez instalator (zwolni 3–7 GB)?"; then
      omlx_api DELETE "/admin/api/hf/models/$m" | grep -q '"success": *true' && { slad_usun model "$m"; ok "model $m usunięty"; } \
        || uwaga "Nie udało się. Usuń go w panelu oMLX (http://127.0.0.1:$(omlx_port)/admin): Models → Manager."
    fi
  done
fi

# --- Krok 3: poziom rezerwy pamięci w oMLX --------------------------------------------------------------------
krok 3 "oMLX: ustawienie pamięci i pamięć podręczna"
POZIOM=$(slad_get omlx_poziom_przed)
if [ -z "$POZIOM" ]; then
  info "Instalator nie zmieniał ustawień oMLX."
elif ! omlx_dziala || [ -z "$(env_get OMLX_API_KEY)" ]; then
  info "oMLX nie działa albo brakuje klucza w .env. Przywróć ręcznie: panel oMLX → Settings → Reserve level: $POZIOM."
elif pytaj "Przywrócić w oMLX poziom rezerwy pamięci sprzed instalacji („${POZIOM}”)?"; then
  omlx_api POST /admin/api/global-settings "{\"memory_guard_tier\":\"$POZIOM\"}" | grep -q '"success": *true' \
    && { slad_usun omlx_poziom_przed; ok "oMLX: poziom rezerwy „${POZIOM}”"; } || uwaga "Nie udało się. Ustaw ręcznie: panel oMLX → Settings → Reserve level: $POZIOM."
fi

# Pamięć podręczna oMLX: pliki tymczasowe, które przyspieszają kolejne odpowiedzi. Rosną z każdą rozmową
# (po jednym dniu pokazów to kilka GB) i oMLX odtwarza je sam, więc można je bezpiecznie usunąć.
PODRECZNA="$HOME/.omlx/cache"
if [ -d "$PODRECZNA" ] && [ -n "$(ls -A "$PODRECZNA" 2>/dev/null)" ]; then
  ROZMIAR=$(du -sh "$PODRECZNA" 2>/dev/null | cut -f1 | tr -d ' ')
  echo "  oMLX trzyma na dysku pamięć podręczną rozmów (${ROZMIAR}, folder ~/.omlx/cache). To pliki tymczasowe:"
  echo "  oMLX odtworzy je sam. Żeby je usunąć, trzeba najpierw zamknąć oMLX (model przestanie działać)."
  if pytaj "Zamknąć oMLX i usunąć jego pamięć podręczną (${ROZMIAR})?"; then
    if omlx_dziala; then
      osascript -e 'tell application id "app.omlx" to quit' >/dev/null 2>&1
      for _ in $(seq 1 10); do omlx_dziala || break; sleep 2; done
    fi
    if omlx_dziala; then
      uwaga "oMLX nadal działa. Zamknij go (ikona na pasku menu → Quit oMLX) i uruchom ten skrypt jeszcze raz."
    else
      rm -rf "$HOME/.omlx/cache" && ok "pamięć podręczna oMLX usunięta (${ROZMIAR})"
    fi
  fi
fi

# --- Krok 4: pamięć Dockera -----------------------------------------------------------------------------------
krok 4 "ustawienie pamięci w Docker Desktop"
PAMIEC=$(slad_get docker_pamiec_przed)
if [ -z "$PAMIEC" ]; then
  info "Instalator nie zmieniał ustawień Dockera."
elif udaj_brak docker || [ ! -f "$DOCKER_USTAWIENIA" ]; then
  info "Nie ma pliku ustawień Docker Desktop. Pamięć zmienisz w Docker Desktop → Settings → Resources → Memory."
else
  if [ "$PAMIEC" = domyslna ]; then OPIS="ustawienie domyślne (połowa pamięci Maca)"; else OPIS="$((PAMIEC / 1024)) GB"; fi
  if [ ! -d /Applications/Docker.app ]; then   # Dockera już nie ma: nie ma czego uruchamiać ani przywracać
    info "Docker Desktop nie jest zainstalowany, więc nie ma czego przywracać."
  elif pytaj "Przywrócić pamięć Dockera sprzed instalacji: $OPIS? Docker uruchomi się ponownie (ok. minuty)."; then
    sleep 10   # Docker zapisuje zmiany z kroku 1 na dysk z opóźnieniem; zamknięty za szybko przywróciłby usunięte dane
    osascript -e 'quit app "Docker"' >/dev/null 2>&1
    for _ in $(seq 1 30); do pgrep -xq com.docker.backend || break; sleep 3; done
    if [ "$PAMIEC" = domyslna ]; then plutil -remove MemoryMiB "$DOCKER_USTAWIENIA" >/dev/null 2>&1
    else plutil -replace MemoryMiB -integer "$PAMIEC" "$DOCKER_USTAWIENIA"; fi
    slad_usun docker_pamiec_przed
    open -a Docker
    printf "  … czekam na Dockera "
    for _ in $(seq 1 60); do docker info >/dev/null 2>&1 && break; printf "."; sleep 3; done; echo
    if docker info >/dev/null 2>&1; then
      ok "pamięć Dockera: $OPIS"
      # po restarcie sprawdź jeszcze raz: gdyby Docker przywrócił coś z kroku 1, usuń to ponownie
      if [ -n "$USUNIETO_ZESTAW" ] && zostalo_z_zestawu; then
        usun_zestaw && ok "kontenery i dane zestawu usunięte ponownie po restarcie Dockera" \
          || uwaga "Po restarcie Dockera zostały dane zestawu. Sprawdź: docker ps -a i docker volume ls."
      fi
    else
      uwaga "Docker jeszcze się nie uruchomił. Ustawienie pamięci jest zapisane; otwórz Docker Desktop ręcznie."
    fi
  fi
fi

# --- Krok 5: opencode -----------------------------------------------------------------------------------------
krok 5 "opencode (asystent)"
OPENCODE="$HOME/.local/bin/opencode"
if [ "$(slad_get opencode)" != zainstalowany ]; then
  info "Instalator nie instalował opencode, więc go nie usuwam."
elif [ ! -e "$OPENCODE" ]; then
  info "opencode już usunięty."
elif pytaj "Usunąć opencode zainstalowany przez instalator ($OPENCODE)?"; then
  rm -f "$OPENCODE" && { slad_usun opencode; ok "opencode usunięty"; }
  rmdir "$HOME/.local/bin" 2>/dev/null   # tylko gdy pusty
  if { [ -e "$HOME/.local/share/opencode" ] || [ -e "$HOME/.config/opencode" ] || [ -e "$HOME/.cache/opencode" ] || [ -e "$HOME/.local/state/opencode" ]; } \
     && pytaj "Usunąć też historię rozmów i ustawienia opencode (~/.local/share/opencode i podobne)?"; then
    rm -rf "$HOME/.local/share/opencode" "$HOME/.config/opencode" "$HOME/.cache/opencode" "$HOME/.local/state/opencode"
    ok "historia i ustawienia opencode usunięte"
  fi
fi

# --- Krok 6: plik .env ----------------------------------------------------------------------------------------
krok 6 "plik .env (hasła zestawu i klucz oMLX)"
if [ ! -f .env ]; then
  info "Nie ma pliku .env."
elif pytaj "Usunąć .env? Są w nim wygenerowane hasła zestawu, klucz oMLX i ewentualnie Twój klucz OpenAI."; then
  rm -f .env && ok ".env usunięty"
fi

# --- Krok 7: co usuniesz ręcznie ------------------------------------------------------------------------------
krok 7 "aplikacje: to usuwasz sam"
if ! udaj_brak docker && [ ! -d /Applications/Docker.app ]; then
  echo "  • Docker Desktop nie jest zainstalowany. Jego dane mogą jeszcze leżeć w ~/Library/Containers/com.docker.docker"
  echo "    (to obraz dysku Dockera, kilka GB): usuń ten folder, jeśli nie używasz Dockera."
else case "$(slad_get docker_app)" in
  brew)   echo "  • Docker Desktop zainstalował instalator (Homebrew). Usuniesz go poleceniem: brew uninstall --cask docker" ;;
  strona) echo "  • Docker Desktop zainstalowałeś dla tego zestawu. Usuniesz go tak: otwórz Docker Desktop → ikona błędu"
          echo "    (Troubleshoot) → „Uninstall”, potem przeciągnij Docker z Aplikacji do Kosza." ;;
  *)      echo "  • Docker Desktop był na tym Macu przed instalacją albo nie wiem, kto go zainstalował, więc zostaje."
          echo "    Jeśli jest Ci niepotrzebny: Docker Desktop → Troubleshoot → „Uninstall”, potem Docker z Aplikacji do Kosza." ;;
esac; fi
if ! udaj_brak omlx && [ ! -d /Applications/oMLX.app ]; then
  echo "  • oMLX nie jest zainstalowany. Jego ustawienia mogą jeszcze leżeć w folderze ~/.omlx."
elif [ "$(slad_get omlx_app)" = zainstalowany ]; then
  echo "  • oMLX zainstalował instalator. Usuniesz go tak: zamknij oMLX (ikona na pasku menu → Quit), przeciągnij oMLX"
  echo "    z Aplikacji do Kosza. Ustawienia i klucz API są w folderze ~/.omlx, modele w folderze wybranym w oknie powitalnym."
else
  echo "  • oMLX był na tym Macu przed instalacją albo nie wiem, kto go zainstalował, więc zostaje razem z jego modelami."
fi
PLIKI=$(ls "$HOME"/Downloads/Docker*.dmg "$HOME"/Downloads/oMLX-*.dmg 2>/dev/null)
if [ -n "$PLIKI" ]; then
  echo "  • W folderze Pobrane zostały pliki instalacyjne (ok. 1 GB). Możesz je przeciągnąć do Kosza:"
  echo "$PLIKI" | while read -r P; do echo "      $(basename "$P")"; done
fi
echo "  • Folder zestawu ($(pwd)) przeciągnij do Kosza, gdy nie będzie Ci już potrzebny."

# w śladzie zostają tylko wpisy o tym, czego ten skrypt nie cofnął (np. aplikacje usuwane ręcznie)
[ -f "$SLAD" ] && [ ! -s "$SLAD" ] && rm -f "$SLAD"
echo; ok "Gotowe."
