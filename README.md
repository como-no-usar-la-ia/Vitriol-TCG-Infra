# MTCG - Multi-TCG Card Collection Management

Sistema de gestión de colecciones de cartas para múltiples Trading Card Games (Magic: The Gathering, Pokémon, Yu-Gi-Oh!, etc.).

## Estado Actual

| Componente | Estado | Ubicación |
|------------|--------|-----------|
| Infraestructura Base | ✅ Completo | `docker-compose.yml` |
| Observabilidad | ✅ Completo | `prometheus/`, `loki/`, `grafana/` |
| Esquemas de Eventos | ✅ Completo | `packages/events/` |
| Microservicios | ✅ 5/5 completados | `microservices/` |

## Observabilidad (NUEVO - 2026-02-06)

| Servicio | Puerto | Descripción | Acceso |
|----------|--------|-------------|--------|
| **Prometheus** | 9090 | Métricas | http://localhost:9090 |
| **Loki** | 3100 | Logs centralizados | http://localhost:3100 |
| **Grafana** | 3000 | Dashboards | http://localhost:3000 (admin/admin) |
| **cAdvisor** | 8080 | Métricas contenedores | http://localhost:8080 |
| **Node Exporter** | 9100 | Métricas hardware | http://localhost:9100/metrics |

Documentación completa: [docs/observabilidad.md](../docs/observabilidad.md)

## Documentación

| Documento | Descripción |
|-----------|-------------|
| [01_ARQUITECTURA.md](docs/01_ARQUITECTURA.md) | Visión general y arquitectura del sistema |
| [02_INFRAESTRUCTURA.md](docs/02_INFRAESTRUCTURA.md) | Guía detallada de la infraestructura Docker |
| [03_EVENTOS.md](docs/03_EVENTOS.md) | Sistema de eventos y uso del paquete `mtcg-events` |
| [04_GUIA_RAPIDA.md](docs/04_GUIA_RAPIDA.md) | Inicio rápido y comandos útiles |
| [05_ESQUEMA_BD.md](docs/05_ESQUEMA_BD.md) | Diagrama y descripción de tablas |

## Inicio Rápido

### 1. Levantar Infraestructura

```bash
cd /home/desarrollador/mtcg-infra
docker compose up -d
docker compose ps
```

### 2. Instalar Paquete de Eventos

```bash
cd /home/desarrollador/mtcg-events
python3 -m venv .venv
source .venv/bin/activate
pip install -e ".[dev]"
```

### 3. Verificar

```bash
# PostgreSQL
docker exec mtcg-postgres psql -U mtcg -d mtcg -c "SELECT * FROM game;"

# NATS
curl -s http://localhost:8222/jsz | head -5

# Eventos Python
python -c "from mtcg_events import EventEnvelope; print('OK')"
```

## Componentes

### Infraestructura

| Servicio | Puerto | Propósito |
|----------|--------|-----------|
| **NATS JetStream** | 4222, 8222 | Mensajería event-driven |
| **PostgreSQL + pgvector** | 5432 | Base de datos con búsqueda vectorial |
| **Prometheus** | 9090 | Métricas y alertas |
| **Loki** | 3100 | Logs centralizados |
| **Grafana** | 3000 | Visualización y dashboards |
| **cAdvisor** | 8080 | Métricas de contenedores |
| **Node Exporter** | 9100 | Métricas de hardware |

### NATS Streams

| Stream | Subjects | Retención |
|--------|----------|-----------|
| `S_CMD` | `cmd.>` | WorkQueue, 24h |
| `S_EVT` | `evt.>` | 7 días |
| `S_SYS` | `sys.>` | 7 días |
| `S_DLQ` | `dlq.>` | 30 días |

### Base de Datos

- **18 tablas** configuradas
- **pgvector** para búsqueda semántica
- **MTG** con 7 formatos precargados

## Conexiones

```bash
# PostgreSQL
postgresql://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg

# NATS
__REDACTADO_NATS_USER_PASS__//localhost:4222

# NATS Monitoring
http://localhost:8222
```

## Comandos Útiles

```bash
# Estado
docker compose ps

# Logs
docker compose logs -f prometheus
docker compose logs -f grafana

# Reset completo
docker compose down -v && docker compose up -d

# Solo observabilidad
docker compose up -d prometheus loki promtail grafana cadvisor node-exporter

# Ver métricas de un servicio
curl http://localhost:8002/metrics  # Library
curl http://localhost:8001/metrics  # Catalog
curl http://localhost:8000/metrics  # BFF

# Conectar a PostgreSQL
docker exec -it mtcg-postgres psql -U mtcg -d mtcg

# Ver targets de Prometheus
curl http://localhost:9090/api/v1/targets
```

## Estructura de Directorios

```
/home/desarrollador/
├── mtcg-infra/              # Este repositorio
│   ├── docker-compose.yml   # Servicios Docker
│   ├── docs/                # Documentación
│   ├── nats/                # Scripts de configuración NATS
│   └── postgres/init/       # Scripts SQL de inicialización
│
└── mtcg-events/             # Paquete Python de eventos
    ├── src/mtcg_events/     # Código fuente
    └── tests/               # Tests unitarios
```

## Roadmap

1. **Fase 0** (actual): Infraestructura y esquemas ✅
2. **Fase 1**: Importar catálogo de Scryfall
3. **Fase 2**: Ingest Service + Catalog Service
4. **Fase 3**: Library Service + Search
5. **Fase 4**: Deckbuilder con IA
