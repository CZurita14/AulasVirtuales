#!/usr/bin/env bash
# Reemplaza el historial del servidor por una copia. Antes guarda una copia del actual.
#   bash deploy/restaurar.sh respaldos/historial-AAAAMMDD-HHMMSS.sqlite
set -euo pipefail
[ $# -ge 1 ] && [ -f "$1" ] || { echo "Uso: bash deploy/restaurar.sh <copia.sqlite>" >&2; exit 1; }
copia="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "$0")/.."
n="$(docker compose exec -T app python -m core.respaldo contar < "$copia" | tr -d '\r')"
echo "La copia trae $n registros y REEMPLAZARÁ todo el historial actual."
read -r -p "Escribe SI para continuar: " r
[ "$r" = SI ] || { echo "Cancelado: no se cambió nada."; exit 1; }
echo -n "Historial actual guardado en: "; bash deploy/respaldo.sh
docker compose exec -T app python -m core.respaldo restaurar < "$copia" >/dev/null
echo "Restaurado: $n registros."
