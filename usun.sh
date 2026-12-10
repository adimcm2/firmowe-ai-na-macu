#!/bin/bash
# Usuwa kontenery, dane zestawu (klucze, koszty, przebieg zapytań) i obrazy tego zestawu. Pliki repozytorium i .env zostają.
# Aplikacji oMLX, modeli ani Docker Desktop nie usuwa (zrobisz to ręcznie, opis w README).
cd "$(dirname "$0")" || exit 1
read -r -p "Usunąć kontenery, dane i obrazy zestawu? Tego nie da się cofnąć. [t/N] " o
case "$o" in t|T|tak) ;; *) echo "Nic nie usunięto."; exit 0 ;; esac
docker compose --profile narzedzia down --volumes --rmi local \
  && docker image rm firmowe-ai/presidio:1 firmowe-ai/podglad:1 firmowe-ai/narzedzia:1 >/dev/null 2>&1; echo "Usunięte. Obrazy pobrane z sieci (LiteLLM, Postgres, Phoenix) usuniesz: docker compose down --rmi all"
