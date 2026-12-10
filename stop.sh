#!/bin/bash
# Zatrzymuje zestaw (dane zostają: klucze, koszty, przebieg zapytań). Ponowny start: docker compose up -d
cd "$(dirname "$0")" || exit 1
docker compose --profile narzedzia stop && echo "Zestaw zatrzymany. Model w oMLX działa dalej: zatrzymasz go w oknie oMLX."
