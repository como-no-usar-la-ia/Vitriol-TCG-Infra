# ⚠️ Archivo educativo — no usar en producción

Este repositorio se publica **tal como quedó**, como parte de la colección
[«Cómo NO usar la IA»](https://github.com/como-no-usar-la-ia): un museo de
anti-patrones sobre lo que ocurre cuando un sistema grande queda en manos de
agentes de IA sin los controles adecuados.

- **No lo uses en producción.** Credenciales, hosts y datos personales fueron
  reemplazados por placeholders, así que lo más probable es que no funcione.
- **Sin soporte ni mantenimiento.** Las ramas y el historial se conservan a propósito.
- Licencia: [AGPL-3.0](LICENSE). Las marcas y los materiales de terceros
  pertenecen a sus dueños.

---

# Multi-TCG Infrastructure

Docker Compose multi-file setup for the Multi-TCG platform.

## 📁 File Structure

```
infra/
├── docker-compose.yml                 # Base: postgres, nats, redis, mailpit (always loaded)
├── docker-compose.services.yml        # HTTP APIs (bff, catalog, library, ingest, search, ocr, vector, rules, auth, social, nginx)
├── docker-compose.workers.yml         # NATS consumers & outbox relays
├── docker-compose.observability.yml   # Full observability stack (11 tools)
├── docker-compose.override.yml        # Local overrides (optional)
├── docker-compose.yml.backup          # Backup of original monolithic file
├── Makefile                           # Helper commands
└── .env.example                       # Environment variables template
```

## 🚀 Quick Start

### Using Makefile (Recommended)

```bash
# Development (infra + services) - DEFAULT
make dev

# E2E Testing (infra + services + workers)
make e2e

# Full Stack (everything including monitoring)
make full

# Stop all
make down

# View logs
make logs

# Check status
make ps
```

## 📦 Components

### Base Infrastructure (docker-compose.yml)
| Service | Port | Description |
|---------|------|-------------|
| postgres | 5432 | PostgreSQL 16 with pgvector |
| nats | 4222, 8222 | NATS JetStream |
| redis | 6380 | Redis (rate limiting) |
| mailpit | 1025, 8025 | SMTP test server (1025) + Web UI (8025) |
| nats-setup | - | One-shot JetStream provisioning (contenedor efímero) |

### HTTP Services (docker-compose.services.yml)
| Service | Port | Description |
|---------|------|-------------|
| bff | 8000 | API Gateway |
| catalog | 8001 | Card catalog |
| library | 8002 | User inventory |
| ingest | 8003 | Card ingestion |
| search | 8004 | Search service |
| ocr | 8005 | Card image OCR |
| vector | 8006 | Semantic search (embeddings) |
| rules | 8007 | Card rules engine |
| auth | 8008 | Authentication service |
| social | 8009 | Social service |
| nginx | 80, 443 | Reverse proxy (el 8080 es interno, NO se publica al host) |

### Workers (docker-compose.workers.yml)
Required for E2E tests. Not needed for basic development.

| Worker | Function |
|--------|----------|
| ingest-outbox-relay | Publishes ingest events to NATS |
| catalog-consumer | Processes ingest events |
| catalog-outbox-relay | Publishes catalog events |
| library-consumer | Processes catalog events |
| library-outbox-relay | Publishes library events |
| social-outbox-relay | Publishes social events |
| social-user-profile-consumer | Processes user profile events |
| auth-outbox-relay | Publishes auth events |
| vector-consumer | Processes vector indexing events (embeddings) |

### Túnel Cloudflare en la notebook (docker-compose.tunnel.yml)

Expone el BFF local como `https://test.vitrioltcg.com` sin depender del homelab
(hoy el despliegue completo vive en VM Vitriol y su túnel sirve el apex
`vitrioltcg.com`). Es un **segundo túnel** independiente: el apex sigue al
homelab cuando está encendido, `test.` apunta a esta máquina.

**Setup único (todo por CLI, sin dashboard):**

```bash
make tunnel-create
```

Hace tres cosas (cada una pide confirmación; la primera abre un link de login
de Cloudflare en el browser):

1. `cloudflared tunnel login` — autoriza tu cuenta y guarda `cert.pem`.
2. `cloudflared tunnel create` — crea el túnel `equipo-ejemplo` y su
   credencial (`infra/tunnel/tunnel-creds.json`).
3. `cloudflared tunnel route dns` — crea el CNAME `test.vitrioltcg.com` en
   Cloudflare, y genera `infra/tunnel/config.yml` con el ingress
   `test.vitrioltcg.com → http://bff:8000`.

Nota: si ya habías creado un túnel desde el dashboard (p.ej. `host-ejemplo`),
este no lo toca: usa el nombre `equipo-ejemplo`, independiente.

**Uso diario:**

```bash
make tunnel-up    # stack dev + túnel → https://test.vitrioltcg.com
make tunnel-logs  # logs del cloudflared
make tunnel-stop  # baja ambos
```

Verificar: `curl https://test.vitrioltcg.com/health` (debe responder el BFF
local). La app mobile apunta con
`--dart-define=API_BASE_URL=https://test.vitrioltcg.com/api/v1`.

Notas:
- `infra/tunnel/` contiene credenciales del túnel: **no commitear**
  (idealmente agregalo al `.gitignore`).
- Sin `infra/tunnel/config.yml`, `make tunnel-up` falla con mensaje claro.
- El túnel sólo necesita salida a internet; el homelab puede seguir apagado.
- El overlay también setea CORS del BFF para `https://test.vitrioltcg.com`
  y `AUTH_FRONTEND_BASE_URL` de los emails de verify/reset.

### Observability Stack (docker-compose.observability.yml)
Full monitoring, logging, tracing, and profiling suite. See [OBSERVABILITY.md](./OBSERVABILITY.md) for detailed usage.

| Service | Port | Description |
|---------|------|-------------|
| **Grafana** | 3000 | Visualization dashboard (admin/admin) |
| **Prometheus** | 9090 | Metrics collection & alerting |
| **Loki** | 3110, 9096 | Log aggregation |
| **Tempo** ⭐ | 3200, 4317-4318, 9411, 14268 | Distributed tracing (OTLP, Zipkin, Jaeger ingest) |
| **Alertmanager** | 9093 | Alert routing & notifications |
| **Postgres Exporter** | 9187 | PostgreSQL metrics |
| **Pyroscope** | 4040 | Continuous profiling (CPU/memory) |
| **Uptime Kuma** | 3001 | Uptime monitoring & status page |
| **cAdvisor** | 8080 | Container metrics |
| **Node Exporter** | 9100 | Host system metrics |
| **Promtail** | - | Log shipper (Loki) |

**Quick Access:**
```bash
# Grafana (unified dashboards)
open http://localhost:3000

# Prometheus (metrics & alerts)
open http://localhost:9090

# Tempo (distributed tracing) - CRITICAL for debugging
open http://localhost:3200

# Alertmanager (alert management)
open http://localhost:9093

# Pyroscope (CPU/memory profiling)
open http://localhost:4040

# Uptime Kuma (uptime monitoring)
open http://localhost:3001
```

## 🏭 Producción (VM .101, proyecto `mtcg-prod`)

El stack de prod corre desde `/srv/vitriol` con la **cadena de 6 composes**
(base + services + workers + observability + deploy + observability.deploy).
El comando canónico vive en el header de [`docker-compose.deploy.yml`](./docker-compose.deploy.yml). Reglas:

- **Lista de servicios EXPLÍCITA** (comando canónico en el header de
  [`docker-compose.deploy.yml`](./docker-compose.deploy.yml)): evita arrastrar
  servicios no deseados al up.
- **`--profile ingress --profile social`** (VIT-82): nginx + API social y sus
  2 workers. Sin `--profile social`, social y sus workers quedan fuera.
- nginx ordena tras social con dependencia **opcional**
  (`required: false`, VIT-82): si social no participa del up, nginx arranca
  igual. El `docker-compose.cutover-override.yml` de la VM quedó obsoleto.
- Siempre `COMPOSE_PROJECT_NAME=mtcg-prod` y `--env-file .env.prod`.
- Los archivos llegan a la VM con el job `sync:deploy-files` (merge a master;
  excluye `*.override.yml` y `.env*`).

### 🔐 Política de secretos (VIT-87)

- **Largos mínimos en prod**: `NATS_PASSWORD`, `REDIS_PASSWORD` y
  `INTERNAL_API_SECRET` ≥ 32 chars (el validador de `social_service/config.py`
  ya lo exige para sus entrypoints). Recomendado: **48 chars alfanuméricos** —
  A-Za-z0-9 entra en las URLs `__REDACTADO_NATS_USER_PASS__//user:pass@` y `redis://:pass@` sin
  escapar nada.
- **Rotación**: (1) rotar solo DESPUÉS de que ningún log de arranque imprima
  credenciales (redacteo previo), (2) backup de `.env.prod` con `cp -p` +
  `chmod 600`, (3) un solo `up -d --no-deps --force-recreate` con la lista
  completa de consumidores para que no convivan valores viejos y nuevos,
  (4) verificar: health 200 de las APIs + workers healthy + `grep` del valor
  nuevo en logs = 0.
- **Consumidores por secreto** (mapa del recreate):
  - `NATS_PASSWORD`: nats + bff, catalog, library, ingest, vector (NATS_URL) +
    los 9 workers (anchor `x-db-nats-env` de workers.yml).
  - `REDIS_PASSWORD`: redis + bff (`BFF_RATE_LIMIT_REDIS_URL`) + rules
    (`RULES_REDIS_URL`).
  - `INTERNAL_API_SECRET`: bff, catalog, library, ingest, search, social +
    social-outbox-relay y social-user-profile-consumer (workers.yml).
- **Nunca imprimir valores**: en evidencias/reportes solo `len` + primeros 8
  chars del sha256. El healthcheck de redis lleva la password por
  `environment` + `$$REDIS_PASSWORD` en runtime (NO interpolación inline: esa
  forma la embebe en `docker inspect` Config.Healthcheck.Test).
- Los backups de `.env.prod` en la VM conservan secretos viejos: mantenerlos
  en 600 y purgar los que ya no sirvan para rollback.

## 🎯 Use Cases

```bash
# Daily development: Only HTTP APIs
make dev

# E2E testing: Add workers
make e2e

# Performance debugging: Add monitoring
make full
```

## 🔧 Development Workflow

### Hot-Reload (Code Changes Without Rebuilding)

All microservices have **volume mounts** configured in `docker-compose.services.yml` for instant code updates:

```yaml
volumes:
  # Source code mounted as volumes (not COPY in Dockerfile)
  - ../microservices/bff/src/bff_service:/app/bff_service
  - ../packages/mtcg-common/src/mtcg_common:/app/mtcg_common
  - ../packages/events/src/mtcg_events:/app/mtcg_events
  - ../packages/mtcg-nats-common/src/mtcg_nats_common:/app/mtcg_nats_common
```

**Services with Auto-Reload:**
- ✅ **BFF** (`--reload` flag enabled): Changes trigger automatic reload via Uvicorn WatchFiles
- ⚠️ **Other services**: Code changes reflect immediately but require manual restart

```bash
# BFF auto-reloads on file changes (no action needed)
# Watch logs to see: "WARNING: WatchFiles detected changes..."

# Other services: restart to apply changes
docker compose -f docker-compose.yml -f docker-compose.services.yml restart catalog
docker compose -f docker-compose.yml -f docker-compose.services.yml restart library
```

### Test Credentials

**Default test user** (auto-provisioned in BFF):
- Email: `test@example.com`
- Password: `__REDACTADO_PASSWORD__`
- Tenant: `default`

Use for API testing and frontend development.

### Making Code Changes

1. **Edit code** in your IDE (host filesystem)
2. **BFF service**: Reloads automatically (watch logs)
3. **Other services**: Restart the specific service
4. **No rebuild needed** - Docker images only built once

```bash
# Example: Edit library service code
vim ../microservices/library/src/library_service/api/routes/items.py

# Apply changes (library doesn't have auto-reload yet)
docker compose -f docker-compose.yml -f docker-compose.services.yml restart library

# Check logs
docker logs mtcg-library -f
```

## 📊 Monitoring & Observability

### Basic Monitoring
```bash
# Health checks
make health

# Logs
make logs
make logs-services  # Services only
make logs-workers   # Workers only

# NATS Monitoring UI
open http://localhost:8222
```

### Full Observability Stack
Start with `make full` to enable:
- **Metrics**: Prometheus + Grafana + exporters
- **Logs**: Loki + Promtail + Grafana
- **Traces**: Tempo + Grafana (correlate with logs/metrics)
- **Profiling**: Pyroscope (CPU/memory flame graphs)
- **Alerts**: Alertmanager (Slack/email notifications)
- **Uptime**: Uptime Kuma (status page)

📖 **Full guide**: [OBSERVABILITY.md](./OBSERVABILITY.md)

## 🧪 Testing

### Quick Test Setup

After a clean rebuild (`docker system prune -a --volumes`), use the unified setup command:

```bash
# Setup everything needed for tests (infra + DBs + migrations)
make test-ready

# Run all tests
make test
```

### Test Commands

| Command | Description |
|---------|-------------|
| `make test-ready` | Full setup: infra + databases + migrations |
| `make test` | Run all 1271 tests across all services |
| `make test-unit` | Run only unit tests (no infra needed) |
| `make test-integration` | Run integration tests (starts isolated NATS) |

### Test Database

Tests use a separate database (`mtcg_test`) to avoid affecting development data.

- **Schema**: Managed by Alembic migrations (not auto-created by tests)
- **Setup**: `make test-ready` creates DB and applies migrations
- **Isolation**: Each test cleans up its own data

### E2E Tests

E2E tests require full infrastructure with workers and are skipped by default:

```bash
# Enable E2E tests (requires workers + catalog data)
E2E_TESTS_ENABLED=1 make test
```

### Database Migrations

```bash
make alembic-current      # Show current migration version
make alembic-upgrade      # Apply migrations to mtcg
make alembic-upgrade-test # Apply migrations to mtcg_test
make alembic-history      # Show migration history
```

## 📚 Documentation

- **Quick Start**: This file (you are here)
- **Observability Guide**: [OBSERVABILITY.md](./OBSERVABILITY.md) - Complete guide for monitoring, tracing, profiling
- **Reorganization Details**: [REORGANIZATION.md](./REORGANIZATION.md) - Why multi-file structure
