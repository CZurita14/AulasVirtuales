#!/usr/bin/env bash
# Arma TODO lo que se lleva al servidor en un solo archivo, desde este equipo (donde el sistema ya funciona):
#   sistema (versión del último commit), .env del servidor con las claves, imágenes de Docker y copia del historial.
#   bash deploy/armar_entrega.sh      → entrega/aulasvirtuales-servidor-AAAAMMDD.tar.gz
# CONTIENE LA CLAVE DEL HISTORIAL: copiarlo solo por un medio privado y borrarlo después. Nunca al repositorio.
set -euo pipefail
cd "$(dirname "$0")/.."
fallo() { echo "ERROR: $*" >&2; exit 1; }
valor() { sed -n "s/^$1=//p" .env | tail -1 | tr -d '\r'; }
[ -f .env ] || fallo "falta .env en este equipo"
[ -z "$(git status --porcelain -- sistema deploy docker-compose.yml .env.example)" ] \
  || fallo "hay cambios sin commit en el sistema: haz el commit antes (la entrega lleva la versión del último commit)"
clave="$(valor HISTORIAL_CLAVE)"
[ "${#clave}" -ge 12 ] || fallo "HISTORIAL_CLAVE de este equipo debe tener 12 caracteres o más"

nombre="aulasvirtuales-servidor-$(date +%Y%m%d)"
umask 077
rm -rf entrega/aulasvirtuales; mkdir -p entrega/aulasvirtuales
dest=entrega/aulasvirtuales      # siempre la misma carpeta en el servidor

echo "1/4 Sistema (commit $(git rev-parse --short HEAD), sin PDFs)"
git archive HEAD | tar xf - -C "$dest"
find "$dest" -iname '*.pdf' -delete; rm -rf "$dest/.claude"

echo "2/4 .env del servidor (mismas claves que este equipo)"
{
  echo "# .env del SERVIDOR, generado el $(date '+%d/%m/%Y %H:%M') desde el equipo de origen. Contiene la clave del historial."
  for v in QWEN_URL QWEN_MODEL QWEN_TIMEOUT IA_ACTIVA IA_PARALELO QWEN_MAX_SIMULTANEAS CANVAS_HOSTS; do
    x="$(valor $v)"; [ -z "$x" ] || echo "$v=$x"
  done
  echo "HISTORIAL=1"
  echo "HISTORIAL_CLAVE=$clave"
  echo "HISTORIAL_LOCAL=0"
  echo "PROXY_LOCAL=1"
  echo "# HTTPS en su propio contenedor (puertos 80 y 443). Si el servidor ya tiene nginx, borrar esta línea y usar"
  echo "# deploy/nginx-aulasvirtuales.conf (ver deploy/README.md)."
  echo "COMPOSE_PROFILES=https"
  echo "DOMINIO=$(valor DOMINIO | grep . || echo cia.indoamerica.edu.ec)"
} > "$dest/.env"

echo "3/4 Imágenes de Docker"
bash deploy/empaquetar.sh | tail -1
cp deploy/paquete/aulasvirtuales-imagenes.tar.gz deploy/paquete/aulasvirtuales-imagenes.tar.gz.sha256 "$dest/deploy/paquete/"

echo "4/4 Copia del historial"
mkdir -p "$dest/respaldos"
copia="$(bash deploy/respaldo.sh | tail -1)"
cp "${copia%% *}" "$dest/respaldos/historial-inicial.sqlite"
echo "  $copia"
if ls deploy/certs/servidor.crt deploy/certs/servidor.key >/dev/null 2>&1; then
  cp deploy/certs/servidor.crt deploy/certs/servidor.key "$dest/deploy/certs/"; echo "  certificado HTTPS incluido"
fi

tar czf "entrega/$nombre.tar.gz" -C entrega aulasvirtuales
rm -rf "$dest"
(cd entrega && sha256sum "$nombre.tar.gz" > "$nombre.tar.gz.sha256")
echo "Listo: entrega/$nombre.tar.gz ($(du -h "entrega/$nombre.tar.gz" | cut -f1)) y su .sha256"
echo "Lleva la clave del historial: copiar solo por un medio privado. En el servidor: ver INSTALAR en deploy/README.md"
