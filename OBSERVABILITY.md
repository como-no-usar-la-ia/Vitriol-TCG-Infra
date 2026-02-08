# Multi-TCG Observability Stack

Guía completa para usar las herramientas de observabilidad del proyecto.

---

## 🚀 Quick Start

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra

# Levantar stack completo con observabilidad
make full

# Acceder a las herramientas
open http://localhost:3000  # Grafana (admin/admin)
open http://localhost:3200  # Tempo
open http://localhost:4040  # Pyroscope
open http://localhost:3001  # Uptime Kuma
open http://localhost:9093  # Alertmanager
```

---

## 🔍 Herramientas Disponibles

### 1. **Grafana** (http://localhost:3000)
**Visualización unificada de métricas, logs y traces**

- **Usuario:** `admin`
- **Password:** `admin`

**Datasources pre-configurados:**
- ✅ Prometheus (métricas)
- ✅ Loki (logs)
- ✅ Tempo (traces)
- ✅ Pyroscope (profiling)

**Explorar datos:**
```
1. Menú → Explore
2. Seleccionar datasource (Prometheus/Loki/Tempo)
3. Query builder o escribir query directa
```

**Traces → Logs correlation:**
- Los traces en Tempo enlazan automáticamente a logs en Loki
- Los logs muestran trace_id si está presente

---

### 2. **Tempo** (http://localhost:3200)
**Distributed Tracing - Ver el flujo completo de requests**

**Endpoints disponibles:**
- `4317` - OTLP gRPC (enviar traces)
- `4318` - OTLP HTTP (enviar traces)
- `9411` - Zipkin compatible
- `14268` - Jaeger compatible

**Instrumentar servicios Python:**

```python
# requirements.txt
opentelemetry-api
opentelemetry-sdk
opentelemetry-instrumentation-fastapi
opentelemetry-exporter-otlp

# En tu servicio FastAPI
from opentelemetry import trace
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from opentelemetry.exporter.otlp.proto.grpc.trace_exporter import OTLPSpanExporter
from opentelemetry.instrumentation.fastapi import FastAPIInstrumentor

# Setup
trace.set_tracer_provider(TracerProvider())
tracer = trace.get_tracer(__name__)

# Export to Tempo
otlp_exporter = OTLPSpanExporter(
    endpoint="http://tempo:4317",
    insecure=True
)
trace.get_tracer_provider().add_span_processor(
    BatchSpanProcessor(otlp_exporter)
)

# Instrument FastAPI
FastAPIInstrumentor.instrument_app(app)

# Manual spans
with tracer.start_as_current_span("process_card"):
    # Tu código aquí
    pass
```

**Ver traces en Grafana:**
```
1. Grafana → Explore → Tempo
2. Search by: TraceID, Service, Operation
3. Click trace → Ver waterfall completo
4. Click "Logs for this span" → Ver logs correlacionados
```

**Ejemplo de trace esperado:**
```
POST /ingest/batch
├─ ingest-service: create_batch (50ms)
├─ ingest-service: write_to_outbox (10ms)
├─ catalog-consumer: process_event (200ms)
│  ├─ catalog-service: resolve_card (150ms)
│  └─ catalog-service: write_to_outbox (20ms)
└─ library-consumer: create_item (30ms)
   └─ library-service: insert_db (25ms)

Total: 280ms
```

---

### 3. **Alertmanager** (http://localhost:9093)
**Gestión de alertas de Prometheus**

**Alertas pre-configuradas:**
- ❌ ServiceDown - Servicio HTTP caído
- ⚠️ HighErrorRate - >5% error rate
- ⚠️ HighLatency - p95 > 1s
- ❌ WorkerDown - Consumer/outbox relay caído
- ❌ PostgresDown - Base de datos caída
- ⚠️ PostgresTooManyConnections - >80 conexiones
- ⚠️ PostgresSlowQueries - Queries >30s

**Ver alertas activas:**
```bash
curl http://localhost:9093/api/v2/alerts | jq
```

**Configurar notificaciones:**

Editar `alertmanager/alertmanager.yml`:

```yaml
receivers:
  - name: 'slack'
    slack_configs:
      - api_url: 'YOUR_WEBHOOK_URL'
        channel: '#alerts'
        title: 'Alert: {{ .GroupLabels.alertname }}'
        text: '{{ range .Alerts }}{{ .Annotations.description }}{{ end }}'

  - name: 'email'
    email_configs:
      - to: 'alerts@example.com'
        from: 'alertmanager@example.com'
        smarthost: 'smtp.gmail.com:587'
        auth_username: 'correo-3@example.invalid'
        auth_password: 'your-app-password'
```

**Silenciar alertas:**
```bash
# Via Web UI
http://localhost:9093/#/silences

# Via CLI
curl -X POST http://localhost:9093/api/v2/silences \
  -H 'Content-Type: application/json' \
  -d '{
    "matchers": [{"name": "alertname", "value": "HighLatency", "isRegex": false}],
    "startsAt": "2024-01-01T00:00:00Z",
    "endsAt": "2024-01-01T02:00:00Z",
    "createdBy": "admin",
    "comment": "Maintenance window"
  }'
```

---

### 4. **Postgres Exporter** (http://localhost:9187/metrics)
**Métricas detalladas de PostgreSQL**

**Métricas custom exportadas:**

1. **pg_stat_statements** - Top 20 queries más lentas
   ```promql
   # Ver en Prometheus
   pg_stat_statements_mean_exec_time
   ```

2. **Database sizes**
   ```promql
   pg_database_size_bytes{datname="mtcg"}
   ```

3. **Table sizes**
   ```promql
   pg_table_size_total_bytes{tablename="library_item"}
   ```

4. **Slow queries**
   ```promql
   pg_slow_queries_max_duration_seconds
   ```

**Dashboards útiles en Grafana:**
- "PostgreSQL Overview" (importar desde Grafana.com: 9628)
- Ver queries lentas en tiempo real
- Connection pool usage
- Cache hit rates

**Habilitar pg_stat_statements en PostgreSQL:**

Si no está habilitado, agregar a `postgres/init/`:

```sql
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
```

---

### 5. **Pyroscope** (http://localhost:4040)
**Continuous Profiling - Ver qué consume CPU/memoria**

**Instrumentar servicios Python:**

```python
# requirements.txt
pyroscope-io

# En tu servicio
import pyroscope

pyroscope.configure(
    application_name="catalog-service",
    server_address="http://pyroscope:4040",
    tags={
        "env": "development",
        "service": "catalog"
    }
)

# Ya está! Pyroscope automáticamente profile tu app
```

**Ver profiles en el UI:**
```
1. Abrir http://localhost:4040
2. Seleccionar application (ej: catalog-service)
3. Ver flame graph
4. Click en funciones para drill-down
```

**Casos de uso:**
- 🔥 **CPU profiling:** ¿Qué función consume más CPU?
- 💾 **Memory profiling:** ¿Dónde están los memory leaks?
- ⏱️ **Comparar antes/después:** Deploy nuevo → comparar profiles
- 🔍 **Identificar bottlenecks:** En workers lentos

**Ejemplo: Identificar query lenta**
```
1. Ver flame graph del catalog-consumer
2. Buscar funciones de DB (sqlalchemy.execute)
3. Si consume >50% CPU → query lenta
4. Agregar índice o optimizar query
5. Re-deploy y comparar profiles
```

---

### 6. **Uptime Kuma** (http://localhost:3001)
**Monitoreo de uptime y healthchecks**

**Primera vez:**
```
1. Abrir http://localhost:3001
2. Crear cuenta admin
3. Agregar monitors
```

**Monitors recomendados:**

**HTTP Monitors:**
- BFF Health: `http://bff:8000/health`
- Catalog Health: `http://catalog:8001/catalog/health`
- Library Health: `http://library:8002/health`
- Ingest Health: `http://ingest:8003/health`
- Search Health: `http://search:8004/health`

**TCP Monitors:**
- PostgreSQL: `postgres:5432`
- NATS: `nats:4222`
- Redis: `redis:6379`

**Configurar notificaciones:**
```
Settings → Notifications
- Slack webhook
- Discord webhook
- Email (SMTP)
- Telegram bot
- etc.
```

**Status Page:**
```
Status Pages → New → Agregar monitors
Compartir URL pública para stakeholders
```

---

## 📊 Workflows Comunes

### Debugging de Request Lento

1. **Ver en Grafana (Prometheus):**
   ```promql
   histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m]))
   ```
   → Identificar servicio lento

2. **Ver trace en Tempo:**
   - Grafana → Explore → Tempo
   - Search by service + operation
   - Ver waterfall → identificar span lento

3. **Ver logs relacionados:**
   - En el trace, click "Logs for this span"
   - Ver errores o warnings en Loki

4. **Profile con Pyroscope:**
   - Si el problema es CPU, ver flame graph
   - Identificar función problemática

5. **Métricas de DB:**
   - Si es query lenta, ver postgres-exporter
   - Identificar query exacta en pg_stat_statements

### Debugging de Worker Stuck

1. **Verificar que esté corriendo:**
   ```bash
   make ps | grep consumer
   ```

2. **Ver logs:**
   ```bash
   docker compose logs -f catalog-consumer
   ```

3. **Ver alertas:**
   - Alertmanager → buscar "WorkerDown"

4. **Ver métricas NATS:**
   ```promql
   nats_stream_messages{stream="S_EVT"}  # Messages pending
   ```

5. **Trace del evento:**
   - Si hay trace_id en los logs
   - Buscar en Tempo para ver dónde se atascó

### Investigar Memory Leak

1. **Ver métricas de container:**
   ```promql
   container_memory_usage_bytes{name="mtcg-catalog"}
   ```

2. **Profile con Pyroscope:**
   - Seleccionar "alloc_space" (memory allocations)
   - Ver qué funciones allocan más memoria

3. **Comparar antes/después:**
   - Tomar snapshot ahora
   - Esperar 1 hora
   - Comparar flame graphs

### Alertas en Producción

1. **Configurar Alertmanager receivers** (Slack/email)

2. **Probar alertas:**
   ```bash
   # Simular servicio caído
   docker compose stop catalog
   
   # Esperar 1min
   # Verificar alerta en Alertmanager
   # Verificar notificación en Slack
   
   # Restaurar
   docker compose start catalog
   ```

3. **Tune alertas** (editar `prometheus/alerts.yml`):
   - Ajustar thresholds
   - Ajustar `for: ` duration
   - Agregar nuevas alertas

---

## 🎓 Queries Útiles

### Prometheus (Métricas)

```promql
# Request rate por servicio
sum(rate(http_requests_total[5m])) by (job)

# Error rate
sum(rate(http_requests_total{status=~"5.."}[5m])) by (job)

# Latency p95
histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m]))

# DB connection pool
pg_stat_activity_count

# NATS stream lag
nats_stream_messages{stream="S_EVT"}

# Memory usage por container
container_memory_usage_bytes / 1024 / 1024  # MB
```

### Loki (Logs)

```logql
# Logs de servicio específico
{job="catalog"} |= "error"

# Logs con trace ID
{job="catalog"} |~ "trace_id=\\w+"

# Rate de errors
sum(rate({job="catalog"} |= "ERROR" [5m]))

# Logs de worker específico
{container_name="mtcg-catalog-consumer"}
```

### Tempo (Traces)

```
# Por servicio
{service.name="catalog-service"}

# Por operación
{span.name="resolve_card"}

# Traces lentos (>1s)
{duration > 1s}

# Por status
{status=error}
```

---

## 🔧 Configuración Avanzada

### Retención de Datos

**Prometheus:** 30 días (configurado en docker-compose)
```yaml
command:
  - '--storage.tsdb.retention.time=30d'
```

**Tempo:** 48 horas (configurado en tempo.yaml)
```yaml
compactor:
  compaction:
    block_retention: 48h
```

**Loki:** 30 días (configurar en loki-config.yml)

### Escalabilidad

Para producción, considerar:
- **Prometheus:** Usar remote write a Thanos/Cortex
- **Tempo:** Usar S3/GCS para storage
- **Loki:** Distribuir con microservices mode
- **Pyroscope:** Usar remote storage

### Seguridad

```yaml
# Agregar autenticación en docker-compose.observability.yml
grafana:
  environment:
    GF_AUTH_ANONYMOUS_ENABLED: false
    GF_SECURITY_ADMIN_PASSWORD: ${GRAFANA_ADMIN_PASSWORD}

alertmanager:
  command:
    - '--web.route-prefix=/'
    - '--config.file=/etc/alertmanager/alertmanager.yml'
    - '--web.external-url=https://alertmanager.yourdomain.com'
```

---

## 📚 Recursos

- **Prometheus Queries:** https://prometheus.io/docs/prometheus/latest/querying/basics/
- **Tempo Docs:** https://grafana.com/docs/tempo/latest/
- **Alertmanager Config:** https://prometheus.io/docs/alerting/latest/configuration/
- **Pyroscope Docs:** https://grafana.com/docs/pyroscope/latest/
- **Uptime Kuma:** https://github.com/louislam/uptime-kuma

---

## 🐛 Troubleshooting

### Grafana no se conecta a datasources

```bash
# Verificar que los servicios estén en la misma red
docker compose ps --format "table {{.Name}}\t{{.Networks}}"

# Probar conectividad
docker exec mtcg-grafana wget -O- http://prometheus:9090/-/healthy
```

### Tempo no recibe traces

```bash
# Verificar que el exporter esté configurado correctamente
# Endpoint correcto: http://tempo:4317 (gRPC) o http://tempo:4318 (HTTP)

# Ver logs de Tempo
docker compose logs tempo | grep -i error
```

### Alertas no se envían

```bash
# Verificar Prometheus apunta a Alertmanager
curl http://localhost:9090/api/v1/alertmanagers

# Ver config de Alertmanager
curl http://localhost:9093/api/v2/status

# Ver logs
docker compose logs alertmanager
```

---

**Implementado:** 2026-02-07  
**Stack completo:** Grafana + Prometheus + Loki + Tempo + Alertmanager + Postgres Exporter + Pyroscope + Uptime Kuma
