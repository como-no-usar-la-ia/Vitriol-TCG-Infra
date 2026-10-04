# Backups de la base de datos — prod (VM .101)

Configurado en VIT-61. El stack productivo corre en `192.0.2.22` (proyecto
compose `mtcg-prod`, desde `/srv/vitriol`).

## Qué existe

| Pieza | Dónde |
|---|---|
| Dump semanal (domingo 03:00 ART / 06:00 UTC) + mensual (día 1, igual hora) | cron del usuario `vitriol` en la VM |
| Rotación: 4 semanales + 3 mensuales + el más reciente | `scripts/backup-rotate.sh` (03:30 ART) |
| Formato | `pg_dump -Fc` (custom) + `.sha256` al lado |
| Destino | `/srv/vitriol/backups/` en la VM |

## Ver el cron instalado

```bash
ssh vitriol@192.0.2.22 crontab -l
```

Las entradas corren `make backup` con `PG_CONTAINER=mtcg-prod-postgres-1`
(el contenedor de prod no se llama `mtcg-postgres` como en dev) y el rotador
después. Todo queda logueado en `/srv/vitriol/backups/backup.log`.

## Correr un backup manual

```bash
ssh vitriol@192.0.2.22
cd /srv/vitriol
make backup BACKUP_DIR=/srv/vitriol/backups PG_CONTAINER=mtcg-prod-postgres-1
```

## Verificar integridad de un dump (sin restaurar)

```bash
make backup-verify DUMP=/srv/vitriol/backups/mtcg_YYYYMMDD_HHMMSS.dump
# o directo: sha256sum -c /srv/vitriol/backups/<dump>.sha256
```

## Restaurar (DESTRUCTIVO — requiere confirmación del board)

Restauración de prueba ya validada en VIT-76: `pg_restore` a un volumen
fresco + `counts` contra las 28 tablas, idénticos al dump original.

```bash
# 1. Verificar el dump
make backup-verify DUMP=/srv/vitriol/backups/<dump>.dump

# 2. Restaurar en un volumen aparte (NO pisa el volumen productivo)
docker run --rm -v /srv/vitriol/backups:/backups -v test_restore_pgdata:/var/lib/postgresql/data \
  -e POSTGRES_USER=mtcg -e POSTGRES_PASSWORD=__REDACTADO_POSTGRES_PASSWORD__ -e POSTGRES_DB=mtcg \
  pgvector/pgvector:pg16 &
sleep 15
docker run --rm -v /srv/vitriol/backups:/backups --network container:test_restore \
  pgvector/pgvector:pg16 pg_restore -U mtcg -d mtcg --no-owner --exit-on-error /backups/<dump>.dump

# 3. Comparar counts de tablas contra la DB productiva
#    (SELECT count(*) por tabla, ver VIT-76 en GitLab)

# 4. Limpiar el volumen de prueba
docker volume rm test_restore_pgdata
```

`make restore` (desde el repo) restaura directo sobre `mtcg` — solo para
recuperación real, nunca como prueba.

## Probar la rotación sin borrar nada

```bash
cp -r /srv/vitriol/backups /tmp/backups-test
/srv/vitriol/scripts/backup-rotate.sh /tmp/backups-test
diff -rq /srv/vitriol/backups /tmp/backups-test   # muestra qué borraría
rm -rf /tmp/backups-test
```
