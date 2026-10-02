# .claude/architecture.md — repo infra/

# Mapa de abstracciones y anti-patrones del repo infra.
# El agente lee esto ANTES de crear código nuevo para evitar duplicación.
# Generado por discover-project (VIT-28 / K3a) — 2026-09-29. Punto de partida:
# el board conoce el codebase mejor — corregir y completar.

## Qué es este repo

Plataforma de ejecución del proyecto: orquestación Docker Compose (39
contenedores en 6 stacks), migraciones Alembic unificadas (única fuente de
verdad del schema DB), stack completo de observabilidad, aprovisionamiento de
streams NATS y túnel Cloudflare. NO contiene código de negocio: los
microservicios y packages viven en otros repos hermanos.

## Patrones base (reutilizar, no reinventar)

| Patrón | Ubicación | Cuándo usar |
|--------|-----------|-------------|
| Overlay compose encadenado | `Makefile` (todos los targets) | Los stacks se componen con `-f` múltiples: base + services + workers + observability. NUNCA duplicar servicios entre overlays: cada servicio se define UNA vez y los overlays agregan/overridean |
| Servicio one-shot de provisioning | `docker-compose.yml:101-116` (`nats-setup`, `restart: "no"`) | Toda inicialización idempotente de infra (streams, seeds) va como contenedor efímero con health gate, no como script manual |
| Alembic unificado multi-repo | `alembic/env.py:31-34` | Cualquier tabla nueva de cualquier microservicio se migra DESDE ACÁ (env importa models de los 9 servicios). Nunca crear otro stack de migraciones |
| Health gate post-provisioning | `nats/setup-streams.sh:100-115` | Después de crear recursos, verificar con `nats stream info` y exit 1 si falta alguno |
| Warmup con retry antes de declarar listo | `Makefile:108-126` (`demo`: vector model warmup) | Servicios con carga pesada al arranque: poll con curl hasta N intentos antes de seguir |
| Backup antes de operación destructiva | `Makefile:230-251` (`clean` hace pg_dump previo) | Antes de `down -v` o cualquier purge: dump automático a `../backups/` |
| Sync del kit agencial | `scripts/sync-agential-kit.py` | Despliegue idempotente de hooks+skills del umbrella a cada repo (fuente única en `<raíz>/.claude/`) |

## Estructura de módulos

```
infra/
├── docker-compose.yml                 # Base: nats :4222/:8222, postgres(pgvector) :5432, redis :6380, nats-setup, mailpit :1025/:8025
├── docker-compose.services.yml        # 10 APIs (bff→social :8000-:8009) + nginx :80/:443
├── docker-compose.workers.yml         # 9 workers: consumers + outbox relays (sin puertos expuestos)
├── docker-compose.observability.yml   # 11 servicios: prometheus, grafana, loki, promtail, tempo, alertmanager, cadvisor, node-exporter, postgres-exporter, pyroscope, uptime-kuma
├── docker-compose.test.yml            # NATS aislado para tests :4223/:8223 + su nats-setup
├── docker-compose.deploy.yml          # Overrides de deploy: imágenes ${SVC}_IMAGE del registry
├── docker-compose.tunnel.yml          # cloudflared (test.vitrioltcg.com → nginx:443)
├── docker-compose.override.yml        # Overrides locales del usuario (no commitear cambios)
├── alembic/                           # Migraciones (20 versiones, head: e2f3a4b5c6d7)
│   ├── alembic.ini                    # script_location = . (:15)
│   ├── env.py                         # Importa models de los 9 microservices (:31-34)
│   └── versions/                      # Única fuente de verdad del schema
├── nats/setup-streams.sh              # Crea S_CMD/S_EVT/S_SYS/S_DLQ + verificación (health gate)
├── prometheus/                        # prometheus.yml + alerts.yml (bind-mounted, ver anti-patrones)
├── grafana/                           # datasources/ + dashboards/ (provisioning automático)
├── loki/ promtail/ tempo/ alertmanager/ postgres-exporter/   # configs por servicio
├── nginx/                             # nginx.conf + ssl/ (origin cert — SECRETO)
├── tunnel/                            # cloudflared bin + config.yml + credenciales (SECRETO)
├── scripts/                           # reset_password.py, sync-agential-kit.py
├── docs/                              # observabilidad/ (9 docs), CLOUDFLARE_TUNNEL.md
├── Makefile                           # ~40 targets (ver abajo)
├── .env / .env.test                   # SECRETS: nunca commitear (solo .env.example)
└── .gitlab-ci.yml                     # Include de ci-templates/templates/infra.yml (:1-5)
```

## Mapa de stacks compose

| Stack | Archivo | Contenedores | Puertos host |
|-------|---------|--------------|--------------|
| Base | `docker-compose.yml` | 5 (nats, postgres, redis, nats-setup, mailpit) | 4222/8222, 5432, 6380→6379, 1025/8025 |
| Services | `docker-compose.services.yml` | 11 (bff:22, catalog:103, library:171, ingest:245, search:310, ocr:357, vector:398, rules:461, auth:507, social:564, nginx:607) | 8000-8009, 80/443 |
| Workers | `docker-compose.workers.yml` | 9 (ingest-outbox:41, catalog-consumer:62, catalog-outbox:85, library-consumer:106, library-outbox:129, social-outbox:150, social-user-profile-consumer:167, auth-outbox:184, vector-consumer:201) | — |
| Observability | `docker-compose.observability.yml` | 11 (prometheus:16, grafana:50, loki:83, promtail:106, cadvisor:126, node-exporter:153, tempo:179, alertmanager:206, postgres-exporter:229, pyroscope:255, uptime-kuma:277) | 9090, 3000, 3100/9096, 8080, 9100, 3200/4317/4318/9411/14268, 9093, 9187, 4040, 3001 |
| Test | `docker-compose.test.yml` | 2 (nats-test:11, nats-test-setup:35) | 4223→4222, 8223→8222 |
| Tunnel | `docker-compose.tunnel.yml` | 1 (cloudflared:21) | — |
| Deploy | `docker-compose.deploy.yml` | overrides de imagen por ${SVC}_IMAGE (bff:26 ... auth:100) | — |

## Mapa Makefile (targets por dominio)

| Dominio | Targets | Notas |
|---------|---------|-------|
| Stack | `dev`:46, `e2e`:65, `full`:83, `demo`:108, `down`:221, `restart`:253, `rebuild`:255, `infra`:312, `workers`:317, `obs`:320 | El usuario los ejecuta; agentes solo los sugieren |
| Túnel | `tunnel-create`:166, `tunnel-config`:181, `tunnel-up`:187, `tunnel-stop`:208, `tunnel-logs`:217 | cloudflared con HOME aislado en `tunnel/cfhome/` (Makefile:155) |
| Diagnóstico | `logs`:264, `logs-services`:272, `logs-workers`:275, `ps`:278, `health`:286, `validate`:300, `logs-svc`:487 | Read-only: agentes pueden pedirlos |
| Tests | `test-ready`:327, `test-setup`:369, `test`:376, `test-unit`:397, `test-infra`:409, `test-infra-down`:423, `test-integration`:428 | Orquestan pytest de `../microservices/{ingest,catalog,library,search,bff,ocr,vector,rules,auth}` |
| Alembic | `alembic-upgrade`:501, `alembic-upgrade-test`:507, `alembic-downgrade`:513, `alembic-current`:518, `alembic-history`:522, `alembic-stamp`:525, `alembic-revision`:531, `alembic-docker-upgrade`:542 | Generar OK; aplicar SOLO con permiso del board. Venv prestado de catalog (Makefile:498) |
| Backup | `backup`:454, `restore`:466, `clean`:230 | restore y clean son DESTRUCTIVOS (piden confirmación) |

## Alembic — reglas de oro

- `alembic/env.py` agrega al `sys.path` el `src/` de los 9 microservicios
  (env.py:31-34): una migración nueva puede importar models de cualquier
  servicio. NO copiar models a este repo.
- Usar el venv de catalog: `source ../microservices/catalog/.venv/bin/activate`
  (Makefile:498). Este repo solo declara `alembic/sqlalchemy/asyncpg` en
  requirements.txt (dependencias mínimas del CI).
- Naming de versiones: `%(year)d%(month).2d%(day).2d_%(hour).2d%(minute).2d_%(rev)s_%(slug)s`
  (alembic.ini:21).
- DBs: `mtcg` (dev/prod) y `mtcg_test` — los targets ya arman el
  DATABASE_URL; no hardcodear passwords en nuevos targets, usar
  `${POSTGRES_USER:-mtcg}` como el resto.

## Contratos

- Este repo NO produce ni consume eventos NATS (verificado: 0 hits de
  `mtcg_events`/`BaseConsumer`/`publish` en los `*.py` del repo).
- SÍ aprovisiona la topología JetStream que otros usan: `S_CMD` (cmd.>,
  workqueue, max-age 24h), `S_EVT` (evt.>, limits, 1GB/168h), `S_SYS`
  (sys.>, 500MB/168h), `S_DLQ` (dlq.>, 720h) — `nats/setup-streams.sh:14-97`,
  montado por el one-shot `nats-setup` (docker-compose.yml:101-116).
- CI: `.gitlab-ci.yml:1-5` incluye `templates/infra.yml` del repo
  `ci-templates` (validate → migrate:dev/migrate:prod → sync:deploy-files).
  Cambiar variables de ese template es cambio de contrato del CI: correr
  contract-check y coordinar con el repo ci-templates.

## Anti-patrones

- NO ejecutar `docker compose up/down/clean` ni `make alembic-upgrade*` sin
  permiso explícito del usuario (Docker y DB corren en su notebook — CLAUDE.md).
- NO commitear secretos: `.env`, `.env.test`, `tunnel/tunnel-creds.json`,
  `tunnel/cfhome/**`, `nginx/ssl/*`. Solo `.env.example`.
- NO editar `prometheus/alerts.yml` con Edit tool (cambia el inode y rompe el
  bind-mount → Prometheus no ve cambios): usar sed/reemplazo completo +
  `docker compose restart prometheus` (lección heredada del manifest raíz).
- NO agregar un servicio a más de un overlay compose: si dos stacks lo
  necesitan, va en el archivo de menor nivel o en un overlay nuevo.
- NO tocar `docker-compose.yml.backup` (residual de 636 líneas, no referenciado
  por el Makefile) ni `nohup.out` — candidatos a limpieza, decisión del board.
- NO crear scripts de provisioning ad-hoc: extender `nats/setup-streams.sh` o
  el patrón one-shot container con health gate.
- NO hardcodear IPs/hosts de deploy en compose: van por variables de grupo de
  GitLab (DEPLOY_HOST, REGISTRY) en los templates de ci-templates.

## Anti-patrones de testing

Los targets `make test*` corren tests de OTROS repos: acá solo se orquesta.

- NO mockear database/event_bus/internal_services/repositories (mock_policy:
  restrict, heredado del manifest raíz).
- Integration tests requieren el NATS aislado :4223 (`make test-infra`);
  tras un `docker system prune`, limpiar `mtcg-nats-test*` antes de re-crear.
- `make test` requiere el stack `make dev` corriendo; `make test-unit` no.
