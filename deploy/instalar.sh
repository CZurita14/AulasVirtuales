#!/usr/bin/env bash
# Instala o actualiza el sistema en el servidor. Se puede repetir: no borra datos.
#   sudo bash deploy/instalar.sh
set -euo pipefail
cd "$(dirname "$0")/.."
fallo() { echo "ERROR: $*" >&2; exit 1; }
valor() { sed -n "s/^$1=//p" .env | tail -1 | tr -d '\r"' | tr -d "'"; }

echo "1/4 Docker"
docker info >/dev/null 2>&1 || fallo "Docker no responde (¿falta instalarlo o usar sudo?)"
docker compose version >/dev/null 2>&1 || fallo "falta el complemento Docker Compose"

echo "2/4 Configuración (.env)"
if [ ! -f .env ]; then
  (umask 077; sed 's/^PROXY_LOCAL=.*/PROXY_LOCAL=1/' .env.example > .env)
  fallo "se creó .env. Escribe en él HISTORIAL_CLAVE (12 caracteres o más) y vuelve a ejecutar este script"
fi
chmod 600 .env
[ "$(valor HISTORIAL_LOCAL)" != 1 ] || fallo "en el servidor HISTORIAL_LOCAL debe ser 0"
[ "$(valor PROXY_LOCAL)" = 1 ] || fallo "en el servidor PROXY_LOCAL debe ser 1 (nginx corre en el mismo equipo)"
if [ "$(valor HISTORIAL)" != 0 ]; then
  clave="$(valor HISTORIAL_CLAVE)"
  [ "${#clave}" -ge 12 ] || fallo "HISTORIAL_CLAVE debe tener 12 caracteres o más"
fi

# La subred del compose no debe existir ya en el servidor (salvo que sea la de este mismo sistema)
if command -v ip >/dev/null && [ -z "$(docker compose ps -q 2>/dev/null)" ] \
   && ip route | grep -q '192\.168\.240\.'; then
  fallo "la red 192.168.240.0/24 ya se usa en este servidor: cambia 'subnet' en docker-compose.yml"
fi

echo "3/4 Construir y levantar (la primera vez tarda varios minutos)"
if [ -n "$(docker compose ps -q --status running app 2>/dev/null)" ]; then
  bash deploy/respaldo.sh
fi
docker compose up -d --build --wait --wait-timeout 240

echo "4/4 Comprobar"
docker compose exec -T app python - <<'PY'
import os, urllib.error, urllib.request
from ia import salud
e = salud.estado()
print('  App      ok')
print('  Qdrant  ', e['qdrant'])
print('  IA      ', e['qwen'], '' if e['qwen'] == 'ok' else '-> el servidor no llega a QWEN_URL; se usará solo la lectura por reglas')
try:
    urllib.request.urlopen('https://canvas.instructure.com/', timeout=10)
    print('  Canvas   ok')
except urllib.error.HTTPError:
    print('  Canvas   ok')
except Exception as x:
    print('  Canvas   SIN CONEXIÓN ->', getattr(x, 'reason', x), '(pedir salida HTTPS a *.instructure.com)')
PY
echo "Listo: responde en http://127.0.0.1:8770 (solo dentro del servidor). Falta nginx: ver deploy/README.md"
