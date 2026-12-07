#!/usr/bin/env bash
# Crea un certificado propio (autofirmado) en deploy/certs/ para cuando la UTI aún no entrega el suyo.
# Los navegadores mostrarán un aviso hasta reemplazarlo por el de la universidad (mismos nombres de archivo).
#   bash deploy/certificado.sh [nombre]      (por defecto, DOMINIO del .env)
set -euo pipefail
cd "$(dirname "$0")/.."
nombre="${1:-$(sed -n 's/^DOMINIO=//p' .env 2>/dev/null | tail -1 | tr -d '\r"')}"
nombre="${nombre:-localhost}"
if [ -f deploy/certs/servidor.crt ]; then
  echo "Ya existe deploy/certs/servidor.crt: bórralo (y servidor.key) si quieres otro." >&2; exit 1
fi
carpeta="$(cd deploy/certs && (pwd -W 2>/dev/null || pwd))"
MSYS_NO_PATHCONV=1 docker compose run --rm --no-deps -T -v "$carpeta:/certs" app python - "$nombre" <<'PY'
import datetime, ipaddress, os, sys
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import NameOID
nombre = sys.argv[1]
try:
    alt = [x509.IPAddress(ipaddress.ip_address(nombre))]
except ValueError:
    alt = [x509.DNSName(nombre)]
alt.append(x509.DNSName('localhost'))
clave = ec.generate_private_key(ec.SECP256R1())
sujeto = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, nombre)])
ahora = datetime.datetime.now(datetime.timezone.utc)
cert = (x509.CertificateBuilder().subject_name(sujeto).issuer_name(sujeto).public_key(clave.public_key())
        .serial_number(x509.random_serial_number()).not_valid_before(ahora - datetime.timedelta(minutes=5))
        .not_valid_after(ahora + datetime.timedelta(days=825))
        .add_extension(x509.SubjectAlternativeName(alt), critical=False)
        .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
        .sign(clave, hashes.SHA256()))
os.umask(0o077)
with open('/certs/servidor.key', 'wb') as f:
    f.write(clave.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                serialization.NoEncryption()))
with open('/certs/servidor.crt', 'wb') as f:
    f.write(cert.public_bytes(serialization.Encoding.PEM))
print(f'Certificado propio para {nombre}, válido hasta {cert.not_valid_after_utc:%d/%m/%Y}.')
PY
