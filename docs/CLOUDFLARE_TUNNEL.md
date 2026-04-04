# Cloudflare Tunnel — Vitriol TCG

Acceso remoto a la app via `vitrioltcg.com` sin exponer puertos directamente.

## Estado actual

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
