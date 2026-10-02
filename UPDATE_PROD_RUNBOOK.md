# UPDATE_PROD_RUNBOOK.md — Actualización controlada de producción (192.0.2.22)

> Issue VIT-59. Estado relevado el 2026-10-02 por SSH read-only desde el contenedor Hermes
> (deploy key `DEPLOY_SSH_KEY` del grupo `vitriol-tcg`, usuario `vitriol@192.0.2.22`).
> Todo lo marcado `[VERIFICADO]` se observó en la VM ese día.

## 0. Contexto y alcance

| | |
|---|---|
| Host prod | `vitriol@192.0.2.22` (VM `host-ejemplo`, Ubuntu, docker group, sin sudo para daemon) |
| Stack vivo | 30 contenedores `mtcg-*`, desplegados con `docker compose` desde **`/home/desarrollador/infra`** (labels `com.docker.compose.project.working_dir`) `[VERIFICADO]`, NO desde `/srv/vitriol` (dir de deploy abandonado, sin backups) |
| Compose project | `infra` → red docker `infra_mtcg-network` `[VERIFICADO]` |
| Checkouts en VM | 14 repos git bajo `~/infra`, `~/packages/*` (4), `~/microservices/*` (9) — todos con `origin` apuntando a **192.0.2.16** (subred muerta desde 2026-09) `[VERIFICADO]` |
| DB | PostgreSQL 16 (pgvector), DB `mtcg`, **647 MB**, alembic en **a9b8c7d6e5f4** (HNSW index), faltan 5 migraciones hasta head `e2f3a4b5c6d7` `[VERIFICADO]` |
| Backups | **NINGUNO**: sin cron, sin dumps, `/srv/vitriol/backups` no existe `[VERIFICADO]` |
| Registry | `192.0.2.23:5005` accesible pero **VACÍO** (`/v2/_catalog` → `{"repositories":[]}`) `[VERIFICADO]` |
| insecure-registries | daemon docker de .101 configurado con `192.0.2.16:5005` (subred vieja) `[VERIFICADO]` |
| Disco | 47 GB libres en `/` (50%) `[VERIFICADO]` |

Las 5 migraciones pendientes (todas con `downgrade()` implementado):

| # | rev | qué hace | riesgo |
|---|---|---|---|
| 1 | `b1c2d3e4f5a6` | CREATE TABLE `auth_one_time_token` + 2 índices | bajo (tabla nueva, vacía) |
| 2 | `c3d4e5f6a7b8` | CREATE 3 tablas social + índices | bajo (tablas nuevas) |
| 3 | `d4e5f6a7b8c9` | ADD COLUMN `deck.is_visible`, `library_item.is_for_sale` (bool NOT NULL default false) | bajo: ADD COLUMN con default atómico en PG16; reescritura solo si `library_item` es enorme (ver tamaño pre-flight) |
| 4 | `e1f2a3b4c5d6` | reconstruye CHECK constraint de `social_friendship` (drop+create, comparación uuid nativa) | medio: requiere tabla social existente (la crea el paso 2); VALIDATE al crear |
| 5 | `e2f3a4b5c6d7` | DROP COLUMN `social_invite_code.is_active` | bajo (columna muerta; los datos se pierden, backup previo obligatorio) |

## PRE-FLIGHT (todo read-only, no requiere ventana)

Se ejecuta desde la máquina con acceso SSH a .101 (deploy key). Cada bloque imprime el valor esperado; si algo no calza, frenar y revisar antes de tocar nada.

```bash
# Variables de sesión
SSH=vitriol@192.0.2.22

### 0) Estado del stack vivo (qué compose lo levantó y desde dónde)
ssh $SSH 'docker ps --format "{{.Names}} {{.Status}}"' | sort
# Esperado: ~30 contenedores mtcg-*, la mayoría healthy
ssh $SSH 'docker inspect mtcg-postgres --format "{{index .Config.Labels \"com.docker.compose.project.working_dir\"}} {{index .Config.Labels \"com.docker.compose.project.config_files\"}}"'
# Esperado: /home/desarrollador/infra + docker-compose.yml + overlays .services/.workers/.observability

### 1) Backup verificado (ver sección Backup abajo) — ANTES de cualquier cambio
# El runbook exige backup exitoso + dump >= 500 MB + pg_restore --list legible.

### 2) SHA actuales de los 14 checkouts (evidencia de rollback)
ssh $SSH 'for d in ~/infra ~/packages/* ~/microservices/*; do
  [ -d "$d/.git" ] || continue
  printf "%-40s %s %s\n" "$d" "$(git -C "$d" rev-parse --short HEAD)" "$(git -C "$d" log -1 --format=%cd --date=__REDACTADO_INTERNAL_API_SECRET__)"
done' | tee sha_previos_$(date +%Y%m%d).txt
# [VERIFICADO 2026-10-02] valores observados:
#   infra        e77f118 2026-04-11   bff     882637b 2026-04-12
#   events       aced14d 2026-04-11   catalog 51dc78e 2026-04-12
#   mtcg-common  0237100 2026-04-11   ingest  55c31f2 2026-04-11
#   mtcg-common-tests 7d1156c 2026-04-11   library f834393 2026-04-11
#   mtcg-nats-common 5922882 2026-04-11   ocr     440b586 2026-04-11
#   auth         71ee663 2026-04-11   rules   66dc83e 2026-04-11
#   vector       56c0d7c 2026-04-11   search  ede1d6a 2026-04-12

### 3) Estado alembic de la DB (debe ser a9b8c7d6e5f4 antes de empezar)
ssh $SSH 'docker exec mtcg-postgres psql -U mtcg -d mtcg -t -A -c "SELECT version_num FROM alembic_version"'
# Esperado: a9b8c7d6e5f4. Si es otra: FRENAR (el plan de migraciones cambia).

### 4) Tamaño de tablas objetivo de las migraciones
ssh $SSH 'docker exec mtcg-postgres psql -U mtcg -d mtcg -t -A -c "SELECT relname, pg_size_pretty(pg_total_relation_size(relid)) FROM pg_catalog.pg_statio_user_tables ORDER BY pg_total_relation_size(relid) DESC LIMIT 8"'
# Chequear que library_item / deck no sean > decenas de GB (ADD COLUMN default false en PG16 es metadata-only si no hay volatile default; sino reescribe).

### 5) Deploy key GitLab → la VM puede hacer pull?  [VERIFICADO: HOY NO PUEDE]
ssh $SSH 'ssh -o BatchMode=yes -o ConnectTimeout=8 -T git@192.0.2.23 2>&1 | head -2'
# Observado 2026-10-02: "Permission denied (publickey,password)" → la VM NO tiene
# credenciales git para el GitLab nuevo. El pull de la sección Ejecución requiere
# registrar una deploy key en GitLab o usar http + token (ver Paso 2).

### 6) Requisitos del shape A (imágenes del registry)  [VERIFICADO: registry VACÍO]
curl -s http://192.0.2.23:5005/v2/_catalog
# Esperado: repositorios vitriol-tcg/bff, catalog, ... Si es {"repositories":[]}
# el shape A NO está listo: hace falta (a) arreglar daemon.json (Paso 0), (b) que CI
# empuje imágenes, (c) overlay deploy con social+workers. Alternativa de fallback
# verificada: build local en la VM (los Dockerfile usan context: .. → requiere
# checkouts completos en ~/).
```

### Gaps del shape A (hallazgos de este relevamiento)

1. **Registry vacío** — ninguna imagen empujada; CI no está publicando.
2. **Overlay `docker-compose.deploy.yml` incompleto** — no define `social` ni los workers nuevos (`social-outbox`, `social-user-profile-consumer`, `auth-outbox`, `vector-consumer`): un `up -d` con ese overlay deja a social sin imagen y a los workers fuera.
3. **Repos faltantes en GitLab** — el grupo `vitriol-tcg` tiene 16 proyectos; `social` y `packages/mtcg-common-security` NO tienen repos en GitLab (solo existen en la notebook). `git pull` completo en la VM es imposible hasta crearlos y empujarlos.
4. y daemon.json apunta a la subred muerta (Paso 0 abajo).

Por eso este runbook define la ejecución en **modo fallback verificado (build local)** como camino principal, con el shape A como opción cuando sus 4 prerequisitos estén cerrados.

## PASO 0 — daemon.json (HUMANO, requiere sudo en .101)

`docker info` de la VM muestra `Insecure Registries: 192.0.2.16:5005` (subred vieja) `[VERIFICADO]`. Para que el daemon pueda pull/push contra el registry en la subred nueva:

```bash
# En .101, como humano con sudo:
sudoedit /etc/docker/daemon.json
```

Contenido final (reemplaza el IP viejo por el nuevo):

```json
{
  "insecure-registries": ["192.0.2.23:5005"]
}
```

Reiniciar el daemon (cae el stack completo ~1 min):

```bash
sudo systemctl restart docker
```

Verificación (vitriol, sin sudo):

```bash
docker info 2>/dev/null | grep -A3 'Insecure Registries'
# Esperado: 192.0.2.23:5005
docker ps --format '{{.Names}}' | wc -l   # esperado ~30 (restart: unless-stopped los levanta de vuelta)
```

NOTA: este paso SOLO es necesario para el shape A (imágenes del registry). El modo build local del Paso 2 no lo necesita.

## PASO 1 — Backup verificado (OBLIGATORIO antes de cualquier mutación)

`make backup` de master está ROTO para automatización: la cadena termina en `|| echo "Backup failed"` que traga el exit code (make devuelve 0 aunque pg_dump falle, y el dump truncado queda en disco). Este runbook lo corrige en el mismo MR (target `backup` con formato custom `-Fc` + `BACKUP_DIR` parametrizable + verificación `pg_restore --list`); hasta que aterrice, usar el comando manual equivalente:

```bash
# En la VM (vitriol@192.0.2.22):
mkdir -p /srv/vitriol/backups
DUMP=/srv/vitriol/backups/mtcg_$(date +%Y%m%d_%H%M%S).dump
docker exec mtcg-postgres pg_dump -U mtcg --no-password -Fc mtcg > "$DUMP"
ls -lh "$DUMP"          # esperado ~200-250 MB (DB de 647 MB; -Fc gzip; observado 2026-10-02: 211 MB)
pg_restore --version    # sanity: herramienta presente
docker run --rm -v /srv/vitriol/backups:/backups pgvector/pgvector:pg16 \
  pg_restore --list /backups/$(basename "$DUMP") | head -20
# Esperado: listado de objetos (TABLE/Data for table...) SIN errores → dump íntegro.
```

Este backup YA se ejecutó una vez con éxito (evidencia en el issue). Para la actualización real, repetirlo inmediatamente antes de `alembic upgrade`.

Cron de backups (propuesta post-actualización, fuera de alcance de este runbook): `pg_dump -Fc` diario con retención 7d en /srv/vitriol/backups + copia a .102.

## PASO 2 — Ejecución (fallback verificado: build local en la VM)

Orden: códigos primero, migraciones después, servicios al final. Ventana estimada: 30-60 min con build; ~10 min si solo migraciones.

### 2.0 Registrar deploy key para el pull (una vez)

La VM no puede clonar/pull del GitLab nuevo `[VERIFICADO]`. Opción recomendada: subir la pública de una key nueva como deploy key read-only del grupo, o clonar por http con el token de CI. En la VM:

```bash
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519_gitlab
cat ~/.ssh/id_ed25519_gitlab.pub
# → registrarla en GitLab (grupo vitriol-tcg → Settings → Repository → Deploy keys, read-only)
git config --global url."git@192.0.2.23:".insteadOf http://192.0.2.16/
# (o reescribir remote por repo: git remote set-url origin git@192.0.2.23:vitriol-tcg/<repo>.git)
```

### 2.1 Corregir remotes de los 14 checkouts

```bash
# En la VM:
for d in ~/infra ~/packages/* ~/microservices/*; do
  [ -d "$d/.git" ] || git -C "$d" remote set-url origin \
    "$(git -C "$d" remote get-url origin | sed 's#192\.168\.0\.102#192.0.2.23#')"
done
# Verificación:
for d in ~/infra ~/packages/* ~/microservices/*; do git -C "$d" remote get-url origin; done | grep -c '192.0.2.23'
# Esperado: 14
```

NOTA: el pull de social y mtcg-common-security fallará hasta que existan sus repos en GitLab (gap 3). Sin ellos, migraciones 2/4/5 igual corren (no importan código de servicio), pero el stack completo nuevo NO se puede rebuild con social.

### 2.2 git pull de todos los repos

```bash
# (requiere Paso 2.0) (desde ~/infra):
cd ~/infra && git pull --ff-only
for d in ~/packages/* ~/microservices/*; do git -C "$d" pull --ff-only; done
# Verificación: git -C <repo> rev-parse HEAD debe coincidir con master de GitLab.
```

### 2.3 Migraciones: alembic upgrade head

La VM NO tiene venv de catalog (`SIN-VENV [VERIFICADO]`), así que el target venv del Makefile no aplica; usar el target docker:

```bash
cd ~/infra
make alembic-docker-upgrade   # con el fix de red del MR (infra_mtcg-network); hoy fallaría con "network mtcg-network not found"
# Alternativa manual equivalente (si el MR no está mergeado):
docker run --rm --network infra_mtcg-network \
  -e DATABASE_URL="postgresql+asyncpg://$POSTGRES_USER:$POSTGRES_PASSWORD@postgres:5432/mtcg" \
  -v $(pwd)/alembic:/app/alembic \
  -v $(pwd)/../packages/mtcg-... \
  -w /app python:3.12-slim \
  bash -c "pip install -q 'sqlalchemy[asyncio]' asyncpg alembic && cd alembic && alembic upgrade head"
```

`DATABASE_URL` desde `~/infra/.env` (ya presente en la VM `[VERIFICADO]`). Verificación tras el upgrade:

```bash
docker exec mtcg-postgres psql -U mtcg -d mtcg -t -A -c "SELECT version_num FROM alembic_version"
# Esperado: e2f3a4b5c6d7 (head)
docker exec mtcg-postgres psql -U mtcg -d mtcg -t -A -c "SELECT count(*) FROM social_friendship"
# Esperado: un número (tabla creada; hoy no existe → error esperado ANTES del upgrade)
```

### 2.4 Rebuild del stack con compose

Con el mismo shape que corre hoy (dev-shape desde `~/infra`, build local):

```bash
cd ~/infra
# Detiene lo viejo y rebuild con los overlays del stack vivo actual
docker compose \
  -f docker-compose.yml \
  -f docker-compose.services.yml \
  -f docker-compose.workers.yml \
  -f docker-compose.observability.yml \
  build
docker compose \
  -f docker-compose.yml \
  -f docker-compose.services.yml \
  -f docker-compose.workers.yml \
  -f docker-compose.observability.yml \
  up -d
docker ps --format '{{.Names}}\t{{.Status}}' | sort
# Esperado: ~30 contenedores, mismos nombres mtcg-*, majority healthy en <2 min
```

NOTA rebuild: master agrega `mtcg-social` (servicio :8009) y 2 workers social + auth-outbox + vector-consumer. El build fallará si falta `../microservices/social` o `../packages/mtcg-common-security` (gap 3). Si el board decide actualizar sin social, correr `up -d --scale social=0` NO alcanza: hay que quitar el servicio del overlay o esperar los repos. Decisión del board: cerrar gap 3 antes de la ventana.

### 2.5 Smoke: /health por servicio

```bash
for p in 8000 8001 8002 8003 8004 8005 8006 8007 8008 8009; do
  printf "%s %s\n" "$p" "$(curl -sf -m 5 http://localhost:$p/health && echo OK || echo FAIL)"
done
# Esperado: OK en los 10 puertos (8009 social solo si entró en la ventana)
```

En remoto desde la notebook:

```bash
for p in 8000 8001 8002 8003 8004 8005 8006 8007 8008; do
  printf "%s %s\n" "$p" "$(curl -sf -m 5 http://192.0.2.22:$p/health && echo OK || echo FAIL)"
done
```

## PASO 3 — Rollback

Criterio: cualquier smoke FAIL persistente, o errores en logs post-migración, o funcionalidad rota reportada. El rollback es total (código+DB): no hay rollback parcial recomendado.

### 3.1 Volver a los SHA previos (guardados en pre-flight)

```bash
# En la VM:
while read -r repo sha date; do
  git -C "$HOME/${repo#~/}" checkout -q "$sha" 2>/dev/null \
    && echo "OK $repo @ $sha" || echo "FALLO $repo @ $sha"
done < sha_previos_YYYYMMDD.txt   # ajustar al nombre real del archivo de pre-flight
```

### 3.2 Restore del dump (pre-migraciones)

```bash
# FRENAR los servicios que escriben la DB antes del restore:
cd ~/infra && docker compose -f docker-compose.yml -f docker-compose.services.yml -f docker-compose.workers.yml stop
docker exec mtcg-postgres psql -U mtcg -d postgres -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname='mtcg' AND pid <> pg_backend_pid();"
docker exec mtcg-postgres dropdb -U mtcg --if-exists mtcg
docker exec mtcg-postgres createdb -U mtcg mtcg
DUMP=/srv/vitriol/backups/<dump_del_paso_1>.dump
docker run --rm -i -v /srv/vitriol/backups:/backups pgvector/pgvector:pg16 \
  pg_restore -U mtcg -d mtcg --no-owner --exit-on-error /backups/$(basename "$DUMP")
# Verificación: alembic_version debe volver a a9b8c7d6e5f4 y count(*) de una tabla social = error (no existe)
docker exec mtcg-postgres psql -U mtcg -d mtcg -t -A -c "SELECT version_num FROM alembic_version"
# Esperado: a9b8c7d6e5f4
```

### 3.3 alembic downgrade (SOLO si NO se restaura el dump)

Si se prefiere downgrade in-place en vez de restore (más rápido, pierde los datos escritos post-migración):

```bash
# De e2f3a4b5c6d7 → a9b8c7d6e5f4 (5 niveles; todos los downgrade() existen):
# (user/pass salen de ~/infra/.env: POSTGRES_USER / POSTGRES_PASSWORD)
cd ~/infra && set -a && . ./.env && set +a && \
docker run --rm --network infra_mtcg-network \
  -e DATABASE_URL="postgresql+asyncpg://$POSTGRES_USER:$POSTGRES_PASSWORD@postgres:5432/mtcg" \
  -v $(pwd)/alembic:/app/alembic -w /app python:3.12-slim \
  bash -c "pip install -q 'sqlalchemy[asyncio]' asyncpg alembic && cd alembic && alembic downgrade a9b8c7d6e5f4"
```

### 3.4 Volver a levantar el stack con el código viejo

```bash
cd ~/infra && docker compose -f docker-compose.yml -f docker-compose.services.yml -f docker-compose.workers.yml -f docker-compose.observability.yml up -d
# repetir smoke 2.5: 9 servicios OK (sin 8009/social)
```

## Anexo A — Materializar la deploy key desde la group var (técnica usada en este issue)

```bash
# Desde cualquier máquina con acceso a la API de GitLab (token con scope api):
TOKEN=<glpat-...>
curl -s -H "PRIVATE-TOKEN: $TOKEN" \
  "http://192.0.2.23/api/v4/groups/4/variables/DEPLOY_SSH_KEY" \
  | python3 -c "import json,sys,base64; sys.stdout.write(base64.b64decode(json.load(sys.stdin)['value']).decode())" \
  > /tmp/deploy_key && chmod 600 /tmp/deploy_key
ssh -i /tmp/deploy_key -o IdentitiesOnly=yes -o BatchMode=yes vitriol@192.0.2.22 '<comando read-only>'
rm -f /tmp/deploy_key   # SIEMPRE destruir al terminar
```

## Anexo B — make backup: hallazgo y fix

**Hallazgo (tarea 1 del issue):** el target existe y funciona interactivo, pero está roto para automatización:

1. La receta termina con `|| echo "❌ Backup failed"`: si `pg_dump` falla, make devuelve **0** (el exit code real se pierde). Un cron que confíe en el exit code creerá que el backup salió bien.
2. Dump en formato plain-text (`.sql`) para una DB de 647 MB: restore lento, sin `pg_restore --list` para verificar integridad sin restaurar.
3. Destino fijo `../backups/` (relativo a infra/): en la VM caería en `~/backups`, fuera de `/srv/vitriol/backups`.
4. Sin verificación de integridad del dump resultante.

**Fix (mismo MR de este runbook):** target reescrito — formato **custom `-Fc`**, `BACKUP_DIR ?= ../backups` parametrizable (prod: `BACKUP_DIR=/srv/vitriol/backups`), **exit code real** (cadena sin `||` final), verificación `pg_restore --list` integrada, target hermano `backup-verify`. Hasta que el MR aterrice en la VM, usar el comando manual del PASO 1.

## Estado de este documento

- Relevamiento y backup inicial: 2026-10-02 (issue VIT-59). Todos los `[VERIFICADO]` observados en vivo esa fecha.
- Pendiente del lado del board: (a) registrar deploy key del pull o decidir token http, (b) crear repos GitLab de `social` y `mtcg-common-security` (gap 3), (c) completar overlay deploy con social+workers o decidir build local permanente, (d) cron de backups.
