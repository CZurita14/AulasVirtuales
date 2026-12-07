# Despliegue en la red de la universidad

Destino: `https://cia.indoamerica.edu.ec/aulasvirtuales/`. Solo se abre desde la red interna (o su VPN).

## Qué pedir a la UTI

| Necesidad | Detalle |
|---|---|
| Servidor Linux con Docker y Docker Compose | Recomendado: 2 núcleos, 4 GB de memoria y 15 GB de disco. El sistema usa cerca de 1,1 GB de memoria en reposo. |
| Nombre y certificado | DNS interno de `cia.indoamerica.edu.ec` hacia la IP del servidor y, si lo hay, el certificado HTTPS de la universidad (`.crt` y `.key`). El token de Canvas viaja en el formulario: **nunca** servirlo por HTTP. |
| Puertos | 443 (y 80, que solo redirige a HTTPS) abiertos desde la red interna. Nada hacia internet. |
| Salida a la IA | Al servidor de `QWEN_URL`. Sin esto funciona, pero solo con la lectura por reglas. |
| Salida a Canvas | HTTPS a `*.instructure.com`, sin inspección SSL. |

Con la entrega el servidor **no necesita internet** para instalar: todas las imágenes de Docker van dentro.

## 1. Armar la entrega (en el equipo donde el sistema ya funciona)

```bash
bash deploy/armar_entrega.sh       # en Git Bash, desde la carpeta del proyecto
```

Deja `entrega/aulasvirtuales-servidor-AAAAMMDD.tar.gz` (unos 500 MB) y su `.sha256`, con:

- el sistema, en la versión del último commit (exige que no haya cambios sin commit);
- el **`.env` del servidor**: la misma clave del historial y la misma IA que este equipo, con `PROXY_LOCAL=1`,
  `HISTORIAL_LOCAL=0` y HTTPS en contenedor (`COMPOSE_PROFILES=https`);
- las imágenes de Docker (app, Qdrant y nginx), sin construir nada en el servidor;
- la copia del historial (`respaldos/historial-inicial.sqlite`) y, si existe, el certificado de `deploy/certs/`.

**Lleva la clave del historial:** copiarla solo por un medio privado (USB, carpeta compartida de la UTI), nunca al
repositorio ni por correo, y borrar la copia cuando ya esté instalada.

## 2. Instalar en el servidor

```bash
sha256sum -c aulasvirtuales-servidor-AAAAMMDD.tar.gz.sha256
sudo tar xzf aulasvirtuales-servidor-AAAAMMDD.tar.gz -C /home/uti      # crea /home/uti/aulasvirtuales
cd /home/uti/aulasvirtuales
# certificado: el de la UTI como deploy/certs/servidor.crt y servidor.key, o uno propio mientras tanto:
sudo bash deploy/certificado.sh
sudo bash deploy/instalar.sh
```

`instalar.sh` revisa el `.env`, carga las imágenes, levanta todo, **trae el historial de la entrega** (solo la primera
vez y solo si el servidor aún no tiene cargas propias) y comprueba App, Qdrant, IA, Canvas y HTTPS. Queda en
`https://cia.indoamerica.edu.ec/` y en `https://cia.indoamerica.edu.ec/aulasvirtuales/`.

- El certificado propio (`certificado.sh`) cifra igual, pero el navegador muestra un aviso hasta poner el de la UTI
  con los mismos nombres de archivo y repetir `sudo bash deploy/instalar.sh`.
- Desde ese momento trabajar solo en el servidor: lo que se cargue en el equipo anterior no se suma.
- Si **todas** las visitas reciben 403, Docker no está conservando la IP real de quien visita (pasa con Docker Desktop
  o con IPv6): el contenedor HTTPS las rechaza a propósito. En Linux con Docker Engine la IP se conserva; si no, publicar
  los puertos solo en la IP interna del servidor (`PUERTO_HTTPS=10.x.x.x:443` en `.env`) o usar el nginx del servidor.

### Si el servidor ya tiene nginx con el dominio

Borrar `COMPOSE_PROFILES=https` del `.env` (no se usa el contenedor HTTPS) y, tras `instalar.sh`:

```bash
sudo cp deploy/nginx-aulasvirtuales.conf /etc/nginx/snippets/aulasvirtuales.conf
# dentro del bloque "server" HTTPS del dominio:   include snippets/aulasvirtuales.conf;
sudo nginx -t && sudo systemctl reload nginx
```

### Sin entrega (con internet en el servidor)

Clonar `https://github.com/CZurita14/AulasVirtuales.git` y ejecutar `sudo bash deploy/instalar.sh`: crea un `.env` de
ejemplo y se detiene para que se complete. Construye las imágenes allí; la descarga del modelo desde Hugging Face falla a
veces en la red de la universidad (repetir, o copiar `sistema/paquete/modelos.tar`, ver `sistema/paquete/LEEME.md`).

## Mantener

- **Actualizar:** armar una entrega nueva, descomprimirla igual (encima de `/home/uti/aulasvirtuales`) y
  `sudo bash deploy/instalar.sh`. El historial del servidor no se toca: la copia de la entrega solo se usa la primera vez.
  Reemplaza el `.env`: si se cambió a mano en el servidor (p. ej. sin `COMPOSE_PROFILES`), guardarlo antes y volver a ponerlo.
  Con instalación desde GitHub: `sudo git pull && sudo bash deploy/instalar.sh`. Guarda antes una copia del historial. La app se corta unos
  segundos y quien esté cargando un sílabo debe empezar de nuevo: hacerlo fuera de hora.
- **Copia diaria** (`sudo crontab -e`): `0 20 * * * cd /home/uti/aulasvirtuales && bash deploy/respaldo.sh >> respaldos/respaldo.log 2>&1`.
  Quedan en el mismo servidor: incluir `respaldos/` en las copias que ya haga la UTI.
- **Ver qué pasa:** `sudo docker compose ps` y `sudo docker compose logs --tail 100 app`.
- **Nunca** usar `docker compose down -v`: borra el historial.

La red de Compose usa `192.168.240.0/24` para evitar el rango universitario `172.18.0.0/16`; `instalar.sh` avisa si ya está
ocupada. La aplicación funciona también en `/` para el acceso local. La prueba `sistema/tests/test_ruta_publica.py` verifica
las operaciones de JavaScript en ambas rutas; requiere Node.js solo para ejecutar esa prueba.

## Dirección fija desde este equipo (Tailscale Funnel)

Mientras la UTI no lo instale en su servidor, el sistema puede publicarse desde este equipo con una dirección HTTPS
**fija** (`https://aulasvirtuales.<tu-tailnet>.ts.net`), que no cambia al reiniciar.

```bash
docker compose --profile publico up -d
```

- La primera vez, `docker logs aulasvirtuales-silabos-funnel-1` muestra el enlace para iniciar sesión en Tailscale, y
  hay que activar **HTTPS y Funnel** en la red de Tailscale (el propio comando `tailscale funnel` da el enlace).
- La identidad se guarda en el volumen `tailscale_estado`: **no** borrarlo o la dirección cambia.
- `deploy/tailscale/funnel.json` envía todo a `http://app:8770`. El Historial sigue cerrado desde fuera (pasa por proxy).
- Vigilante: `deploy/vigilar_tunel.ps1` (tarea programada cada 5 min) levanta la app o el puente si dejan de responder y
  anota en `datos/vigilancia.log`.
- Para cerrarlo: `docker compose stop funnel`.
- No escribir la dirección pública en archivos del repo (es público): se comparte por chat.
