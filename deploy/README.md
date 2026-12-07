# Despliegue en la red de la universidad

Destino: `https://cia.indoamerica.edu.ec/aulasvirtuales/`. Solo se abre desde la red interna (o su VPN).

## Qué pedir a la UTI

| Necesidad | Detalle |
|---|---|
| Servidor Linux con Docker y Docker Compose | Recomendado: 2 núcleos, 4 GB de memoria y 15 GB de disco. El sistema usa cerca de 1,1 GB de memoria en reposo. |
| Nombre y certificado | DNS interno de `cia.indoamerica.edu.ec` hacia la IP interna del servidor, con HTTPS en nginx. El token de Canvas viaja en el formulario: **nunca** publicarlo por HTTP. |
| Salida a la IA | Al servidor de `QWEN_URL` (dirección y puerto en `.env`). Sin esto funciona, pero solo con la lectura por reglas. |
| Salida a Canvas | HTTPS a `*.instructure.com`, sin inspección SSL. |
| Salida para instalar | HTTPS a Docker Hub, `pypi.org`, `files.pythonhosted.org` y `github.com`. Solo al instalar o actualizar. |

No hace falta publicar el servidor en internet ni abrir otro puerto que el 443.

## Instalar

```bash
sudo git clone https://github.com/CZurita14/AulasVirtuales.git /home/uti/aulasvirtuales
cd /home/uti/aulasvirtuales
# copiar aquí el modelo:  sistema/paquete/modelos.tar  (ver abajo)
sudo bash deploy/instalar.sh      # la primera vez crea .env y se detiene
sudo nano .env                    # escribir HISTORIAL_CLAVE (12 caracteres o más) y revisar QWEN_URL
sudo bash deploy/instalar.sh      # construye, levanta y comprueba App, Qdrant, IA y Canvas
```

**El modelo (`modelos.tar`, 241 MB).** En la red de la universidad su descarga desde Hugging Face falla a veces. Para no depender de
ella, se genera una sola vez en un equipo donde el sistema ya funcione (Git Bash) y se copia a `sistema/paquete/` del servidor:

```bash
docker run --rm aulasvirtuales-silabos-app sh -c "cd / && tar cf - modelos" > sistema/paquete/modelos.tar
```

Sin el archivo, la instalación intenta descargarlo de `huggingface.co`; si falla, basta con repetirla.

Luego nginx:

```bash
sudo cp deploy/nginx-aulasvirtuales.conf /etc/nginx/snippets/aulasvirtuales.conf
# dentro del bloque "server" HTTPS del dominio:   include snippets/aulasvirtuales.conf;
sudo nginx -t && sudo systemctl reload nginx
curl --resolve cia.indoamerica.edu.ec:443:127.0.0.1 https://cia.indoamerica.edu.ec/aulasvirtuales/api/salud
```

La app queda en `127.0.0.1:8770` y Qdrant no publica puertos: la única entrada es nginx. Docker los vuelve a levantar al
reiniciar el servidor. Si nginx corre en **otro** equipo, este montaje no sirve tal cual: consultar antes de abrir el puerto.

## Llevar el historial actual

En el equipo de origen (Git Bash, en la carpeta del proyecto): `bash deploy/respaldo.sh`. Copiar el archivo de `respaldos/`
al servidor por un medio privado (nunca al repositorio, que es público) y allí:

```bash
sudo bash deploy/restaurar.sh /ruta/historial-AAAAMMDD-HHMMSS.sqlite
```

Reemplaza todo el historial del servidor, así que se hace al inicio, antes de usarlo. Desde ese momento trabajar solo en el
servidor: lo que se cargue en el equipo anterior no se suma. La base de Qdrant no se lleva; se llena sola.

## Mantener

- **Actualizar:** `sudo git pull && sudo bash deploy/instalar.sh`. Guarda antes una copia del historial. La app se corta unos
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
