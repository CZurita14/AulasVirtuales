#!/usr/bin/env bash
# Arma un paquete con TODAS las imágenes (app, Qdrant y HTTPS) para instalar en un servidor sin construir ni descargar.
# Se ejecuta en un equipo donde el sistema funcione:
#   bash deploy/empaquetar.sh      → deploy/paquete/aulasvirtuales-imagenes.tar.gz (+ .sha256)
set -euo pipefail
cd "$(dirname "$0")/.."
export COMPOSE_PROFILES=https
echo "1/3 Construir la imagen de la app"
docker compose build app
imagenes="$(docker compose config --images | sort -u)"
echo "2/3 Imágenes:"; echo "$imagenes" | sed 's/^/  /'
for i in $imagenes; do docker image inspect "$i" >/dev/null 2>&1 || docker pull "$i"; done
echo "3/3 Guardar (unos minutos)"
mkdir -p deploy/paquete
destino=deploy/paquete/aulasvirtuales-imagenes.tar.gz
trap 'rm -f "$destino.parcial"' EXIT
# shellcheck disable=SC2086
docker save $imagenes | gzip -1 > "$destino.parcial"
mv "$destino.parcial" "$destino"
(cd deploy/paquete && sha256sum aulasvirtuales-imagenes.tar.gz > aulasvirtuales-imagenes.tar.gz.sha256)
echo "Listo: $destino ($(du -h "$destino" | cut -f1)). Copiarlo junto con el .sha256 a deploy/paquete/ del servidor."
