# Grafana - Visualización y Dashboards

## Descripción

Grafana es la plataforma de visualización central del stack de observabilidad. Proporciona dashboards interactivos para monitorear todos los aspectos del sistema MTCG.

## Propósito

- **Visualización de métricas**: Dashboards interactivos con gráficos, gauges, tablas
- **Correlación de datos**: Logs, métricas y traces en una sola UI
- **Exploración**: Query ad-hoc de Prometheus, Loki y Tempo
- **Alertas visuales**: Notificaciones basadas en umbrales

## Configuración

### Archivo de Provisioning
```
infra/grafana/provisioning/dashboards/dashboard.yml
```

### Datasources Configurados

| Datasource | Tipo | Propósito |
|------------|------|-----------|
| Prometheus | Metrics | Métricas de tiempo real |
| Loki | Logs | Agregación de logs |
| Tempo | Tracing | Distributed tracing |
| Pyroscope | Profiling | Continuous profiling |

### Dashboards Disponibles

| Dashboard | Archivo | Descripción |
|-----------|---------|-------------|
| MTCG Overview | `mtcg-overview.json` | Vista general del sistema |
| Catalog Service | `json/catalog-service.json` | Métricas de catálogo |
| Library Service | `json/library-service.json` | Métricas de inventario |
| Search Service | `json/search-service.json` | Métricas de búsqueda |
| OCR Service | `json/ocr-service.json` | Métricas de OCR |
| Vector Indexer | `json/vector-service.json` | Métricas de embeddings |
| Logs Overview | `json/logs-overview.json` | Vista de logs |

## Acceso

- **URL**: http://localhost:3000
- **Usuario**: `admin`
- **Contraseña**: `admin`
- **Container**: `mtcg-grafana`

## Uso

### Navegar Dashboards

1. Acceder a http://localhost:3000
2. Ir a **Dashboards** → **Browse**
3. Seleccionar folder **MTCG**
4. Elegir dashboard deseado

### Explorar Métricas (Explore)

1. Click en **Explore** en el menú lateral
2. Seleccionar datasource (Prometheus)
3. Escribir query PromQL:
   ```promql
   rate(http_requests_total[5m])
   ```
4. Click en **Run query**

### Explorar Logs

1. Click en **Explore**
2. Seleccionar datasource **Loki**
3. Usar LogQL:
   ```logql
   {service="bff"} |= "error"
   ```

### Explorar Traces

1. Click en **Explore**
2. Seleccionar datasource **Tempo**
3. Buscar por Trace ID o usar query:
   ```traceql
   {.service.name="bff"}
   ```

## Dashboards por Servicio

### MTCG Overview

Dashboard principal con:
- Request rate por servicio
- Error rate (5xx)
- Latencia P50/P95/P99
- Estado de salud de servicios
- CPU y memoria de containers
- Métricas de host (CPU, memoria, disco, red)

### Catalog Service

- Request rate por endpoint
- Latencia P50/P95/P99
- Error rate
- DB query duration
- Conexiones a PostgreSQL
- NATS messages procesados

### Library Service

- Request rate por endpoint
- Latencia P50/P95/P99
- Error rate
- DB query duration
- Estadísticas de colección (items, locations, decks)

### Search Service

- Request rate por endpoint
- Latencia de queries
- Error rate
- Cache hit/miss ratio

### OCR Service

- Request rate
- Latencia de procesamiento OCR
- Confidence score promedio
- Cards detectadas vs set codes encontrados
- Exact match rate

### Vector Indexer

- Request rate
- Latencia de generación de embeddings
- Duración de búsqueda semántica
- Cartas indexadas por proveedor (E5/GLM)

## Crear Nuevo Dashboard

### Via UI

1. **Dashboards** → **New Dashboard**
2. Agregar visualizations
3. Configurar queries
4. Guardar en folder MTCG

### Via JSON

1. Crear archivo en `infra/grafana/dashboards/json/`
2. Exportar dashboard existente como referencia
3. Modificar panels y queries
4. Reiniciar Grafana o esperar auto-refresh

```bash
# Ejemplo de estructura mínima
{
  "title": "Mi Dashboard",
  "uid": "mi-dashboard",
  "panels": [...],
  "templating": {"list": []}
}
```

## Alertas en Grafana

### Configurar Alerta

1. Editar panel en dashboard
2. Click en **Alert** tab
3. Configurar:
   - Condition (query vs threshold)
   - Evaluation interval
   - Notification channel

### Contact Points

Configurados en Grafana → Alerting → Contact points:
- Email
- Slack (si configurado)
- Webhook

## Variables de Dashboard

Los dashboards usan variables para filtrado dinámico:

| Variable | Descripción |
|----------|-------------|
| `$job` | Servicio a monitorear |
| `$instance` | Instancia específica |
| `$environment` | Ambiente (dev/staging/prod) |

## Persistencia

Los dashboards y configuración se almacenan en el volume Docker `grafana-data`.

## Troubleshooting

### Dashboards No Aparecen

```bash
# Verificar provisioning
docker exec mtcg-grafana ls /etc/grafana/provisioning/dashboards/

# Verificar datasources
docker exec mtcg-grafana ls /etc/grafana/provisioning/datasources/

# Reiniciar Grafana
docker compose -f docker-compose.yml -f docker-compose.observability.yml restart grafana
```

### Datasource No Conecta

```bash
# Verificar conectividad desde container
docker exec mtcg-grafana wget -q -O- http://prometheus:9090/-/healthy

# Ver logs
docker logs mtcg-grafana --tail 50
```

### Resetear Password

```bash
# Via CLI
docker exec -it mtcg-grafana grafana-cli admin reset-admin-password nueva-password
```

## Configuración Avanzada

### Agregar Datasource

Crear archivo en `infra/grafana/provisioning/datasources/`:

```yaml
apiVersion: 1
datasources:
  - name: MiDatasource
    type: prometheus
    url: http://mi-prometheus:9090
    access: proxy
    isDefault: false
```

### Configurar Auth

En `infra/grafana/grafana.ini` (si existe):

```ini
[auth]
disable_login_form = false

[auth.anonymous]
enabled = false

[security]
admin_user = admin
admin_password = ${GF_SECURITY_ADMIN_PASSWORD}
```
