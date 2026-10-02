# Loki - Agregación de Logs

## Descripción

Loki es el sistema de agregación de logs inspirado en Prometheus. A diferencia de ELK, Loki no indexa el contenido de los logs, solo los labels, lo que lo hace mucho más eficiente en almacenamiento y costo.

## Propósito

- **Agregación de logs**: Centraliza logs de todos los containers
- **Consultas eficientes**: LogQL para búsqueda y filtrado
- **Integración con Grafana**: Visualización en dashboards
- **Correlación**: Relacionar logs con métricas y traces

## Arquitectura

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│  Containers │────▶│  Promtail   │────▶│    Loki     │
│   (stdout)  │     │   (agent)   │     │  (storage)  │
└─────────────┘     └─────────────┘     └──────┬──────┘
                                               │
                                               ▼
                                        ┌─────────────┐
                                        │   Grafana   │
                                        │  (queries)  │
                                        └─────────────┘
```

## Configuración

### Loki Config
```
infra/loki/loki-config.yml
```

### Promtail Config
```
infra/promtail/promtail-config.yml
```

### Promtail - Descubrimiento de Logs

Promtail descubre automáticamente los logs de Docker:

```yaml
scrape_configs:
  - job_name: containers
    docker_sd_configs:
      - host: unix:///var/run/docker.sock
        refresh_interval: 5s
    relabel_configs:
      - source_labels: [__meta_docker_container_name]
        target_label: container
      - source_labels: [__meta_docker_container_log_stream]
        target_label: stream
```

## Acceso

- **API**: http://localhost:3110
- **Push API**: http://localhost:3110/loki/api/v1/push
- **Query API**: http://localhost:3110/loki/api/v1/query
- **Container**: `mtcg-loki`

## Uso

### Consultas Básicas (LogQL)

```logql
# Logs de un servicio específico
{container="mtcg-bff"}

# Logs con filtro de texto
{container="mtcg-bff"} |= "error"

# Logs con múltiples filtros
{container="mtcg-bff"} |= "error" != "timeout"

# Logs con regex
{container="mtcg-catalog"} |~ "status=[45][0-9]{2}"

# Extraer campos (logfmt)
{container="mtcg-bff"} | logfmt | level = "error"

# Contar logs por nivel
sum by (level) (count_over_time({container="mtcg-bff"} | logfmt | level [5m]))

# Rate de errores
sum(rate({container="mtcg-bff"} |= "error" [5m]))
```

### Via API

```bash
# Query instantánea
curl -G "http://localhost:3110/loki/api/v1/query" \
  --data-urlencode 'query={container="mtcg-bff"}' \
  --data-urlencode 'limit=10'

# Query de rango
curl -G "http://localhost:3110/loki/api/v1/query_range" \
  --data-urlencode 'query={container="mtcg-bff"} |= "error"' \
  --data-urlencode 'start=1708300000000000000' \
  --data-urlencode 'end=1708303600000000000' \
  --data-urlencode 'limit=100'

# Labels disponibles
curl "http://localhost:3110/loki/api/v1/labels"
```

### En Grafana

1. Ir a **Explore**
2. Seleccionar datasource **Loki**
3. Escribir query LogQL
4. Cambiar entre modo **Table** y **Logs**

## Labels Disponibles

| Label | Descripción |
|-------|-------------|
| `container` | Nombre del container Docker |
| `stream` | stdout o stderr |
| `compose_service` | Nombre del servicio en compose |
| `source` | Fuente del log |

## Labels Personalizados

Los servicios MTCG usan structured logging con labels:

```json
{
  "timestamp": "2026-02-18T20:00:00Z",
  "level": "info",
  "logger": "bff_service.main",
  "message": "Request processed",
  "service": "bff-service",
  "environment": "production",
  "request_id": "abc-123"
}
```

Para filtrar en Loki:

```logql
# Por nivel
{container="mtcg-bff"} | logfmt | level = "error"

# Por servicio
{container="mtcg-bff"} | logfmt | service = "bff-service"

# Por request_id
{container="mtcg-bff"} | logfmt | request_id = "abc-123"
```

## Persistencia

Los logs se almacenan en el volume Docker `loki-data`. Configuración de retención:

```yaml
limits_config:
  retention_period: 168h  # 7 días
```

## Troubleshooting

### Logs No Aparecen

```bash
# Verificar que Promtail está corriendo
docker logs mtcg-promtail --tail 50

# Verificar conectividad a Loki (red interna: puerto de contenedor 3100)
docker exec mtcg-promtail wget -q -O- http://loki:3100/ready

# Verificar que el container tiene logs
docker logs mtcg-bff --tail 10
```

### Loki No Recibe Datos

```bash
# Verificar estado de Loki
curl http://localhost:3110/ready

# Ver métricas de ingesta
curl http://localhost:3110/metrics | grep loki_ingester

# Ver logs de Loki
docker logs mtcg-loki --tail 50
```

### Query Lenta

```bash
# Verificar tamaño de datos
curl http://localhost:3110/loki/api/v1/index/stats

# Usar límites de tiempo más cortos
# Reducir limit en queries
# Usar filtros más específicos
```

## Configuración Avanzada

### Agregar Labels Personalizados

En `promtail-config.yml`:

```yaml
pipeline_stages:
  - logfmt:
      mapping:
        level:
        service:
        request_id:
  - labels:
      level:
      service:
```

### Configurar Retención

En `loki-config.yml`:

```yaml
limits_config:
  retention_period: 720h  # 30 días
  per_stream_rate_limit: 10MB

compactor:
  working_directory: /loki/compactor
  shared_store: filesystem
  retention_enabled: true
  retention_delete_delay: 2h
```

### Multitenancy

Loki soporta multi-tenant, pero está deshabilitado por defecto:

```yaml
auth_enabled: false  # Single tenant mode
```

## Integración con Tracing

Para correlacionar logs con traces, incluir trace_id en los logs:

```python
logger.info(
    "Processing request",
    trace_id=trace_id,
    span_id=span_id,
)
```

Query en Grafana:

```logql
{container="mtcg-bff"} | logfmt | trace_id = "abc-123"
```
