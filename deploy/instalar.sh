#!/usr/bin/env bash
# Instala o actualiza el sistema en el servidor. Se puede repetir: no borra datos.
#   sudo bash deploy/instalar.sh
# Con deploy/paquete/aulasvirtuales-imagenes.tar.gz (de deploy/empaquetar.sh) no construye ni descarga nada.
set -euo pipefail
cd "$(dirname "$0")/.."
fallo() { echo "ERROR: $*" >&2; exit 1; }
valor() { sed -n "s/^$1=//p" .env | tail -1 | tr -d '\r"' | tr -d "'"; }
paquete=deploy/paquete/aulasvirtuales-imagenes.tar.gz

echo "1/5 Docker"
docker info >/dev/null 2>&1 || fallo "Docker no responde (¿falta instalarlo o usar sudo?)"
docker compose version >/dev/null 2>&1 || fallo "falta el complemento Docker Compose"

echo "2/5 Configuración (.env)"
if [ ! -f .env ]; then
  (umask 077; sed 's/^PROXY_LOCAL=.*/PROXY_LOCAL=1/' .env.example > .env)
  fallo "se creó .env. Escribe en él HISTORIAL_CLAVE (12 caracteres o más) y vuelve a ejecutar este script"
fi
chmod 600 .env
[ "$(valor HISTORIAL_LOCAL)" != 1 ] || fallo "en el servidor HISTORIAL_LOCAL debe ser 0"
[ "$(valor PROXY_LOCAL)" = 1 ] || fallo "en el servidor PROXY_LOCAL debe ser 1"
if [ "$(valor HISTORIAL)" != 0 ]; then
  clave="$(valor HISTORIAL_CLAVE)"
  [ "${#clave}" -ge 12 ] || fallo "HISTORIAL_CLAVE debe tener 12 caracteres o más"
fi
https=no
case ",${COMPOSE_PROFILES:-$(valor COMPOSE_PROFILES)}," in *,https,*) https=si ;; esac
if [ "$https" = si ] && { [ ! -s deploy/certs/servidor.crt ] || [ ! -s deploy/certs/servidor.key ]; }; then
  [ -f "$paquete" ] && docker load -i "$paquete" >/dev/null
  fallo "falta el certificado HTTPS. Copia el de la UTI como deploy/certs/servidor.crt y servidor.key, o crea uno propio con: bash deploy/certificado.sh"
fi
# La subred del compose no debe existir ya en el servidor (salvo que sea la de este mismo sistema)
if command -v ip >/dev/null && [ -z "$(docker compose ps -q 2>/dev/null)" ] \
   && ip route | grep -q '192\.168\.240\.'; then
  fallo "la red 192.168.240.0/24 ya se usa en este servidor: cambia 'subnet' en docker-compose.yml"
fi

echo "3/5 Imágenes"
if [ -f "$paquete" ]; then
  if [ -f "$paquete.sha256" ]; then
    (cd deploy/paquete && sha256sum -c --quiet aulasvirtuales-imagenes.tar.gz.sha256) || fallo "el paquete de imágenes está dañado: vuelve a copiarlo"
  fi
  echo "  cargando el paquete (sin internet)…"
  docker load -i "$paquete" | sed 's/^/  /'
  armar=(--no-build --pull never)
else
  echo "  sin paquete: se construye aquí (necesita internet; la primera vez tarda varios minutos)"
  armar=(--build)
fi

echo "4/5 Levantar"
if [ -n "$(docker compose ps -q --status running app 2>/dev/null)" ]; then
  bash deploy/respaldo.sh
fi
docker compose up -d "${armar[@]}" --wait --wait-timeout 240

# Primera instalación desde la entrega: se trae el historial del equipo de origen, solo si aquí aún no hay cargas
inicial=respaldos/historial-inicial.sqlite
if [ -f "$inicial" ] && [ ! -f "$inicial.restaurado" ]; then
  propias="$(docker compose exec -T app python -m core.respaldo propias | tr -d '\r')"
  if [ "$propias" = 0 ]; then
    n="$(docker compose exec -T app python -m core.respaldo restaurar < "$inicial" | tr -d '\r')"
    echo "  historial del equipo de origen restaurado: $n registros"
  else
    echo "  AVISO: este servidor ya tiene $propias cargas propias; no se tocó su historial (restaurar a mano: deploy/restaurar.sh)"
  fi
  date > "$inicial.restaurado"
fi

echo "5/5 Comprobar"
docker compose exec -T -e HTTPS_ACTIVO="$https" app python - <<'PY'
import os, ssl, urllib.error, urllib.request
from ia import salud

def abrir(url, contexto=None):
    try:
        urllib.request.urlopen(url, timeout=10, context=contexto)
        return 'ok'
    except urllib.error.HTTPError:
        return 'ok'
    except Exception as x:
        return f'SIN CONEXIÓN -> {getattr(x, "reason", x)}'

e = salud.estado()
print('  App      ok')
print('  Qdrant  ', e['qdrant'])
print('  IA      ', e['qwen'], '' if e['qwen'] == 'ok' else '-> el servidor no llega a QWEN_URL; se usará solo la lectura por reglas')
c = abrir('https://canvas.instructure.com/')
print('  Canvas  ', c, '' if c == 'ok' else '(pedir salida HTTPS a *.instructure.com)')
if os.environ.get('HTTPS_ACTIVO') == 'si':
    sin_verificar = ssl.create_default_context()
    sin_verificar.check_hostname, sin_verificar.verify_mode = False, ssl.CERT_NONE
    print('  HTTPS   ', abrir('https://https/aulasvirtuales/api/salud', sin_verificar))
PY
if [ "$https" = si ]; then
  echo "Listo: https://$(valor DOMINIO)/ (y /aulasvirtuales/). El DNS interno debe apuntar ese nombre a este servidor."
else
  echo "Listo: responde en http://127.0.0.1:8770 (solo dentro del servidor). Falta el nginx del servidor: ver deploy/README.md"
fi
