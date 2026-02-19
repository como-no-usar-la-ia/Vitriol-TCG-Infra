# Stack de Observabilidad MTCG - Overview

## Introducción

El stack de observabilidad de MTCG proporciona visibilidad completa del sistema a través de las tres pilares de observabilidad: **métricas**, **logs** y **traces**, más **profiling** continuo.

## Arquitectura General

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           STACK DE OBSERVABILIDAD                           │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐    │
│   │ Prometheus  │   │    Loki     │   │    Tempo    │   │  Pyroscope  │    │
│   │  (Metrics)  │   │   (Logs)    │   │  (Tracing)  │   │ (Profiling) │    │
│   └──────┬──────┘   └──────┬──────┘   └──────┬──────┘   └──────┬──────┘    │
│          │                 │                 │                 │           │
│          └────────────────┬┴─────────────────┴─────────────────┘           │
│                           │                                                 │
│                    ┌──────┴──────┐                                         │
│                    │   Grafana   │                                         │
│                    │ (Visualiz.) │                                         │
│                    └─────────────┘                                         │
│                                                                             │
│   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐                      │
│   │Alertmanager │   │ Uptime Kuma │   │  Exporters  │                      │
│   │  (Alertas)  │   │  (Uptime)   │   │ (Infra M.)  │                      │
│   └─────────────┘   └─────────────┘   └─────────────┘                      │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                           MICROSERVICIOS MTCG                               │
├─────────────────────────────────────────────────────────────────────────────┤
│  BFF (8000) │ Catalog (8001) │ Library (8002) │ Ingest (8003) │ Search (8004) │
│  OCR (8005) │ Vector (8006)  │ Workers NATS   │ PostgreSQL    │ Redis/NATS    │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Componentes

### Núcleo (Core)

| Componente | Puerto | Propósito | Documentación |
|------------|--------|-----------|---------------|
| **Prometheus** | 9090 | Recolección de métricas | [01-prometheus.md](./01-prometheus.md) |
| **Grafana** | 3000 | Visualización y dashboards | [02-grafana.md](./02-grafana.md) |
| **Alertmanager** | 9093 | Gestión de alertas y notificaciones | [03-alertmanager.md](./03-alertmanager.md) |

### Logs y Tracing

| Componente | Puerto | Propósito | Documentación |
|------------|--------|-----------|---------------|
| **Loki** | 3100 | Agregación de logs | [04-loki.md](./04-loki.md) |
| **Promtail** | - | Shipper de logs | Incluido en 04-loki.md |
| **Tempo** | 3200/4317 | Distributed tracing | [05-tempo.md](./05-tempo.md) |

### Profiling

| Componente | Puerto | Propósito | Documentación |
|------------|--------|-----------|---------------|
| **Pyroscope** | 4040 | Continuous profiling | [06-pyroscope.md](./06-pyroscope.md) |

### Exporters

| Componente | Puerto | Propósito | Documentación |
|------------|--------|-----------|---------------|
| **cAdvisor** | 8080 | Métricas de containers | [07-exporters.md](./07-exporters.md) |
| **Node Exporter** | 9100 | Métricas de hardware | [07-exporters.md](./07-exporters.md) |
| **Postgres Exporter** | 9187 | Métricas de PostgreSQL | [07-exporters.md](./07-exporters.md) |

### Adicionales

| Componente | Puerto | Propósito | Documentación |
|------------|--------|-----------|---------------|
| **Uptime Kuma** | 3001 | Monitoreo de uptime | [08-uptime-kuma.md](./08-uptime-kuma.md) |

### Métricas de Aplicación

| Tipo | Propósito | Documentación |
|------|-----------|---------------|
| **NATS Workers** | Métricas de procesamiento async | [09-metricas-nats.md](./09-metricas-nats.md) |

## Inicio Rápido

### Iniciar Todo el Stack

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra

# Opción 1: Full stack (infra + servicios + observabilidad + workers)
make full

# Opción 2: Solo infra + servicios (sin observabilidad)
make dev

# Opción 3: Infra + servicios + observabilidad (sin workers)
docker compose -f docker-compose.yml -f docker-compose.services.yml -f docker-compose.observability.yml up -d
```

### Verificar Estado

```bash
# Todos los containers
docker ps

# Health checks
curl http://localhost:9090/-/healthy   # Prometheus
curl http://localhost:9093/-/healthy   # Alertmanager
curl http://localhost:3100/ready       # Loki
curl http://localhost:3200/ready       # Tempo
curl http://localhost:3000/api/health  # Grafana
```

### Accesos Principales

| Servicio | URL | Credenciales |
|----------|-----|--------------|
| Grafana | http://localhost:3000 | admin / admin |
| Prometheus | http://localhost:9090 | - |
| Alertmanager | http://localhost:9093 | - |
| Pyroscope | http://localhost:4040 | - |
| Uptime Kuma | http://localhost:3001 | Configurar |

## Dashboards Disponibles

| Dashboard | Contenido |
|-----------|-----------|
| **MTCG Overview** | Vista general del sistema |
| **Catalog Service** | Métricas de catálogo + NATS |
| **Library Service** | Métricas de inventario + NATS |
| **Search Service** | Métricas de búsqueda |
| **OCR Service** | Métricas de OCR + detección |
| **Vector Indexer** | Métricas de embeddings |
| **Logs Overview** | Vista de logs |

## Alertas Configuradas

### Críticas
- `ServiceDown`: Servicio no responde (>1min)
- `PostgresDown`: PostgreSQL no responde (>1min)
- `WorkerDown`: Consumer/relay caído (>2min)

### Warnings
- `HighErrorRate`: Error rate >5% (>5min)
- `HighLatency`: P95 >1s (>5min)
- `PostgresTooManyConnections`: >80 conexiones (>5min)
- `PostgresSlowQueries`: Queries >30s (>2min)

## Flujo de Datos

```
┌────────────────────────────────────────────────────────────────────────┐
│                        FLUJO DE MÉTRICAS                               │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│  ┌─────────┐    /metrics     ┌────────────┐    scrape    ┌─────────┐  │
│  │ Servicio│ ──────────────▶ │ Prometheus │ ◀─────────── │ Config  │  │
│  │  :8000  │                 │   :9090    │              │prom.yml │  │
│  └─────────┘                 └─────┬──────┘              └─────────┘  │
│                                    │                                   │
│                              alerts│                                   │
│                                    ▼                                   │
│                              ┌───────────┐                             │
│                              │Alertmanager│ ──── email ───▶ 📧         │
│                              │   :9093   │                             │
│                              └───────────┘                             │
└────────────────────────────────────────────────────────────────────────┘

┌────────────────────────────────────────────────────────────────────────┐
│                          FLUJO DE LOGS                                 │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│  ┌─────────┐    stdout     ┌───────────┐    push     ┌──────────┐     │
│  │Container│ ────────────▶ │ Promtail  │ ──────────▶ │   Loki   │     │
│  │  logs   │               │  (agent)  │             │  :3100   │     │
│  └─────────┘               └───────────┘             └────┬─────┘     │
│                                                          │            │
│                                                    query │            │
│                                                          ▼            │
│                                                    ┌───────────┐      │
│                                                    │  Grafana  │      │
│                                                    │   :3000   │      │
│                                                    └───────────┘      │
└────────────────────────────────────────────────────────────────────────┘

┌────────────────────────────────────────────────────────────────────────┐
│                         FLUJO DE TRACES                                │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│  ┌─────────┐    OTLP      ┌───────────┐              ┌──────────┐     │
│  │ Servicio│ ───────────▶ │   Tempo   │◀──────────── │ Grafana  │     │
│  │OTel SDK │    :4317     │   :3200   │   query      │  :3000   │     │
│  └─────────┘               └───────────┘              └──────────┘     │
│                                                                        │
└────────────────────────────────────────────────────────────────────────┘
```

## Mantenimiento

### Reiniciar Servicios

```bash
# Solo observabilidad
docker compose -f docker-compose.yml -f docker-compose.observability.yml restart

# Servicio específico
docker compose -f docker-compose.yml -f docker-compose.observability.yml restart prometheus
```

### Ver Logs

```bash
# Todos
docker compose -f docker-compose.yml -f docker-compose.observability.yml logs -f

# Específico
docker logs mtcg-prometheus --tail 100 -f
```

### Limpiar Datos

```bash
# ⚠️ CUIDADO: Borra datos históricos
docker volume rm infra_prometheus-data
docker volume rm infra_loki-data
docker volume rm infra_tempo-data
```

## Troubleshooting General

### Servicios No Arrancan

```bash
# Verificar puertos en uso
netstat -tlnp | grep -E '9090|9093|3000|3100|3200|4040'

# Verificar logs de error
docker compose logs --tail 50
```

### Métricas No Aparecen

1. Verificar que el servicio tiene endpoint `/metrics`
2. Verificar que Prometheus tiene el target configurado
3. Verificar conectividad de red

### Alertas No Funcionan

1. Verificar reglas cargadas: `curl http://localhost:9090/api/v1/rules`
2. Verificar Alertmanager: `curl http://localhost:9093/api/v2/status`
3. Verificar configuración de email

## Archivos de Configuración

```
infra/
├── prometheus/
│   ├── prometheus.yml      # Configuración principal
│   └── alerts.yml          # Reglas de alerting
├── alertmanager/
│   └── alertmanager.yml    # Configuración de notificaciones
├── grafana/
│   └── dashboards/
│       ├── dashboard.yml   # Provisioning config
│       ├── mtcg-overview.json
│       └── json/           # Dashboards por servicio
├── loki/
│   └── loki-config.yml
├── promtail/
│   └── promtail-config.yml
└── docs/
    └── observabilidad/      # Esta documentación
```

## Recursos

- [Prometheus Docs](https://prometheus.io/docs/)
- [Grafana Docs](https://grafana.com/docs/)
- [Loki Docs](https://grafana.com/docs/loki/)
- [Tempo Docs](https://grafana.com/docs/tempo/)
- [Pyroscope Docs](https://pyroscope.io/docs/)
- [OpenTelemetry Docs](https://opentelemetry.io/docs/)
