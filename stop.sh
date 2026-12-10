#!/bin/bash
# Zatrzymuje zestaw (dane zostają: klucze, koszty, przebieg zapytań). Ponowny start: ./instaluj.sh --menu albo docker compose up -d
cd "$(dirname "$0")" || exit 1
docker compose --profile narzedzia stop 2>&1 | grep -v "Container" || true
if docker compose ps --services --status running 2>/dev/null | grep -q .; then
  echo "Nie wszystkie kontenery się zatrzymały. Sprawdź: docker compose ps"; exit 1
fi
echo "Kontenery zestawu zatrzymane. Nie uruchomią się same, też po restarcie Maca. Powrót: ./instaluj.sh --menu"
echo "Model w oMLX działa dalej i zajmuje pamięć: wyłączysz go ikoną oMLX na pasku menu → Quit oMLX."
