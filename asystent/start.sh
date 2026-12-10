#!/bin/bash
# Asystent pracownika w opencode. Każde zapytanie idzie przez bramę firmową (http://127.0.0.1:4000) z kluczem zespołu,
# więc to brama decyduje, do którego modelu wolno wysłać dane.
#   ./asystent/start.sh zarzad|sprzedaz|obsluga|kadry
# W opencode: Shift+Tab zmienia agenta (pracownik: czat bez narzędzi; oferta: asystent sprzedaży), /models zmienia model.
# Klucze demonstracyjne zespołów (te same co w pokazach); w firmie każdy pracownik dostaje własny klucz.
case "${1:-}" in
  sprzedaz) KLUCZ=sk-demo-sprzedaz-0001 ;;
  obsluga)  KLUCZ=sk-demo-obsluga-0002 ;;
  zarzad)   KLUCZ=sk-demo-zarzad-0003 ;;
  kadry)    KLUCZ=sk-demo-kadry-0004 ;;
  *) echo "Użycie: $0 zarzad|sprzedaz|obsluga|kadry"; exit 1 ;;
esac
cd "$(dirname "$0")" || exit 1
OPENCODE=$(command -v opencode || true)
for c in "$HOME/.opencode/bin/opencode" "$HOME/.local/bin/opencode"; do
  [ -z "$OPENCODE" ] && [ -x "$c" ] && OPENCODE=$c
done
if [ -z "$OPENCODE" ]; then
  echo "Nie ma opencode. Zainstaluj go: ./instaluj.sh (etap 7) albo docs/instalacja-reczna.md, etap 7."
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1 || ! python3 -c "" >/dev/null 2>&1; then
  echo "Asystent ofert liczy kwoty narzędziem w Pythonie, a na tym Macu nie ma python3."
  echo "Zainstaluj narzędzia wiersza poleceń Apple: xcode-select --install, potem uruchom ten skrypt jeszcze raz."
  exit 1
fi
if ! curl -s -m 3 -o /dev/null http://127.0.0.1:4000/health/liveliness; then
  echo "Brama nie odpowiada na http://127.0.0.1:4000. Uruchom zestaw: docker compose up -d"
  exit 1
fi
echo "Pracownik zespołu: $1  (klucz ${KLUCZ:0:16}…, brama http://127.0.0.1:4000)"
# --standalone: osobny serwer na okno, więc dwóch pracowników w dwóch oknach ma własne klucze.
OPENCODE_DISABLE_AUTOUPDATE=1 BRAMA_KLUCZ="$KLUCZ" exec "$OPENCODE" --standalone .
