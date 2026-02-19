# Prometheus - Recolección de Métricas

## Descripción

Prometheus es el sistema central de monitoreo y alertas del stack de observabilidad de MTCG. Recopila métricas de todos los microservicios, infraestructura y base de datos mediante el modelo de "pull" (scraping).

## Propósito

- **Recolección de métricas**: Scraping cada 15 segundos de todos los endpoints `/metrics`
- **Evaluación de alertas**: Reglas de alerting evaluadas cada 15 segundos
- **Almacenamiento temporal**: Time-series database para métricas históricas
- **Consultas**: PromQL para queries complejas

## Configuración

### Archivo Principal
```
infra/prometheus/prometheus.yml
```

### Targets Configurados

| Job | Puerto | Descripción |
|-----|--------|-------------|
| `bff` | 8000 | API Gateway |
| `catalog` | 8001 | Servicio de catálogo |
| `library` | 8002 | Servicio de inventario |
| `ingest` | 8003 | Servicio de ingesta |
| `search` | 8004 | Servicio de búsqueda |
| `ocr` | 8005 | Servicio OCR |
| `vector` | 8006 | Indexador de embeddings |
| `postgres` | 9187 | Métricas de PostgreSQL |
| `cadvisor` | 8080 | Métricas de containers |
| `node` | 9100 | Métricas de hardware |

### Variables de Scrape

```yaml
global:
  scrape_interval: 15s      # Frecuencia de recolección
  evaluation_interval: 15s  # Frecuencia de evaluación de reglas
```

## Acceso

- **UI Web**: http://localhost:9090
- **API**: http://localhost:9090/api/v1/
- **Container**: `mtcg-prometheus`

## Uso

### Consultas Básicas (PromQL)

```promql
# Request rate por servicio
sum(rate(http_requests_total[5m])) by (job)

# Latencia P95
histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m]))

# Error rate
sum(rate(http_requests_total{status=~"5.."}[5m])) / sum(rate(http_requests_total[5m]))

# Memoria de containers
container_memory_working_set_bytes{name!=""}

# CPU de containers
rate(container_cpu_usage_seconds_total{name!=""}[5m]) * 100
```

### Ver Targets

```bash
# Via API
curl http://localhost:9090/api/v1/targets | jq '.data.activeTargets[].labels.job'

# Via UI
# Navegar a Status → Targets
```

### Ver Reglas de Alerta

```bash
# Via API
curl http://localhost:9090/api/v1/rules | jq '.data.groups[].rules[].name'

# Via UI
# Navegar a Status → Rules
```

## Métricas Disponibles

### HTTP Metrics (todos los servicios)

| Métrica | Tipo | Descripción |
|---------|------|-------------|
| `http_requests_total` | Counter | Total de requests por método, endpoint, status |
| `http_request_duration_seconds` | Histogram | Latencia de requests |
| `http_requests_in_progress` | Gauge | Requests en vuelo |

### NATS Worker Metrics

| Métrica | Tipo | Descripción |
|---------|------|-------------|
| `nats_messages_processed_total` | Counter | Mensajes procesados por status |
| `nats_message_duration_seconds` | Histogram | Duración de procesamiento |
| `nats_messages_in_flight` | Gauge | Mensajes en procesamiento |

### PostgreSQL Metrics

| Métrica | Tipo | Descripción |
|---------|------|-------------|
| `pg_stat_activity_count` | Gauge | Conexiones activas |
| `pg_slow_queries_max_duration_seconds` | Gauge | Duración de queries lentos |

## Persistencia

Los datos se almacenan en el volume Docker `prometheus-data`. Por defecto retiene 15 días de datos.

## Troubleshooting

### Targets Down

```bash
# Verificar conectividad
docker exec mtcg-prometheus wget -q -O- http://host.docker.internal:8000/metrics

# Ver logs
docker logs mtcg-prometheus --tail 50
```

### Métricas No Disponibles

```bash
# Verificar que el endpoint /metrics responde
curl http://localhost:8000/metrics

# Verificar labels en Prometheus
curl 'http://localhost:9090/api/v1/label/__name__/values' | jq '.data[]' | grep http
```

### Reiniciar Prometheus

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra
docker compose -f docker-compose.yml -f docker-compose.observability.yml restart prometheus
```

## Configuración Adicional

### Agregar Nuevo Servicio

1. Editar `infra/prometheus/prometheus.yml`:

```yaml
scrape_configs:
  - job_name: 'nuevo-servicio'
    static_configs:
      - targets: ['host.docker.internal:8080']
        labels:
          service: 'nuevo-servicio'
          component: 'descripcion'
```

2. Reiniciar Prometheus:

```bash
docker compose -f docker-compose.yml -f docker-compose.observability.yml restart prometheus
```

### Cambiar Intervalo de Scrape

Modificar `scrape_interval` en `prometheus.yml` o por-job:

```yaml
- job_name: 'bff'
  scrape_interval: 10s  # Override global
  scrape_timeout: 5s
```
