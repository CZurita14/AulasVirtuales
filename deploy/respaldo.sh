#!/usr/bin/env bash
# Copia del historial con el sistema en marcha, en respaldos/. Conserva las 60 más recientes.
#   bash deploy/respaldo.sh
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p respaldos
destino="respaldos/historial-$(date +%Y%m%d-%H%M%S).sqlite"
trap 'rm -f "$destino.parcial"' EXIT
docker compose exec -T app python -m core.respaldo crear > "$destino.parcial"
n="$(docker compose exec -T app python -m core.respaldo contar < "$destino.parcial" | tr -d '\r')"
mv "$destino.parcial" "$destino"
echo "$destino ($n registros)"
ls -1t respaldos/historial-*.sqlite | tail -n +61 | while read -r viejo; do rm -f -- "$viejo"; done
