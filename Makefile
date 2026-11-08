# ============================================================================
# Multi-TCG Docker Compose Makefile
# ============================================================================
# Quick commands for managing the development environment.
#
# Usage:
#   make dev      # Start infra + services (default for development)
#   make e2e      # Start infra + services + workers (for E2E tests)
#   make full     # Start everything (infra + services + workers + monitoring)
#   make down     # Stop all containers
#   make clean    # Stop and remove volumes (DESTRUCTIVE)
#   make logs     # Tail logs from all containers
#   make ps       # Show running containers
# ============================================================================

.PHONY: help dev e2e full demo demo-down down clean logs ps restart rebuild
.PHONY: test-ready test-setup test test-unit test-infra test-infra-down test-integration
.PHONY: backup restore logs-svc
.PHONY: alembic-upgrade alembic-upgrade-test alembic-downgrade alembic-current alembic-history alembic-stamp alembic-revision

# Default target
.DEFAULT_GOAL := help

help: ## Show this help message
	@echo "Multi-TCG Docker Compose Commands:"
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'
	@echo ""
	@echo "Profiles:"
	@echo "  - Base:          postgres, nats, redis (always)"
	@echo "  - services:      HTTP APIs (catalog, library, ingest, search, ocr, vector, bff)"
	@echo "  - workers:       NATS consumers & outbox relays"
	@echo "  - observability: Prometheus, Grafana, Loki"
	@echo ""
	@echo "Database Migrations (Alembic):"
	@echo "  - alembic-upgrade:       Apply migrations to mtcg"
	@echo "  - alembic-upgrade-test:  Apply migrations to mtcg_test"
	@echo "  - alembic-stamp:         Mark DB as current (existing DBs)"
	@echo "  - alembic-revision:      Create new migration (MSG='description')"
	@echo "  - alembic-current:       Show current version"
	@echo "  - alembic-history:       Show migration history"
	@echo ""
	@echo "CI/CD Quick Start:"
	@echo "  - test-ready:            Full setup after 'docker system prune'"

dev: ## Start infrastructure + services (development)
	@echo "Starting development stack (infra + services)..."
	docker compose -f docker-compose.yml -f docker-compose.services.yml up -d
	@echo ""
	@echo "✅ Development stack running!"
	@echo ""
	@echo "Services available:"
	@echo "  - BFF API:      http://localhost:8000"
	@echo "  - Catalog API:  http://localhost:8001"
	@echo "  - Library API:  http://localhost:8002"
	@echo "  - Ingest API:   http://localhost:8003"
	@echo "  - Search API:   http://localhost:8004"
	@echo "  - OCR API:      http://localhost:8005"
	@echo "  - Vector API:   http://localhost:8006"
	@echo "  - PostgreSQL:   localhost:5432"
	@echo "  - NATS:         localhost:4222 (monitoring: http://localhost:8222)"
	@echo "  - Redis:        localhost:6380"
	@echo ""

e2e: ## Start infra + services + workers (E2E testing)
	@echo "Starting E2E stack (infra + services + workers)..."
	docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		up -d
	@echo ""
	@echo "✅ E2E stack running (includes NATS workers)!"
	@echo ""
	@echo "Workers:"
	@echo "  - ingest-outbox-relay"
	@echo "  - catalog-consumer"
	@echo "  - catalog-outbox-relay"
	@echo "  - library-consumer"
	@echo "  - library-outbox-relay"
	@echo ""

full: ## Start everything (infra + services + workers + observability)
	@echo "Starting full stack..."
	docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		-f docker-compose.observability.yml \
		up -d
	@echo ""
	@echo "✅ Full stack running!"
	@echo ""
	@echo "Observability Stack:"
	@echo "  📊 Grafana:        http://localhost:3000 (admin/admin)"
	@echo "  📈 Prometheus:     http://localhost:9090"
	@echo "  📝 Loki:           http://localhost:3110"
	@echo "  🔍 Tempo:          http://localhost:3200"
	@echo "  🚨 Alertmanager:   http://localhost:9093"
	@echo "  🔥 Pyroscope:      http://localhost:4040"
	@echo "  ✅ Uptime Kuma:    http://localhost:3001"
	@echo "  📦 cAdvisor:       http://localhost:8080"
	@echo ""
	@echo "Database Metrics:"
	@echo "  🐘 Postgres Exporter: http://localhost:9187/metrics"
	@echo ""

demo: ## Start demo stack (services + workers, no observability) + warmup
	@echo "Starting demo stack..."
	docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		up -d
	@echo ""
	@echo "⏳ Waiting for services to be ready..."
	@sleep 15
	@echo "⏳ Warming up semantic search model (puede tardar hasta 2 min en primer arranque)..."
	@for i in $$(seq 1 24); do \
		curl -sf -X POST http://localhost:8006/vector/search \
			-H 'Content-Type: application/json' \
			-d '{"query":"warmup","limit":1}' > /dev/null 2>&1 && \
			echo "✅ Semantic search model loaded! (intento $$i)" && break; \
		echo "   ⏳ Vector model cargando... ($$i/24, $$(( i * 5 ))s)"; \
		sleep 5; \
	done || echo "⚠️  Vector service no respondió en 2 min — verificar con: make logs-svc SVC=vector"
	@echo ""
	@echo "✅ Demo stack running!"
	@echo ""
	@echo "📱 Connect phones to the same WiFi as this machine."
	@echo "   API: http://$$(hostname -I | awk '{print $$1}'):8000"
	@echo ""
	@echo "🔑 Demo user: demo2@example.com / Xk9#mP2\$$vL7@nQ"
	@echo ""

demo-down: ## Stop demo stack
	@echo "Stopping demo stack..."
	docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		down

# ============================================================================
# Túnel Cloudflare (test.vitrioltcg.com → BFF local)
# Túnel localmente administrado por CLI — setup único: make tunnel-create
# Usa el binario nativo de cloudflared (descargado a infra/tunnel/bin/).
# ============================================================================

TUNNEL_DIR := tunnel
CF_BIN := $(TUNNEL_DIR)/bin/cloudflared
TUNNEL_NAME := equipo-ejemplo
# cloudflared escribe SIEMPRE en $HOME/.cloudflared/ (login no acepta flags de
# ruta). Apuntamos HOME a un subdirectorio propio y limpio (cfhome/).
CF_HOME := $(CURDIR)/$(TUNNEL_DIR)/cfhome
CF := HOME=$(CF_HOME) $(CF_BIN)

$(CF_BIN):
	@mkdir -p $(TUNNEL_DIR)/bin
	@echo "Descargando cloudflared (~50 MB, una sola vez)..."
	@curl -fsSL -o $(CF_BIN) https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64
	@chmod +x $(CF_BIN)

.PHONY: tunnel-create tunnel-config tunnel-up tunnel-stop tunnel-logs tunnel-cli-upgrade

tunnel-create: $(CF_BIN) ## Setup único: login CF + crear túnel + DNS (requiere abrir link en browser)
	@mkdir -p $(CF_HOME)
	@echo "Setup del túnel (una sola vez)..."
	@echo ""
	@echo "Paso 1/3: login a Cloudflare (abrir el link que imprime y autorizar)"
	@$(CF) tunnel login
	@echo ""
	@echo "Paso 2/3: creando túnel '$(TUNNEL_NAME)'..."
	@$(CF) tunnel create --cred-file $(CURDIR)/$(TUNNEL_DIR)/tunnel-creds.json $(TUNNEL_NAME)
	@echo ""
	@echo "Paso 3/3: creando DNS test.vitrioltcg.com → túnel..."
	@$(CF) tunnel route dns --overwrite-dns $(TUNNEL_NAME) test.vitrioltcg.com
	@echo "Generando config.yml (ingress → nginx:443, como producción)..."
	@$(MAKE) tunnel-config

tunnel-config: ## Regenerar config.yml del túnel (tras cambiar ingress)
	@if [ ! -f $(TUNNEL_DIR)/tunnel-creds.json ]; then echo "❌ Falta tunnel/tunnel-creds.json — corre: make tunnel-create"; exit 1; fi
	@tunnel_id=$$($(CF) tunnel list -o json | python3 -c 'import json,sys; ts=[t for t in json.load(sys.stdin) if t["name"]=="$(TUNNEL_NAME)"]; print(ts[0]["id"])'); \
	printf 'tunnel: %s\ncredentials-file: /etc/cloudflared/tunnel-creds.json\n\n# El túnel entra por nginx (443 del HOST; el conector corre con\n# network_mode: host desde VIT-112, igual que prod systemd → localhost).\n# noTLSVerify: el cert origin es de vitrioltcg.com, no del hostname interno.\ningress:\n  - hostname: test.vitrioltcg.com\n    service: https://127.0.0.1:443\n    originRequest:\n      noTLSVerify: true\n  - service: http_status:404\n' "$$tunnel_id" > $(TUNNEL_DIR)/config.yml
	@echo "✅ tunnel/config.yml regenerado. Reiniciá el contenedor del túnel: make tunnel-up"

tunnel-up: ## Start dev stack + Cloudflare tunnel (test.vitrioltcg.com)
	@if [ ! -f tunnel/config.yml ]; then echo "❌ Falta infra/tunnel/config.yml — corre primero: make tunnel-create"; exit 1; fi
	@echo "Starting dev stack + tunnel..."
	@docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.tunnel.yml \
		up -d
	@# compose no reinicia un contenedor vivo aunque cambie el config montado:
	@# forzar reload del cloudflared para que lea tunnel/config.yml nuevo.
	@docker restart mtcg-cloudflared
	@echo ""
	@echo "✅ Stack + túnel corriendo"
	@echo ""
	@echo "   Público:  https://test.vitrioltcg.com  (apunta a este BFF)"
	@echo "   Local:    http://localhost:8000"
	@echo ""
	@echo "   Verificar: curl https://test.vitrioltcg.com/health"
	@echo "   Logs:      make tunnel-logs"
	@echo ""

tunnel-stop: ## Stop dev stack + tunnel
	@echo "Stopping dev stack + tunnel..."
	@docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.tunnel.yml \
		down
	@echo "✅ Detenidos. test.vitrioltcg.com sigue resolviendo a Cloudflare pero responde error (530) hasta que el túnel vuelva a correr."

tunnel-logs: ## Tail logs del cloudflared
	docker logs -f mtcg-cloudflared --tail=100

# VIT-112: advisory eMudhra, toda instancia de cloudflared debe ser
# >=2026.10.2 (el CLI solo administra el túnel, no sirve tráfico, pero
# también confía en los intermedios comprometidos).
tunnel-cli-upgrade: ## Re-descarga el CLI cloudflared a la última versión
	@rm -f $(CF_BIN)
	@$(MAKE) $(CF_BIN)
	@$(CF_BIN) --version


down: ## Stop all containers
	@echo "Stopping all containers..."
	docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		-f docker-compose.observability.yml \
		down

clean: ## Backup + stop containers and remove volumes (DESTRUCTIVE)
	@echo "⚠️  WARNING: This will delete all data (databases, logs, etc.)"
	@mkdir -p ../backups
	@filename="../backups/mtcg_$$(date +%Y%m%d_%H%M%S).sql"; \
	echo "Creating backup before clean..."; \
	docker exec mtcg-postgres pg_dump -U $${POSTGRES_USER:-mtcg} --no-password mtcg > $$filename 2>/dev/null && \
		echo "✅ Backup saved: $$filename" || \
		echo "⚠️  Could not create backup (DB may not exist yet)";
	@read -p "Are you sure you want to clean? [y/N] " -n 1 -r; \
	echo; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		echo "Cleaning up..."; \
		docker compose \
			-f docker-compose.yml \
			-f docker-compose.services.yml \
			-f docker-compose.workers.yml \
			-f docker-compose.observability.yml \
			down -v; \
		echo "✅ Cleaned up! Backup available in backups/"; \
	else \
		echo "Cancelled."; \
	fi

restart: down dev ## Restart the development stack

rebuild: ## Rebuild all images and restart
	@echo "Rebuilding images..."
	docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		build --no-cache
	$(MAKE) dev

logs: ## Tail logs from all running containers
	docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		-f docker-compose.observability.yml \
		logs -f --tail=100

logs-services: ## Tail logs from services only
	docker compose -f docker-compose.yml -f docker-compose.services.yml logs -f --tail=100

logs-workers: ## Tail logs from workers only
	docker compose -f docker-compose.workers.yml logs -f --tail=100

ps: ## Show running containers
	@docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		-f docker-compose.observability.yml \
		ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}"

health: ## Check health of all services (including workers)
	@echo "Checking service health..."
	@docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		ps --format json | \
		jq -r '.[] | "\(.Name): \(.Health // .Status)"' 2>/dev/null || \
		docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		ps

validate: ## Validate docker-compose configuration
	@echo "Validating configuration..."
	@docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		-f docker-compose.observability.yml \
		config > /dev/null && echo "✅ Configuration valid!"

# Shortcuts for specific services
.PHONY: infra services workers obs

infra: ## Start infrastructure only (postgres, nats, redis)
	docker compose -f docker-compose.yml up -d

services: dev ## Alias for 'dev'

workers: ## Start workers only (requires infra + services)
	docker compose -f docker-compose.workers.yml up -d

obs: ## Start observability stack only
	docker compose -f docker-compose.observability.yml up -d

# ============================================================================
# Testing
# ============================================================================

test-ready: ## Full setup for tests (infra + DBs + migrations) - use after docker system prune
	@echo "🚀 Setting up complete test environment..."
	@echo ""
	@echo "Step 1/5: Starting infrastructure (postgres, nats, redis)..."
	docker compose -f docker-compose.yml up -d
	@echo "✅ Infrastructure started"
	@echo ""
	@echo "Step 2/5: Waiting for PostgreSQL to be ready..."
	@for i in 1 2 3 4 5 6 7 8 9 10; do \
		docker exec mtcg-postgres pg_isready -U $${POSTGRES_USER:-mtcg} >/dev/null 2>&1 && break; \
		echo "  Waiting... ($$i/10)"; \
		sleep 1; \
	done
	@docker exec mtcg-postgres pg_isready -U $${POSTGRES_USER:-mtcg} >/dev/null 2>&1 || { echo "❌ PostgreSQL not ready"; exit 1; }
	@echo "✅ PostgreSQL ready"
	@echo ""
	@echo "Step 3/5: Creating test database..."
	@docker exec mtcg-postgres psql -U $${POSTGRES_USER:-mtcg} \
		-c "CREATE DATABASE mtcg_test;" 2>/dev/null \
		&& echo "✅ mtcg_test created" \
		|| echo "ℹ️  mtcg_test already exists"
	@echo ""
	@echo "Step 4/5: Running migrations on mtcg..."
	@$(MAKE) --no-print-directory alembic-upgrade
	@echo ""
	@echo "Step 5/5: Running migrations on mtcg_test..."
	@$(MAKE) --no-print-directory alembic-upgrade-test
	@echo ""
	@echo "═══════════════════════════════════════════════════════════════"
	@echo "✅ Test environment ready!"
	@echo "═══════════════════════════════════════════════════════════════"
	@echo ""
	@echo "Databases:"
	@echo "  - mtcg      (main DB, schema ready)"
	@echo "  - mtcg_test (test DB, schema ready)"
	@echo ""
	@echo "Next steps:"
	@echo "  - Run tests:        make test"
	@echo "  - Start services:   make dev"
	@echo "  - Full stack:       make full"
	@echo ""

test-setup: ## Create mtcg_test database (idempotent, safe to run multiple times)
	@echo "Setting up test database..."
	@docker exec mtcg-postgres psql -U $${POSTGRES_USER:-mtcg} \
		-c "CREATE DATABASE mtcg_test;" 2>/dev/null \
		&& echo "✅ mtcg_test created" \
		|| echo "ℹ️  mtcg_test already exists"

test: ## Run all tests across all microservices (requires make dev running)
	@echo "Running all tests..."
	@bash -c 'set -a; . .env.test; set +a; \
	failed=0; \
	for svc in ingest catalog library search bff ocr vector rules auth; do \
		echo ""; \
		echo "━━━ $$svc ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"; \
		cd ../microservices/$$svc \
			&& source .venv/bin/activate \
			&& pytest tests/ -m "not integration" -q --tb=__REDACTADO_INTERNAL_API_SECRET__ \
			|| failed=$$((failed + 1)); \
		cd ../../infra; \
	done; \
	echo ""; \
	if [ $$failed -eq 0 ]; then \
		echo "✅ All services passed"; \
	else \
		echo "❌ $$failed service(s) had failures"; \
		exit 1; \
	fi'

test-unit: ## Run only unit tests (no integration, no infra required)
	@echo "Running unit tests only..."
	@bash -c 'set -a; . .env.test; set +a; \
	for svc in ingest catalog library search bff ocr vector rules auth; do \
		echo ""; \
		echo "--- $$svc (unit) ---"; \
		cd ../microservices/$$svc \
			&& source .venv/bin/activate \
			&& pytest tests/ -m "not integration" -q --tb=__REDACTADO_INTERNAL_API_SECRET__; \
		cd ../../infra; \
	done'

test-infra: ## Start isolated test infrastructure (separate NATS for tests)
	@echo "Starting test infrastructure..."
	docker compose -f docker-compose.test.yml up -d
	@echo ""
	@echo "Waiting for test NATS to be ready..."
	@sleep 3
	@echo "✅ Test infrastructure running!"
	@echo ""
	@echo "Test NATS:"
	@echo "  - URL:      __REDACTADO_NATS_USER_PASS__//localhost:4223"
	@echo "  - Monitor:  http://localhost:8223"
	@echo ""
	@echo "Run 'make test-infra-down' to stop."

test-infra-down: ## Stop test infrastructure
	@echo "Stopping test infrastructure..."
	docker compose -f docker-compose.test.yml down -v
	@echo "✅ Test infrastructure stopped."

test-integration: test-infra ## Run integration tests (starts isolated NATS first)
	@echo "Running integration tests with isolated NATS..."
	@bash -c 'set -a; \
	export TEST_NATS_URL="__REDACTADO_NATS_USER_PASS__//localhost:4223"; \
	. .env.test; set +a; \
	failed=0; \
	for svc in ingest catalog library; do \
		echo ""; \
		echo "━━━ $$svc (integration) ━━━━━━━━━━━━━━━━━━━"; \
		cd ../microservices/$$svc \
			&& source .venv/bin/activate \
			&& pytest tests/ -m "integration" -q --tb=__REDACTADO_INTERNAL_API_SECRET__ \
			|| failed=$$((failed + 1)); \
		cd ../../infra; \
	done; \
	echo ""; \
	if [ $$failed -eq 0 ]; then \
		echo "✅ All integration tests passed"; \
	else \
		echo "❌ $$failed service(s) had failures"; \
	fi'

# ============================================================================
# Backup & Restore
# ============================================================================

# BACKUP_DIR: destino de los dumps (default ../backups, relativo a infra/).
# En prod (VM .101) usar:
#   make backup BACKUP_DIR=/srv/vitriol/backups PG_CONTAINER=mtcg-prod-postgres-1
BACKUP_DIR ?= ../backups
POSTGRES_USER ?= mtcg
PG_CONTAINER ?= mtcg-postgres

backup: ## Dump mtcg in custom format (-Fc) to $(BACKUP_DIR); fails hard on error
	@mkdir -p $(BACKUP_DIR)
	@filename="$(BACKUP_DIR)/mtcg_$$(date +%Y%m%d_%H%M%S).dump"; \
	echo "Dumping mtcg database to $$filename (formato custom -Fc)..."; \
	docker exec $(PG_CONTAINER) pg_dump \
		-U $(POSTGRES_USER) \
		--no-password \
		-Fc \
		mtcg > $$filename \
	&& sha256sum "$$filename" > "$$filename.sha256" \
	&& ls -lh $$filename \
	&& echo "✅ Backup saved: $$filename (+ .sha256)" \
	|| { echo "❌ Backup failed"; exit 1; }

backup-verify: ## Verify a dump's integrity with pg_restore --list. Usage: make backup-verify DUMP=<file>
	@if [ -z "$(DUMP)" ]; then echo "Usage: make backup-verify DUMP=<ruta al .dump>"; exit 1; fi; \
	docker run --rm -v "$$(dirname "$(DUMP)")":/backups pgvector/pgvector:pg16 \
		pg_restore --list "/backups/$$(basename "$(DUMP)")" > /dev/null \
	&& echo "✅ Dump íntegro: $(DUMP)" \
	|| { echo "❌ Dump corrupto o ilegible: $(DUMP)"; exit 1; }

restore: ## Restore database from latest backup in backups/ (DESTRUCTIVE)
	@latest=$$(ls -t ../backups/mtcg_*.dump ../backups/mtcg_*.sql 2>/dev/null | head -1); \
	if [ -z "$$latest" ]; then \
		echo "❌ No backups found in backups/"; exit 1; \
	fi; \
	echo "⚠️  Restoring from: $$latest"; \
	read -p "This will overwrite the mtcg database. Continue? [y/N] " -n 1 -r; \
	echo; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		if [[ $$latest == *.dump ]]; then \
			docker run --rm -i -v "$$(dirname $$latest)":/backups \
				pgvector/pgvector:pg16 \
				pg_restore -U $(POSTGRES_USER) -d mtcg --no-owner --exit-on-error \
				"/backups/$$(basename $$latest)"; \
		else \
			docker exec -i $(PG_CONTAINER) psql -U $(POSTGRES_USER) -d mtcg < $$latest; \
		fi \
		&& echo "✅ Restore complete"; \
	else \
		echo "Cancelled."; \
	fi

# ============================================================================
# Logging
# ============================================================================

logs-svc: ## Tail logs for a specific service. Usage: make logs-svc SVC=bff
	@if [ -z "$(SVC)" ]; then echo "Usage: make logs-svc SVC=<service>"; exit 1; fi
	docker logs -f mtcg-$(SVC) --tail=100

# ============================================================================
# Alembic Migrations
# ============================================================================

.PHONY: alembic-upgrade alembic-upgrade-test alembic-downgrade alembic-current alembic-history alembic-stamp alembic-revision

# Use catalog venv for alembic (has all dependencies)
ALEMBIC_VENV = ../microservices/catalog/.venv/bin/activate
ALEMBIC_CD = cd alembic &&

alembic-upgrade: ## Apply all pending migrations to mtcg database
	@echo "Applying migrations to mtcg..."
	@bash -c 'set -a; . .env; set +a; \
	source $(ALEMBIC_VENV) && $(ALEMBIC_CD) DATABASE_URL="postgresql+asyncpg://$${POSTGRES_USER:-mtcg}:$${POSTGRES_PASSWORD:-__REDACTADO_CLAVE_EN_DATABASE_URL__}@localhost:5432/$${POSTGRES_DB:-mtcg}" alembic upgrade head'
	@echo "✅ Migrations applied"

alembic-upgrade-test: ## Apply all pending migrations to mtcg_test database
	@echo "Applying migrations to mtcg_test..."
	@bash -c 'set -a; . .env; set +a; \
	source $(ALEMBIC_VENV) && $(ALEMBIC_CD) DATABASE_URL="postgresql+asyncpg://$${POSTGRES_USER:-mtcg}:$${POSTGRES_PASSWORD:-__REDACTADO_CLAVE_EN_DATABASE_URL__}@localhost:5432/mtcg_test" alembic upgrade head'
	@echo "✅ Test database migrations applied"

alembic-downgrade: ## Rollback last migration
	@echo "Rolling back last migration..."
	@bash -c 'set -a; . .env; set +a; \
	source $(ALEMBIC_VENV) && $(ALEMBIC_CD) DATABASE_URL="postgresql+asyncpg://$${POSTGRES_USER:-mtcg}:$${POSTGRES_PASSWORD:-__REDACTADO_CLAVE_EN_DATABASE_URL__}@localhost:5432/$${POSTGRES_DB:-mtcg}" alembic downgrade -1'

alembic-current: ## Show current migration version
	@bash -c 'set -a; . .env; set +a; \
	source $(ALEMBIC_VENV) && $(ALEMBIC_CD) DATABASE_URL="postgresql+asyncpg://$${POSTGRES_USER:-mtcg}:$${POSTGRES_PASSWORD:-__REDACTADO_CLAVE_EN_DATABASE_URL__}@localhost:5432/$${POSTGRES_DB:-mtcg}" alembic current'

alembic-history: ## Show migration history
	@bash -c 'source $(ALEMBIC_VENV) && $(ALEMBIC_CD) alembic history'

alembic-stamp: ## Mark current DB as up-to-date without running migrations (for existing DBs)
	@echo "Stamping database with current migration version..."
	@bash -c 'set -a; . .env; set +a; \
	source $(ALEMBIC_VENV) && $(ALEMBIC_CD) DATABASE_URL="postgresql+asyncpg://$${POSTGRES_USER:-mtcg}:$${POSTGRES_PASSWORD:-__REDACTADO_CLAVE_EN_DATABASE_URL__}@localhost:5432/$${POSTGRES_DB:-mtcg}" alembic stamp head'
	@echo "✅ Database marked as up-to-date"

alembic-revision: ## Create new migration from model changes. Usage: make alembic-revision MSG="add new column"
	@if [ -z "$(MSG)" ]; then echo "Usage: make alembic-revision MSG=\"description\""; exit 1; fi
	@echo "Creating migration: $(MSG)"
	@bash -c 'set -a; . .env; set +a; \
	source $(ALEMBIC_VENV) && $(ALEMBIC_CD) DATABASE_URL="postgresql+asyncpg://$${POSTGRES_USER:-mtcg}:$${POSTGRES_PASSWORD:-__REDACTADO_CLAVE_EN_DATABASE_URL__}@localhost:5432/$${POSTGRES_DB:-mtcg}" alembic revision --autogenerate -m "$(MSG)"'

# --- Alembic via Docker (sin venv local) ---

ALEMBIC_DOCKER_IMAGE = python:3.12-slim
# Red docker del stack. En la VM de prod el project compose es "infra"
# (labels com.docker.compose.project) → la red real es infra_mtcg-network.
# Sobreescribir con: make alembic-docker-upgrade ALEMBIC_DOCKER_NETWORK=mtcg-network
ALEMBIC_DOCKER_NETWORK ?= infra_mtcg-network
ALEMBIC_DOCKER_CMD = docker run --rm --network $(ALEMBIC_DOCKER_NETWORK)

alembic-docker-upgrade: ## Run alembic upgrade inside a Docker container (no venv needed)
	@echo "Running alembic upgrade via Docker..."
	@bash -c 'set -a; . .env; set +a; \
	$(ALEMBIC_DOCKER_CMD) \
		-e DATABASE_URL="postgresql+asyncpg://$${POSTGRES_USER:-mtcg}:$${POSTGRES_PASSWORD:-__REDACTADO_CLAVE_EN_DATABASE_URL__}@postgres:5432/$${POSTGRES_DB:-mtcg}" \
		-v $$(pwd)/alembic:/app/alembic \
		-v $$(pwd)/../packages/mtcg-common:/app/mtcg-common \
		-v $$(pwd)/../microservices/catalog/src:/app/catalog-src \
		-v $$(pwd)/../microservices/library/src:/app/library-src \
		-v $$(pwd)/../microservices/search/src:/app/search-src \
		-v $$(pwd)/../microservices/ingest/src:/app/ingest-src \
		-v $$(pwd)/../microservices/bff/src:/app/bff-src \
		-v $$(pwd)/../microservices/auth/src:/app/auth-src \
		-v $$(pwd)/../microservices/rules/src:/app/rules-src \
		-v $$(pwd)/../microservices/ocr/src:/app/ocr-src \
		-w /app \
		$(ALEMBIC_DOCKER_IMAGE) \
		bash -c "pip install -q sqlalchemy[asyncio] asyncpg alembic && cd alembic && alembic upgrade head"'
	@echo "✅ Migrations applied via Docker"
