# Cloudflare Tunnel — Vitriol TCG

Acceso remoto a la app via `vitrioltcg.com` sin exponer puertos directamente.

## Estado del hostname `test.vitrioltcg.com` (2026-10-04)

**Decisión del board (2026-10-04): mantener AMBOS túneles con su diseño
original — `test.vitrioltcg.com` sirve el dev de la NOTEBOOK (para probar
cambios fuera del homelab) y `vitrioltcg.com` sigue en la VM (prod).**
Recuperación: opción B (`make tunnel-up` en la notebook).

**Estaba caído (HTTP 530)** — hallazgo VIT-53, documentado en VIT-61. Causa
verificada: hay DOS túneles y el DNS de `test` apunta a uno distinto del que
sirve prod:

| Túnel | Dónde | Ingress | Hostnames |
|---|---|---|---|
| `3a2c42ad-…` (systemd `cloudflared`) | VM .101 | `/etc/cloudflared/config.yml` | `vitrioltcg.com`, `www` (200 OK) |
| túnel dev (`make tunnel-*`, `equipo-ejemplo`) | notebook | `infra/tunnel/config.yml` | `test.vitrioltcg.com` |

El DNS de `test` resuelve a Cloudflare pero el túnel al que apunta no está
corriendo (530). **Recuperarlo o retirarlo del docs es decisión del board.**

Opción A — rutear `test` al túnel de la VM (requiere sudo en .101):

```bash
# 1. Agregar el hostname al ingress de la VM (antes de la regla 404):
#      - hostname: test.vitrioltcg.com
#        service: https://localhost:443
#        originRequest:
#          noTLSVerify: true
sudo nano /etc/cloudflared/config.yml

# 2. Re-apuntar el DNS de test al túnel de la VM (-f sobrescribe el CNAME)
sudo cloudflared tunnel route dns -f 3a2c42ad-a509-4451-b8bc-4de67abc5542 test.vitrioltcg.com

# 3. Reiniciar y verificar
sudo systemctl restart cloudflared
curl -sf https://test.vitrioltcg.com/health
```

Opción B — revivir el túnel dev de la notebook (apunta al nginx local, no al
de prod): `cd infra && make tunnel-up`.

Opción C — retirarlo: borrar el registro DNS de `test` en el dashboard de
Cloudflare y limpiar las referencias en `Makefile` (targets `tunnel-*`) y
este doc.

## Upgrade de seguridad: certificados eMudhra (VIT-112, 2026-11-08)

Cloudflare notificó (blog 2026-10-20) que 8 certificados intermedios de
eMudhra (emSign) usan claves privadas débiles; cualquiera que obtenga esas
claves puede emitir certificados que impersonen cualquier sitio. cloudflared
< 2026.10.2 sigue confiando en esos intermedios. Requisito: toda instancia
>= 2026.10.2 (macOS sin Homebrew >= 2026.10.3; Docker: imagen
`cloudflare/cloudflared:2026.10.3`).

Inventario de instancias y estado:

| Instancia | Uso | Estado 2026-11-08 |
|---|---|---|
| systemd en VM .101 (túnel `3a2c42ad`) | PROD `vitrioltcg.com` + `www` | PENDIENTE: versión desconocida (sin ruta a la VM); comandos abajo |
| contenedor `mtcg-cloudflared` (notebook) | dev `test.vitrioltcg.com` | Imagen pineada a `2026.10.3` en `docker-compose.tunnel.yml`; se aplica sola en el próximo `make tunnel-up` |
| CLI `tunnel/bin/cloudflared` (notebook) | mgmt del túnel dev | Era 2026.9.1; re-descargado a 2026.10.3 en VIT-112. Futuro: `make tunnel-cli-upgrade` |

Chequeo previo de orígenes HTTPS (requisito del advisory): prod y dev entran
a `nginx:443` con Origin Certificate de Cloudflare, que no encadena a
eMudhra, y `noTLSVerify` ya está activo por diseño (ver "Cómo funciona el
routing"). El upgrade no debería romper ningún origen. Regla del advisory:
si tras upgradear aparecen errores de certificado, NO arreglarlos
desactivando la verificación; el certificado del origen se reemplaza.

Comandos para la VM .101 (PROD, correr con acceso a la VM):

```bash
# 1. Versión actual (si ya dice >= 2026.10.2, no hace falta nada)
cloudflared --version

# 2. Upgrade según cómo quedó instalado:
# a) paquete .deb:
wget https://github.com/cloudflare/cloudflared/releases/download/2026.10.3/cloudflared-linux-amd64.deb
sudo dpkg -i cloudflared-linux-amd64.deb
# b) binario suelto:
sudo curl -fsSL -o /usr/local/bin/cloudflared \
  https://github.com/cloudflare/cloudflared/releases/download/2026.10.3/cloudflared-linux-amd64
sudo chmod +x /usr/local/bin/cloudflared

# 3. Reinicio y verificación
sudo systemctl restart cloudflared
cloudflared --version
curl -sf https://vitrioltcg.com/health
```

El restart corta conexiones largas (WebSockets, sesiones TCP vivas) y espera
hasta 30s de grace period; para el tráfico REST de vitrioltcg.com es una
ventana de segundos. Si se quiere cero downtime, el advisory pide levantar
una réplica temporal del mismo túnel en otro host antes de reiniciar
(sección "Replicas and high availability" del advisory).

Hallazgo paralelo (2026-11-08, NO causado por este upgrade): el edge
responde 530 / error 1033 en `vitrioltcg.com` y `www`; el conector de la VM
está desconectado de Cloudflare. Desde la notebook (hoy en 192.168.0.x) no
hay ruta a 192.168.1.x para verificar si la VM está viva. Al recuperar
acceso: `systemctl status cloudflared` y `journalctl -u cloudflared -n 50`.

Verificación vía API de Cloudflare (2026-11-08, `tunnel list`/`tunnel info`
con el cert de `tunnel/cfhome`): la cuenta tiene 3 túneles, `equipo-ejemplo`
(dev, 2181aa26), `host-ejemplo` (experimento de setup, 547d607a) y
`host-ejemplo` (prod, 3a2c42ad); los tres con 0 conexiones activas. El
systemd histórico de la notebook, si sigue instalado, NO está conectado a
nada hoy. El ID `3cc01186` citado en la sección histórica de abajo no existe
en la cuenta (túnel borrado o error del doc; `host-ejemplo` es 3a2c42ad).
Además la CLI reporta que existe 2026.10.7 como versión más nueva; 2026.10.3
ya cumple el advisory (>=2026.10.2).

## Fix del conector dev: DNS del bridge docker (VIT-112, 2026-11-08)

Síntoma: tras `make tunnel-up`, el contenedor `mtcg-cloudflared` queda Up
pero sin conectores (edge 530/1033). Los logs muestran
`lookup region1.v2.argotunnel.com. on 127.0.0.11:53: read udp ...: i/o
timeout`: el DNS embebido de docker no logra forwardear en esta red.

Evidencia cruzada: un conector con las MISMAS creds y versión, corriendo en
el netns del host, registra 4 conexiones QUIC y sirve 200 punta a punta
(pre-checks DNS/UDP/TCP/API todos PASS). O sea, el problema es exclusivo del
entorno del bridge (lección de la bóveda: `docker-dns-en-contenedores`).

Fix aplicado (misma rama VIT-112): `network_mode: host` en el servicio
cloudflared + origen `https://127.0.0.1:443` (nginx publica 443 en el host).
Rationale: saca el DNS de docker del camino, es portable a cualquier red, y
replica el diseño real de prod (cloudflared systemd → localhost:443).
Alternativa rechazada: `dns:` fijo en el compose (el resolver cambia de red
en red; el host ya resuelve bien vía systemd-resolved).

Aplicarlo: `make tunnel-up` (recrea el contenedor por el cambio de config).

## Túnel histórico de la notebook (pre-cutover: servía prod, hoy dev)

> Post-cutover (VIT-77) el túnel de la VM es el que sirve
> `vitrioltcg.com` (verificado 2026-10-04). Esta sección describe el setup
> original en la notebook.

El túnel ya está configurado como **servicio systemd** (`enabled`): arranca
automáticamente al bootear la PC. No requiere intervención manual para el túnel en sí.

```
Cloudflare Edge → host-ejemplo → nginx:443 (TLS) → BFF:8000
```

| Componente | Detalle |
|---|---|
| Túnel | `host-ejemplo` (ID: `3cc01186-6d69-4fef-af64-06699b83885b`) |
| Dominio | `vitrioltcg.com` y `www.vitrioltcg.com` |
| Config sistema | `/etc/cloudflared/config.yml` |
| Credencial | `/etc/cloudflared/3cc01186-6d69-4fef-af64-06699b83885b.json` |
| TLS | Nginx con Origin Certificate (`infra/nginx/ssl/origin.crt`) |

---

## Después de un reboot

El túnel Cloudflare arranca solo. Lo único manual es levantar el stack Docker:

```bash
cd ~/ProyectoMagicTCG/infra

# Levantar infraestructura + servicios
make full

# Si solo querés los servicios (sin workers ni observabilidad):
make dev
```

Verificar que todo esté en pie:

```bash
# Túnel Cloudflare
sudo systemctl status cloudflared

# Stack Docker
docker ps --format "table {{.Names}}\t{{.Status}}" | grep mtcg

# Hit de prueba (desde la misma PC)
curl -sf https://vitrioltcg.com/health | python3 -m json.tool
```

---

## Comandos del túnel

```bash
# Ver estado
sudo systemctl status cloudflared

# Ver logs en tiempo real
sudo journalctl -u cloudflared -f

# Reiniciar el túnel (si las conexiones se colgaron)
sudo systemctl restart cloudflared

# Ver conexiones activas hacia Cloudflare
cloudflared tunnel info host-ejemplo
```

---

## Apagar el stack limpiamente

```bash
cd ~/ProyectoMagicTCG/infra

# Bajar todo (Docker)
make down

# El túnel cloudflared sigue corriendo como servicio — eso está bien.
# Si querés apagarlo también:
sudo systemctl stop cloudflared

# Apagar la PC
sudo shutdown now
```

> El túnel puede quedar corriendo aunque Docker esté abajo: Cloudflare devolverá
> error 502/530 a los clientes hasta que el stack vuelva a levantarse.

---

## Forzar parada total (mantenimiento)

```bash
make down
sudo systemctl stop cloudflared
```

Para volver a levantar:

```bash
cd ~/ProyectoMagicTCG/infra
sudo systemctl start cloudflared
make full
```

---

## Cómo funciona el routing

```
Internet
  │
  ▼
Cloudflare Edge (vitrioltcg.com)
  │  HTTPS terminado en Cloudflare
  ▼
cloudflared (servicio systemd, puerto saliente — sin puertos entrantes abiertos)
  │  HTTPS hacia localhost:443 (noTLSVerify=true)
  ▼
Nginx (Docker, puerto 443)
  │  TLS: Origin Certificate de Cloudflare
  │  Reverse proxy
  ▼
BFF API Gateway (Docker, puerto 8000)
  │
  ├── /api/v1/*        → BFF FastAPI
  ├── /ocr/*           → OCR Service :8005
  └── /search/*        → Search Service :8004
```

**Por qué `noTLSVerify=true`:** el certificado de nginx es un Origin Certificate
de Cloudflare (solo válido entre Cloudflare y el servidor). cloudflared no puede
verificarlo con las CAs públicas, por eso se omite la verificación.

---

## Renovar el Origin Certificate

Los Origin Certificates de Cloudflare duran hasta 15 años. Si necesitás regenerarlo:

1. Cloudflare Dashboard → SSL/TLS → Origin Server → Create Certificate
2. Reemplazar `infra/nginx/ssl/origin.crt` y `infra/nginx/ssl/origin.key`
3. `docker compose -f docker-compose.yml -f docker-compose.services.yml restart nginx`

---

## Troubleshooting

**El sitio no responde aunque el túnel esté activo:**
```bash
# 1. Verificar que el stack Docker está corriendo
docker ps | grep mtcg-bff

# 2. Verificar nginx
docker logs mtcg-nginx --tail=20

# 3. Verificar que nginx llega al BFF
docker exec mtcg-nginx wget -qO- http://bff:8000/health
```

**El túnel se desconectó:**
```bash
sudo systemctl restart cloudflared
sudo journalctl -u cloudflared -n 50
```

**Cambiar a qué puerto apunta el túnel:**
Editar `/etc/cloudflared/config.yml` y reiniciar el servicio:
```bash
sudo nano /etc/cloudflared/config.yml
sudo systemctl restart cloudflared
```
