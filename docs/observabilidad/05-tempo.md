# Tempo - Distributed Tracing

## Descripción

Tempo es el backend de distributed tracing del stack de observabilidad. Recibe traces de OpenTelemetry y permite visualizar el flujo de requests a través de múltiples servicios.

## Propósito

- **Distributed tracing**: Seguimiento de requests entre servicios
- **Análisis de latencia**: Identificar bottlenecks
- **Debugging**: Entender el flujo de requests
- **Correlación**: Relacionar traces con logs y métricas

## Arquitectura

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│   Servicio  │────▶│   OTLP      │────▶│    Tempo    │
│ (OTel SDK)  │     │  (gRPC)     │     │  (storage)  │
└─────────────┘     └─────────────┘     └──────┬──────┘
                                               │
                                               ▼
                                        ┌─────────────┐
                                        │   Grafana   │
                                        │  (queries)  │
                                        └─────────────┘
```

## Configuración

### Endpoint OTLP
- **gRPC**: `tempo:4317`
- **HTTP**: `tempo:4318`

### Variables de Entorno por Servicio

Todos los servicios tienen configurado:
```yaml
environment:
  - TEMPO_ENDPOINT=http://tempo:4317
```

### Instrumentación en Código

Los servicios usan OpenTelemetry SDK:

```python
from bff_service.observability.tracing import init_tracing, instrument_fastapi

# Inicializar tracing
init_tracing(
    service_name="bff-service",
    service_version="0.1.0",
    environment="production",
)

# Instrumentar FastAPI
instrument_fastapi(app)
```

## Acceso

- **API**: http://localhost:3200
- **gRPC OTLP**: localhost:4317
- **HTTP OTLP**: localhost:4318
- **Container**: `mtcg-tempo`

## Uso

### En Grafana (Explore)

1. Ir a **Explore**
2. Seleccionar datasource **Tempo**
3. Buscar por:
   - **Trace ID**: ID específico de trace
   - **Service**: Nombre del servicio
   - **TraceQL**: Query avanzado

### TraceQL Queries

```traceql
# Todos los traces del BFF
{.service.name="bff-service"}

# Traces con errores
{.service.name="bff-service" && status="error"}

# Traces lentos (>1s)
{.service.name="bff-service" && duration>1s}

# Traces de un endpoint específico
{.service.name="bff-service" && .http.route="/api/v1/library/items"}

# Traces con status code específico
{.http.status_code=500}
```

### Via API

```bash
# Buscar trace por ID
curl "http://localhost:3200/api/traces/<trace_id>"

# Query con TraceQL
curl -G "http://localhost:3200/api/search" \
  --data-urlencode 'q={.service.name="bff-service"}'
```

## Spans y Atributos

### Spans Automáticos

OpenTelemetry instrumenta automáticamente:
- HTTP requests (FastAPI)
- HTTP client calls (httpx)
- DB queries (SQLAlchemy - si está configurado)

### Atributos Comunes

| Atributo | Descripción |
|----------|-------------|
| `service.name` | Nombre del servicio |
| `service.version` | Versión del servicio |
| `http.method` | Método HTTP |
| `http.route` | Ruta del endpoint |
| `http.status_code` | Código de respuesta |
| `http.url` | URL completa |
| `net.host.name` | Host del servidor |

## Ejemplo de Trace

```
bff-service (HTTP GET /api/v1/library/items)
├── 15ms - Auth validation
├── 50ms - Library service call
│   ├── 10ms - DB query (library_db)
│   └── 35ms - Response serialization
├── 20ms - Catalog enrichment
│   ├── 5ms - Cache lookup
│   └── 15ms - DB query (catalog_db)
└── 5ms - Response building
Total: 90ms
```

## Correlación con Logs

Para correlacionar traces con logs, incluir trace context:

```python
from opentelemetry import trace

span = trace.get_current_span()
trace_id = span.context.trace_id

logger.info(
    "Processing request",
    trace_id=format(trace_id, 'x'),
)
```

En Grafana:
1. Buscar trace en Tempo
2. Click en "Logs for this span"
3. Ver logs correlacionados

## Troubleshooting

### No Aparecen Traces

```bash
# Verificar que el servicio tiene TEMPO_ENDPOINT configurado
docker exec mtcg-bff env | grep TEMPO

# Verificar conectividad a Tempo
docker exec mtcg-bff wget -q -O- http://tempo:4317/v1/traces

# Ver logs del servicio
docker logs mtcg-bff --tail 50 | grep -i "telemetry\|tracing"
```

### Tempo No Recibe Datos

```bash
# Verificar estado de Tempo
curl http://localhost:3200/ready

# Ver métricas de ingesta
curl http://localhost:3200/metrics | grep tempo_ingester

# Ver logs de Tempo
docker logs mtcg-tempo --tail 50
```

### Traces Incompletos

- Verificar que TODOS los servicios tienen `TEMPO_ENDPOINT`
- Verificar que el context propagation está funcionando
- Revisar sampling rate (puede estar muy bajo)

## Configuración Avanzada

### Sampling

Configurar sampling rate para reducir volumen:

```python
from opentelemetry.sdk.trace.sampling import TraceIdRatioBased

sampler = TraceIdRatioBased(0.1)  # 10% de traces
```

### Span Personalizado

Agregar spans manuales:

```python
from opentelemetry import trace

tracer = trace.get_tracer(__name__)

with tracer.start_as_current_span("custom_operation") as span:
    span.set_attribute("custom.attribute", "value")
    # ... código ...
```

### Propagación de Context

El context se propaga automáticamente via headers:
- `traceparent` (W3C Trace Context)
- `tracestate`

Para propagación manual:

```python
from opentelemetry.propagate import inject, extract

# Inyectar en headers salientes
headers = {}
inject(headers)

# Extraer de headers entrantes
context = extract(headers)
```

## Persistencia

Los traces se almacenan en el volume Docker `tempo-data`. Configuración de retención:

```yaml
compactor:
  compaction:
    block_retention: 48h  # 48 horas
```

## Métricas de Tempo

Tempo expone métricas de su propio funcionamiento:

```bash
curl http://localhost:3200/metrics | grep tempo_
```

Métricas útiles:
- `tempo_ingester_traces_created_total`
- `tempo_query_requests_total`
- `tempo_distributor_spans_received_total`
