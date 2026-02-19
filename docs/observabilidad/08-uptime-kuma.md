# Uptime Kuma - Monitoreo de Uptime

## Descripción

Uptime Kuma es una herramienta de monitoreo de uptime auto-alojada, similar a Uptime Robot. Permite monitorear la disponibilidad de servicios vía HTTP, TCP, ping, etc.

## Propósito

- **Monitoreo de disponibilidad**: Verificar que los servicios están online
- **Historial de uptime**: Tracking de disponibilidad histórica
- **Notificaciones**: Alertas cuando un servicio cae
- **Status page**: Página de estado pública (opcional)

## Estado Actual

⚠️ **Requiere configuración inicial via UI**

Uptime Kuma está desplegado pero necesita configuración manual ya que no tiene API de provisioning para el setup inicial.

## Acceso

- **UI**: http://localhost:3001
- **Container**: `mtcg-cg-uptime-kuma`

## Configuración Inicial

### Paso 1: Crear Cuenta Admin

1. Acceder a http://localhost:3001
2. Crear cuenta de administrador
3. Guardar credenciales de forma segura

### Paso 2: Agregar Monitors

Para cada servicio MTCG:

1. Click en **Add New Monitor**
2. Configurar:

| Monitor | Tipo | URL |
|---------|------|-----|
| BFF | HTTP | `http://host.docker.internal:8000/health` |
| Catalog | HTTP | `http://host.docker.internal:8001/catalog/health` |
| Library | HTTP | `http://host.docker.internal:8002/health` |
| Ingest | HTTP | `http://host.docker.internal:8003/health` |
| Search | HTTP | `http://host.docker.internal:8004/health` |
| OCR | HTTP | `http://host.docker.internal:8005/health` |
| Vector | HTTP | `http://host.docker.internal:8006/health` |
| PostgreSQL | HTTP | (usar Prometheus alert en su lugar) |
| NATS | TCP | `host.docker.internal:4222` |
| Redis | TCP | `host.docker.internal:6380` |

### Paso 3: Configurar Notificaciones

1. Ir a **Settings** → **Notifications**
2. Agregar canal de notificación:
   - **Email**: SMTP configuration
   - **Discord**: Webhook URL
   - **Slack**: Webhook URL
   - **Telegram**: Bot token
   - **Webhook**: Custom endpoint

### Configuración de Monitor Ejemplo

```
Monitor Type: HTTP(s)
Friendly Name: BFF API Gateway
URL: http://host.docker.internal:8000/health
Heartbeat Interval: 60 seconds
Retries: 3
Retry Interval: 60 seconds
Timeout: 48 seconds
```

## Servicios a Monitorear

| Servicio | Puerto | Health Endpoint | Categoría |
|----------|--------|-----------------|-----------|
| BFF | 8000 | `/health` | Core |
| Catalog | 8001 | `/catalog/health` | Core |
| Library | 8002 | `/health` | Core |
| Ingest | 8003 | `/health` | Core |
| Search | 8004 | `/health` | Core |
| OCR | 8005 | `/health` | Feature |
| Vector | 8006 | `/health` | Feature |
| Prometheus | 9090 | `/-/healthy` | Infra |
| Alertmanager | 9093 | `/-/healthy` | Infra |
| Grafana | 3000 | `/api/health` | Infra |
| Loki | 3100 | `/ready` | Infra |
| Tempo | 3200 | `/ready` | Infra |
| Pyroscope | 4040 | `/health` | Infra |
| NATS | 4222 | TCP check | Infra |
| Redis | 6380 | TCP check | Infra |
| PostgreSQL | 5432 | TCP check | Infra |

## Status Page Pública

Para crear una status page:

1. Ir a **Status Pages**
2. Click en **New Status Page**
3. Agregar título: "MTCG Platform Status"
4. Agregar monitors agrupados por categoría
5. Publicar y compartir URL

## Integración con Prometheus

Uptime Kuma puede exponer métricas para Prometheus:

1. Ir a **Settings** → **General**
2. Habilitar **Prometheus Exporter**
3. Agregar target a Prometheus:

```yaml
# prometheus/prometheus.yml
scrape_configs:
  - job_name: 'uptime-kuma'
    static_configs:
      - targets: ['uptime-kuma:3001']
```

## API (Push)

Uptime Kuma soporta API push para monitores tipo push:

```bash
# Push URL
curl "http://localhost:3001/api/push/TOKEN?status=up&msg=OK&ping=100"
```

Útil para:
- Cron jobs
- Batch processes
- Scripts de backup

## Troubleshooting

### No Puedo Acceder

```bash
# Verificar que el container está corriendo
docker ps | grep uptime-kuma

# Ver logs
docker logs mtcg-uptime-kuma --tail 50

# Verificar puerto
curl http://localhost:3001/
```

### Monitors Failing

```bash
# Verificar conectividad desde container
docker exec mtcg-uptime-kuma wget -q -O- http://host.docker.internal:8000/health

# Verificar que host.docker.internal resuelve
docker exec mtcg-uptime-kuma ping -c 1 host.docker.internal
```

### Notificaciones No Llegan

1. Verificar configuración SMTP/webhook
2. Usar "Test" button en configuración
3. Ver logs para errores de envío

## Persistencia

Los datos se almacenan en el volume Docker `uptime-kuma-data`:

```yaml
volumes:
  - uptime-kuma-data:/app/data
```

## Configuración Avanzada

### Docker Labels

Uptime Kuma puede descubrir servicios automáticamente via Docker labels:

```yaml
# En docker-compose
labels:
  - "uptime-kuma.auto=true"
  - "uptime-kuma.name=My Service"
  - "uptime-kuma.url=http://localhost:8080/health"
```

### Proxy/Reverse Proxy

Para exponer via nginx:

```nginx
location /uptime/ {
    proxy_pass http://uptime-kuma:3001/;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
}
```

## Comparación con Prometheus Alerts

| Característica | Uptime Kuma | Prometheus Alerts |
|----------------|-------------|-------------------|
| Facilidad de uso | ✅ Muy fácil | ⚠️ Requiere config |
| Notificaciones | ✅ Múltiples canales | ⚠️ Alertmanager |
| Status page | ✅ Built-in | ❌ No |
| Métricas detalladas | ❌ Básicas | ✅ Completas |
| Análisis de tendencias | ❌ Limitado | ✅ PromQL |

**Recomendación**: Usar AMBOS
- Uptime Kuma para status page y notificaciones simples
- Prometheus/Alertmanager para alertas técnicas detalladas
