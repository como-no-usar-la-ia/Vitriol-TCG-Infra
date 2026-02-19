# Métricas de NATS Workers

## Descripción

Los workers de NATS (consumers y outbox relays) tienen métricas específicas para monitorear el procesamiento de eventos asíncronos.

## Propósito

- **Monitoreo de procesamiento**: Ver mensajes procesados, errores, latencia
- **Detección de problemas**: Consumers atascados, mensajes en DLQ
- **Performance**: Optimizar throughput

## Métricas Disponibles

### Contadores

| Métrica | Tipo | Labels | Descripción |
|---------|------|--------|-------------|
| `nats_messages_processed_total` | Counter | `service`, `consumer`, `status` | Total de mensajes procesados |
| `nats_dlq_messages_total` | Counter | `service`, `consumer`, `original_subject` | Mensajes enviados a DLQ |
| `nats_outbox_events_published_total` | Counter | `service`, `event_type`, `status` | Eventos publicados del outbox |

### Histogramas

| Métrica | Tipo | Labels | Descripción |
|---------|------|--------|-------------|
| `nats_message_duration_seconds` | Histogram | `service`, `consumer`, `subject` | Duración de procesamiento |
| `nats_outbox_relay_duration_seconds` | Histogram | `service` | Duración de batch del outbox relay |

### Gauges

| Métrica | Tipo | Labels | Descripción |
|---------|------|--------|-------------|
| `nats_messages_in_flight` | Gauge | `service`, `consumer` | Mensajes en procesamiento |
| `nats_consumer_lag` | Gauge | `service`, `consumer`, `stream` | Mensajes pendientes |

## Labels

### service
Nombre del servicio que procesa mensajes:
- `catalog`
- `library`
- `ingest`
- `vector`

### consumer
Nombre del consumer:
- `catalog-service` (consumer de events)
- `library-service` (consumer de events)
- `catalog-outbox-relay` (outbox relay)
- `library-outbox-relay` (outbox relay)

### status
Estado del procesamiento:
- `success`: Procesamiento exitoso
- `error`: Error en procesamiento
- `retry`: Reintento programado

### subject
Subject NATS del mensaje:
- `evt.ingest.accepted.v1`
- `evt.catalog.resolved.v1`

## Uso en Código

### NATSMessageTracker

Context manager para trackear procesamiento:

```python
from mtcg_common.metrics import NATSMessageTracker

# En el consumer
async def _process_message(self, msg) -> None:
    with NATSMessageTracker("catalog", "catalog-service", msg.subject) as tracker:
        try:
            await self._handler.handle(msg.data)
            await msg.ack()
            tracker.success()
        except Exception as e:
            tracker.error()
            await msg.nak(delay=5)
```

### OutboxRelayTracker

Context manager para outbox relay:

```python
from mtcg_common.metrics import OutboxRelayTracker

async def relay_batch(self) -> None:
    with OutboxRelayTracker("catalog") as tracker:
        for event in events:
            try:
                await self._publish(event)
                tracker.record_success(event.event_type)
            except Exception:
                tracker.record_error(event.event_type)
```

## Queries Útiles

### Rate de procesamiento

```promql
# Mensajes por segundo
sum(rate(nats_messages_processed_total[5m])) by (service, consumer)

# Mensajes exitosos
sum(rate(nats_messages_processed_total{status="success"}[5m])) by (service)

# Errores
sum(rate(nats_messages_processed_total{status="error"}[5m])) by (service)
```

### Latencia

```promql
# P50 de procesamiento
histogram_quantile(0.50,
  sum(rate(nats_message_duration_seconds_bucket[5m])) by (le, service)
)

# P95 de procesamiento
histogram_quantile(0.95,
  sum(rate(nats_message_duration_seconds_bucket[5m])) by (le, service)
)
```

### Errores

```promql
# Tasa de errores
sum(rate(nats_messages_processed_total{status="error"}[5m]))
/
sum(rate(nats_messages_processed_total[5m]))

# Por servicio
sum(rate(nats_messages_processed_total{status="error"}[5m])) by (service)
/
sum(rate(nats_messages_processed_total[5m])) by (service)
```

### Backlog

```promql
# Mensajes en vuelo
sum(nats_messages_in_flight) by (service, consumer)

# Lag del consumer
nats_consumer_lag
```

### DLQ

```promql
# Mensajes en DLQ (acumulados)
sum(nats_dlq_messages_total) by (service)

# Rate hacia DLQ
sum(rate(nats_dlq_messages_total[1h])) by (service)
```

## Dashboard en Grafana

Los dashboards de servicios incluyen sección "NATS Consumer":

- **NATS Messages Processed**: Timeseries de rate por consumer/status
- **NATS Message Status**: Stat de errores vs éxitos acumulados

## Alertas

### Alertas Recomendadas

```yaml
# Alta tasa de errores
- alert: NATSHighErrorRate
  expr: |
    sum(rate(nats_messages_processed_total{status="error"}[5m])) by (service)
    /
    sum(rate(nats_messages_processed_total[5m])) by (service) > 0.1
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: "High NATS error rate on {{ $labels.service }}"
    description: "{{ $labels.service }} has >10% message processing errors"

# Consumer sin actividad
- alert: NATSConsumerStalled
  expr: |
    rate(nats_messages_processed_total[5m]) == 0
    and nats_messages_in_flight > 0
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: "NATS consumer {{ $labels.consumer }} may be stalled"
    description: "No messages processed but messages in flight"

# Muchos mensajes en DLQ
- alert: NATSHighDLQRate
  expr: rate(nats_dlq_messages_total[1h]) > 10
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: "High DLQ rate for {{ $labels.service }}"
    description: "{{ $labels.service }} sending many messages to DLQ"
```

## Troubleshooting

### Mensajes No Se Procesan

```bash
# Verificar que el consumer está corriendo
docker ps | grep consumer

# Ver logs del consumer
docker logs mtcg-catalog-consumer --tail 50

# Verificar métricas
curl http://localhost:8001/metrics | grep nats_messages_processed
```

### Alta Latencia

1. Revisar queries a DB
2. Verificar que no hay locks
3. Aumentar batch size si es necesario

### Muchos Errores

```bash
# Ver logs de errores
docker logs mtcg-catalog-consumer 2>&1 | grep -i error

# Ver mensajes en DLQ
# Conectarse a NATS y ver stream S_DLQ
```

## Arquitectura

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│   Producer  │────▶│ NATS Stream │────▶│   Consumer  │
│  (ingest)   │     │   (S_EVT)   │     │  (catalog)  │
└─────────────┘     └─────────────┘     └──────┬──────┘
                                               │
                    ┌──────────────────────────┼──────────────────────────┐
                    │                          │                          │
                    ▼                          ▼                          ▼
             ┌───────────┐              ┌───────────┐              ┌───────────┐
             │  success  │              │   error   │              │   retry   │
             │  + ack()  │              │  + nak()  │              │ + nak(d)  │
             └───────────┘              └─────┬─────┘              └───────────┘
                                              │
                                              ▼
                                       ┌───────────┐
                                       │    DLQ    │
                                       │  (S_DLQ)  │
                                       └───────────┘
```
