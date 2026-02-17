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
	@echo "  📝 Loki:           http://localhost:3100"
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
	@sleep 8
	@echo "⏳ Warming up semantic search model (this takes ~30s on first run)..."
	@curl -sf -X POST http://localhost:8006/vector/search \
		-H 'Content-Type: application/json' \
		-d '{"query":"warmup","limit":1}' > /dev/null 2>&1 && \
		echo "✅ Semantic search model loaded!" || \
		echo "⚠️  Vector service not ready yet — model will load on first search"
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

down: ## Stop all containers
	@echo "Stopping all containers..."
	docker compose \
		-f docker-compose.yml \
		-f docker-compose.services.yml \
		-f docker-compose.workers.yml \
		-f docker-compose.observability.yml \
		down

clean: ## Stop containers and remove volumes (DESTRUCTIVE)
	@echo "⚠️  WARNING: This will delete all data (databases, logs, etc.)"
	@read -p "Are you sure? [y/N] " -n 1 -r; \
	echo; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		echo "Cleaning up..."; \
		docker compose \
			-f docker-compose.yml \
			-f docker-compose.services.yml \
			-f docker-compose.workers.yml \
			-f docker-compose.observability.yml \
			down -v; \
		echo "✅ Cleaned up!"; \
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

health: ## Check health of all services
	@echo "Checking service health..."
	@docker compose -f docker-compose.yml -f docker-compose.services.yml ps --format json | \
		jq -r '.[] | "\(.Name): \(.Health)"' 2>/dev/null || \
		docker compose -f docker-compose.yml -f docker-compose.services.yml ps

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
