# Runbook Fase 2 (VIT-74) — Canary, backup verificado y limpieza en .101

Comandos EXACTOS y en orden para el board. Todo corre en la VM2
(`vitriol@192.0.2.22`, `/srv/vitriol`). Ningún paso toca el stack `infra`
vivo salvo lecturas (pg_dump, stream backup, inspección de volúmenes).

Requisitos previos:

- Fase 1 con imagen por servicio en el registry (los pasos usan `:latest`
  como default; pinnear `<sha>` en `.env.prod` a medida que cada issue de
  fase 1 cierre — el canary queda más determinista cuanto más shas fijados).
- ~2 GB libres en `/srv` para dump + backup nats + cache HF del canary.

Convenciones: los bloques `#` son comentarios; los que hay que pegar son
una sola sesión SSH (los heredocs de `.env.canary` son un bloque completo).

---

## Paso 1 — Actualizar `.env.prod`

```bash
cd /srv/vitriol
cp .env.prod .env.prod.bak.$(date +%Y%m%d-%H%M%S)

# IP del registry: 192.0.2.16 (muerta) -> 192.0.2.23
sed -i 's|192\.168\.0\.102:5005|192.0.2.23:5005|g' .env.prod

# CATALOG_IMAGE no existía: agregarla (el overlay caería a :latest del
# REGISTRY viejo si faltara). Tag :latest hasta que fase 1 fije el sha.
grep -q '^CATALOG_IMAGE=' .env.prod || \
  echo 'CATALOG_IMAGE=192.0.2.23:5005/vitriol-tcg/catalog:latest' >> .env.prod

# Volúmenes externos (decisión D2: los del stack infra, cero migración)
grep -q '^POSTGRES_DATA_VOLUME=' .env.prod || cat >> .env.prod <<'EOF'
POSTGRES_DATA_VOLUME=infra_postgres-data
POSTGRES_DATA_EXTERNAL=true
NATS_DATA_VOLUME=infra_nats-data
NATS_DATA_EXTERNAL=true
REDIS_DATA_VOLUME=infra_redis-data
REDIS_DATA_EXTERNAL=true
VECTOR_HF_CACHE_VOLUME=infra_vector-hf-cache
VECTOR_HF_CACHE_EXTERNAL=true
EOF

# Verificación: no debe quedar ninguna referencia a la IP vieja
grep -n '192.0.2.16' .env.prod && echo "FALLO: queda IP vieja" || echo "OK: sin IP vieja"
grep -E '^(REGISTRY|[A-Z_]*_IMAGE)=' .env.prod
```

Opcional (recomendado al cerrar fase 1): reemplazar `:latest` por el `<sha>`
de cada pipeline verde en master:

```bash
# repetir por servicio (ejemplo auth):
# sed -i 's|^AUTH_IMAGE=.*|AUTH_IMAGE=192.0.2.23:5005/vitriol-tcg/auth:<sha>|' .env.prod
```

## Paso 1b — Corregir un `.env.prod` a medias (estado observado 2026-10-04)

Si el Paso 1 se corrió parcialmente (ejecución interrumpida), el `.env.prod`
queda en un estado mixto que el canary NO tolera. Estado real observado el
2026-10-04 en `/srv/vitriol/.env.prod`:

- 5 referencias a la IP muerta `192.0.2.16` (REGISTRY + AUTH/LIBRARY/
  INGEST/OCR_IMAGE en `:latest`) → el pull iría a un registry que no existe.
- BFF/SEARCH/VECTOR/RULES_IMAGE en formato corto sin host (`search:<sha>`) →
  docker resolvería contra Docker Hub y fallaría. El overlay
  (`docker-compose.deploy.yml`) espera imagen COMPLETA:
  `image: ${X_IMAGE:-${REGISTRY:-192.0.2.23:5005}/vitriol-tcg/<svc>:latest}`.
- Falta `CATALOG_IMAGE` y las 8 variables de volúmenes externos (D2).

Bloque de corrección COMPLETO (una sesión SSH; los shas son los de master
con tag verificado en el registry al 2026-10-04 — si pasaron días,
re-verificar por GitLab API: último pipeline de master con lint/test/build
success ⇒ el tag `:<sha>` está en el registry):

```bash
cd /srv/vitriol
cp .env.prod .env.prod.bak.$(date +%Y%m%d-%H%M%S)

# IP vieja -> nueva (arregla REGISTRY y las _IMAGE que aún la traen)
sed -i 's|192\.168\.0\.102:5005|192.0.2.23:5005|g' .env.prod

# Imágenes pineadas al sha completo de master (tag verificado en registry)
sed -i 's|^BFF_IMAGE=.*|BFF_IMAGE=192.0.2.23:5005/vitriol-tcg/bff:aba2b7c30dba1d6bea7686f15531a362e7aeedb1|' .env.prod
sed -i 's|^AUTH_IMAGE=.*|AUTH_IMAGE=192.0.2.23:5005/vitriol-tcg/auth:__REDACTADO_AUTH__|' .env.prod
sed -i 's|^CATALOG_IMAGE=.*|CATALOG_IMAGE=192.0.2.23:5005/vitriol-tcg/catalog:322a3936d349345f7be83708052cad2f7f4e12e5|' .env.prod
grep -q '^CATALOG_IMAGE=' .env.prod || echo 'CATALOG_IMAGE=192.0.2.23:5005/vitriol-tcg/catalog:322a3936d349345f7be83708052cad2f7f4e12e5' >> .env.prod
sed -i 's|^LIBRARY_IMAGE=.*|LIBRARY_IMAGE=192.0.2.23:5005/vitriol-tcg/library:4e06b377f83c167bc261f29c4948776e9a2962f5|' .env.prod
sed -i 's|^INGEST_IMAGE=.*|INGEST_IMAGE=192.0.2.23:5005/vitriol-tcg/ingest:5cf2a5b7636a0d1f210435bbfcdce094e3c1f9a5|' .env.prod
sed -i 's|^SEARCH_IMAGE=.*|SEARCH_IMAGE=192.0.2.23:5005/vitriol-tcg/search:652412bca8828f6a7ababa61ed02758e2a60f43f|' .env.prod
sed -i 's|^OCR_IMAGE=.*|OCR_IMAGE=192.0.2.23:5005/vitriol-tcg/ocr:1eefe92231dd577406c488c4fde2bff188f977e8|' .env.prod
sed -i 's|^VECTOR_IMAGE=.*|VECTOR_IMAGE=192.0.2.23:5005/vitriol-tcg/vector:d79bdb92140f68a480d3f4a9779e2c001df985d1|' .env.prod
sed -i 's|^RULES_IMAGE=.*|RULES_IMAGE=192.0.2.23:5005/vitriol-tcg/rules:1df88fdab3c27c4940fd7726568686a22ff9c1ac|' .env.prod

# Volúmenes externos (decisión D2)
grep -q '^POSTGRES_DATA_VOLUME=' .env.prod || cat >> .env.prod <<'ENV'
POSTGRES_DATA_VOLUME=infra_postgres-data
POSTGRES_DATA_EXTERNAL=true
NATS_DATA_VOLUME=infra_nats-data
NATS_DATA_EXTERNAL=true
REDIS_DATA_VOLUME=infra_redis-data
REDIS_DATA_EXTERNAL=true
VECTOR_HF_CACHE_VOLUME=infra_vector-hf-cache
VECTOR_HF_CACHE_EXTERNAL=true
ENV

# Verificación (pegar salida en VIT-74)
grep -n '192.0.2.16' .env.prod && echo "FALLO: queda IP vieja" || echo "OK: sin IP vieja"
grep -E '^(REGISTRY|[A-Z_]*_IMAGE)=' .env.prod
```

Esperado: `OK: sin IP vieja` y las 10 variables (`REGISTRY` + 9 `_IMAGE`)
con el formato completo `192.0.2.23:5005/vitriol-tcg/<svc>:<sha>`.

## Paso 2 — Sincronizar los compose a `/srv/vitriol`

Dos vías (cualquiera):

- **CI (preferida):** mergear el MR de VIT-74 a master del repo `infra`; el
  job de deploy de infra hace rsync a `/srv/vitriol/`.
- **Manual (desde la notebook, con el branch chequeado):**

```bash
cd /home/desarrollador/workspace/desarrollosPersonales/ProyectoMagicTCG/infra
rsync -av --exclude '.env*' --exclude 'nginx/ssl' \
  ./ vitriol@192.0.2.22:/srv/vitriol/
```

Validación de config EN EL SERVIDOR (no levanta nada):

```bash
ssh vitriol@192.0.2.22
cd /srv/vitriol
COMPOSE_PROJECT_NAME=mtcg-prod docker compose \
  --env-file .env.prod \
  -f docker-compose.yml -f docker-compose.services.yml \
  -f docker-compose.workers.yml -f docker-compose.deploy.yml \
  config --quiet && echo "config prod OK"
```

## Paso 3 — Backup de postgres con verificación de dump

```bash
cd /srv/vitriol && mkdir -p backups
DUMP=backups/mtcg-$(date +%Y%m%d-%H%M%S).dump

# pg_dump custom-format (solo lectura de la DB viva)
docker exec mtcg-postgres pg_dump -U mtcg -d mtcg -Fc -f /tmp/mtcg-backup.dump
docker cp mtcg-postgres:/tmp/mtcg-backup.dump "$DUMP"
docker exec mtcg-postgres rm /tmp/mtcg-backup.dump

# Verificación del dump SIN restaurar: el TOC debe listar las 28 tablas
docker run --rm -v "$PWD/backups":/b -w /b pgvector/pgvector:pg16 \
  pg_restore --list "$(basename "$DUMP")" | grep -c 'TABLE DATA'
sha256sum "$DUMP" | tee "$DUMP.sha256"
ls -lh "$DUMP"
```

Esperado: `TABLE DATA` = 28, tamaño ~ varios cientos de MB.

## Paso 4 — Backup de NATS JetStream

Reemplazar `<NATS_PASSWORD>` por el valor de `.env.prod`.

```bash
source <(grep '^NATS_PASSWORD=' .env.prod)
NET=$(docker inspect mtcg-nats --format '{{range $k,$_ := .NetworkSettings.Networks}}{{$k}}{{end}}')

# Listar streams
docker run --rm --network "$NET" -e NATS_URL="__REDACTADO_NATS_USER_PASS__//mtcg:${NATS_PASSWORD}@mtcg-nats:4222" \
  natsio/nats-box nats stream ls

# Backup por stream (repetir por cada nombre listado):
docker run --rm --network "$NET" -e NATS_URL="__REDACTADO_NATS_USER_PASS__//mtcg:${NATS_PASSWORD}@mtcg-nats:4222" \
  -v "$PWD/backups":/backups natsio/nats-box \
  nats stream backup <STREAM> /backups/nats-<STREAM>-$(date +%Y%m%d)
```

## Paso 5 — Restore de prueba + comparación de counts

Crea el volumen canary `canary_postgres-data` y restaura el dump. NO toca la
DB viva (contenedor temporal aparte).

```bash
cd /srv/vitriol
source <(grep -E '^(POSTGRES_USER|POSTGRES_PASSWORD|POSTGRES_DB)=' .env.prod)
DUMP=$(ls -t backups/mtcg-*.dump | head -1)

docker volume create canary_postgres-data
docker run -d --name canary-restore \
  -v canary_postgres-data:/var/lib/postgresql/data \
  -e POSTGRES_USER="$POSTGRES_USER" -e POSTGRES_PASSWORD="$POSTGRES_PASSWORD" \
  -e POSTGRES_DB="$POSTGRES_DB" pgvector/pgvector:pg16

until docker exec canary-restore pg_isready -U "$POSTGRES_USER" >/dev/null 2>&1; do sleep 2; done
docker cp "$DUMP" canary-restore:/tmp/restore.dump
docker exec canary-restore pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --no-owner /tmp/restore.dump
docker exec canary-restore rm /tmp/restore.dump

# Comparación de counts (live vs restaurada)
TABLES=$(docker exec mtcg-postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -c \
  "SELECT tablename FROM pg_tables WHERE schemaname='public' ORDER BY tablename")
MISMATCH=0
for t in $TABLES; do
  L=$(docker exec mtcg-postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -c "SELECT count(*) FROM \"$t\"")
  C=$(docker exec canary-restore psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -c "SELECT count(*) FROM \"$t\"")
  if [ "$L" = "$C" ]; then ST=OK; else ST=MISMATCH; MISMATCH=$((MISMATCH+1)); fi
  printf '%-40s live=%-10s canary=%-10s %s\n' "$t" "$L" "$C" "$ST"
done
echo "== Tablas con mismatch: $MISMATCH =="
```

Nota: si ingest escribe durante la ventana, tablas calientes (outbox/eventos)
pueden marcar MISMATCH por drift temporal — repetir la comparación; si el
mismatch persiste en tablas frías, frenar y reportar.

## Paso 6 — Canary completo (puertos +10000, DB restaurada)

```bash
cd /srv/vitriol
cp .env.prod .env.canary   # base: mismos secretos e imágenes
cat >> .env.canary <<'EOF'
# ── Overrides canary ──────────────────────────────────────────
BFF_PORT=18000
CATALOG_PORT=18001
LIBRARY_PORT=18002
INGEST_PORT=18003
SEARCH_PORT=18004
OCR_PORT=18005
VECTOR_PORT=18006
RULES_PORT=18007
AUTH_PORT=18008
POSTGRES_HOST_PORT=15432
NATS_HOST_PORT=14222
NATS_MONITOR_PORT=18222
REDIS_HOST_PORT=16380
MAILPIT_SMTP_PORT=11025
MAILPIT_UI_PORT=18025
# postgres = volumen restaurado del dump; nats/redis/cache HF = nuevos
POSTGRES_DATA_VOLUME=canary_postgres-data
POSTGRES_DATA_EXTERNAL=true
NATS_DATA_VOLUME=canary_nats-data
NATS_DATA_EXTERNAL=false
REDIS_DATA_VOLUME=canary_redis-data
REDIS_DATA_EXTERNAL=false
VECTOR_HF_CACHE_VOLUME=canary_vector-hf-cache
VECTOR_HF_CACHE_EXTERNAL=false
EOF
```

Levantar (lista EXPLÍCITA: sin nginx ni social):

```bash
cd /srv/vitriol
COMPOSE_PROJECT_NAME=mtcg-canary docker compose \
  --env-file .env.canary \
  -f docker-compose.yml -f docker-compose.services.yml \
  -f docker-compose.workers.yml -f docker-compose.deploy.yml \
  up -d postgres nats redis mailpit nats-setup \
      bff catalog library ingest search ocr vector rules auth \
      ingest-outbox-relay catalog-consumer catalog-outbox-relay \
      library-consumer library-outbox-relay vector-consumer

docker compose --env-file .env.canary \
  -f docker-compose.yml -f docker-compose.services.yml \
  -f docker-compose.workers.yml -f docker-compose.deploy.yml ps
```

Health de los 9 servicios (poll hasta 200):

```bash
declare -A H=(
  [bff-18000]=/health [catalog-18001]=/catalog/health [library-18002]=/health
  [ingest-18003]=/health [search-18004]=/health [ocr-18005]=/health
  [vector-18006]=/health [rules-18007]=/health [auth-18008]=/health
)
for i in $(seq 1 30); do
  PEND=0
  for k in "${!H[@]}"; do
    P=${k##*-}; CODE=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$P${H[$k]}" || echo 000)
    [ "$CODE" = "200" ] || PEND=1
  done
  [ "$PEND" = 0 ] && break
  sleep 5
done
for k in "${!H[@]}"; do
  P=${k##*-}; CODE=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$P${H[$k]}" || echo 000)
  echo "$k${H[$k]} -> $CODE"
done
```

Esperado: 9 veces `-> 200`. Notas esperadas (no son fallas):

- Los 6 workers muestran `unhealthy` en `ps`: el HEALTHCHECK de las imágenes
  golpea `localhost/health`, que los workers no sirven (igual que hoy en el
  stack infra). Salud real de workers = `docker logs` sin restart-loops.
- El vector tarda más (carga del modelo, start_period 60s) y baja el modelo
  a `canary_vector-hf-cache` la primera vez.
- Logs con errores de export a Tempo (`tempo:4317` inexistente en canary):
  ruido esperado, no afecta /health.

## Paso 7 — Bajar el canary y limpiar residuos

```bash
cd /srv/vitriol
COMPOSE_PROJECT_NAME=mtcg-canary docker compose \
  --env-file .env.canary \
  -f docker-compose.yml -f docker-compose.services.yml \
  -f docker-compose.workers.yml -f docker-compose.deploy.yml down
# El volumen canary_postgres-data queda: puede re-usarse para iterar el canary.

# Contenedores Created del proyecto mtcg-prod: nunca arrancaron (deploy:prod
# pre-cutover sin gate, colisiones de coexistencia). Verificar primero que
# TODOS estén en Created (ninguno Up) y recién entonces borrarlos.
docker ps -a --filter "name=^mtcg-prod-" --format '{{.Names}}\t{{.Status}}'
# Al 2026-10-03 23:0x existen: bff, search, rules, vector (todos Created).
# Si el listado muestra algún "Up" (no debería antes del cutover): FRENAR.
docker ps -a --filter "name=^mtcg-prod-" --filter "status=created" -q | xargs -r docker rm -f

# Red residual del mismo intento (solo tiene al contenedor Created)
docker network rm mtcg-prod_default

# Volúmenes huérfanos del proyecto "vitriol" (2026-10-03 20:43): VERIFICAR
# VACÍOS antes de borrar. Solo proseguir si cada find no lista NINGÚN archivo.
for v in vitriol_postgres-data vitriol_nats-data vitriol_redis-data; do
  echo "== $v =="
  docker run --rm -v "$v":/data alpine sh -c 'find /data -type f | head -20; echo "files: $(find /data -type f | wc -l)"'
done
# Borrar SOLO los que reporten files: 0
docker volume rm vitriol_postgres-data vitriol_nats-data vitriol_redis-data
```

## Rollback de toda la fase

Nada del stack `infra` fue modificado: `down` del canary y `rm` de los
artefactos de canary es el rollback completo:

```bash
docker rm -f canary-restore 2>/dev/null
docker volume rm canary_postgres-data canary_nats-data canary_redis-data canary_vector-hf-cache 2>/dev/null
cp .env.prod.bak.<timestamp> .env.prod   # si se quiere revertir el env
```

## Qué pegar de vuelta en VIT-74

1. Salida de `config --quiet` (paso 2) y del `grep` de `.env.prod` (paso 1).
2. `TABLE DATA` count + `sha256sum` del dump (paso 3).
3. Salida de `nats stream ls` y paths de backups (paso 4).
4. Tabla de counts + `Tablas con mismatch` (paso 5).
5. Los 9 resultados `/health -> CODE` (paso 6).
6. Salida de la limpieza (paso 7).
