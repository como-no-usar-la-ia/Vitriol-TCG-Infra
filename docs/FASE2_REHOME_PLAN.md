# Plan de re-home: nginx + observabilidad → proyecto `mtcg-obs` (VIT-74 tarea 4)

Estado: **shape listo, NO ejecutado**. Los archivos existen y validan con
`docker compose config`; la ejecución requiere aprobación del board (ventana
A y B abajo). Forma parte de la migración Opción B de VIT-64 (fase 3).

## Objetivo

Sacar observabilidad + ingress del proyecto `infra` para que el stack vivo
quede compuesto solo por aquello que la migración reemplaza, y que el
proyecto de servicios (`mtcg-prod`) no cargue nginx. Resultado post-migración:

| proyecto | contenido | archivos |
|---|---|---|
| `mtcg-prod` | postgres/nats/redis/mailpit/nats-setup + 9 servicios + 6 workers | base + services + workers + `deploy.yml` |
| `mtcg-obs` | prometheus, grafana, loki, promtail, cadvisor, node-exporter, tempo, alertmanager, postgres-exporter, pyroscope, uptime-kuma + nginx (profile `ingress`) | `observability.yml` + `observability.deploy.yml` |
| `infra` | nada (apagado en fase 4) | — |

## Shape (ya escrito y validado en este MR)

- `docker-compose.observability.deploy.yml`: overlay del re-home.
  - `container_name: !reset null` en todos → sin colisión con los `mtcg-*`.
  - `ports: !override` parametrizables: defaults = canónicos (ventana de
    re-home), `+10000` para validación en paralelo.
  - Volúmenes de datos `external+name` → reutilizan los `infra_*-data`
    (cero migración de métricas/logs/dashboards). `promtail-positions`
    queda como volumen propio del proyecto.
  - Red `external+name` (`OBS_NETWORK_NAME=mtcg-prod_mtcg-network`): nginx y
    postgres-exporter resuelven los servicios por DNS de esa red; tempo queda
    alcanzable en `tempo:4317` para el OTLP de los servicios.
  - nginx con definición completa y detrás de `profiles: ["ingress"]`
    (explicación en Ventanas).
- `.env.obs.example`: contrato de variables del re-home.

## Decisiones y porqués

1. **nginx detrás de `profiles: ["ingress"]`**: 80/443 los tiene hoy
   `mtcg-nginx` (stack infra). El obs se puede re-homear ANTES del cutover en
   una ventana sin impacto; el ingress se mueve recién en la ventana de fase
   3, cuando el `down` del infra libera los puertos.
2. **Sin `depends_on` cross-proyecto**: el `depends_on` de nginx (9 servicios
   + social) y de postgres-exporter (postgres) apuntaba a servicios de otro
   proyecto → reset. La conectividad la da la red compartida.
3. **Scrape de prometheus intacto**: `prometheus.yml` scrapea los servicios
   vía `host.docker.internal:8000-8008` (puertos host publicados). El overlay
   de servicios de VIT-74 preserva esos puertos canónicos como defaults, así
   que el re-home no cambia ni una línea de scrape. `alertmanager`,
   `postgres-exporter`, `cadvisor`, `node-exporter` se scrapean por DNS
   interno del propio proyecto `mtcg-obs` → siguen resolviendo.
4. **Promtail intacto**: sus labels salen de `com.docker.compose.service` y
   `container_name` de la Docker API — agnóstico del nombre de proyecto. El
   label estático `cluster: mtcg-dev` (promtail + external_label en
   prometheus.yml) es cosmético: proponer renombrarlo a `mtcg-prod` en la
   ventana (1 línea por archivo, se incluye en el checklist).
5. **Doble-writer es el riesgo real**: docker permite montar el mismo volumen
   en dos contenedores vivos. TSDB de prometheus, loki y tempo NO toleran dos
   writers. La ventana A debe bajar el obs del stack infra ANTES del `up` de
   `mtcg-obs`.

## Ventanas de ejecución (requieren aprobación del board)

### Ventana A — re-home de observabilidad (sin impacto al usuario)

Duración estimada: 10-15 min. Pérdida de métricas/logs: solo los segundos
entre down y up (TSDB/loki preservados por volúmenes).

```bash
cd /srv/vitriol
# 1. Preparar env real desde el example (completar secretos de grafana)
cp .env.obs.example .env.obs && vi .env.obs

# 2. Validar config (no levanta nada)
COMPOSE_PROJECT_NAME=mtcg-obs docker compose --env-file .env.obs \
  -f docker-compose.observability.yml -f docker-compose.observability.deploy.yml \
  config --quiet && echo OK

# 3. Bajar SOLO el obs del stack infra (sin -v: los volúmenes quedan)
cd /home/desarrollador/infra && docker compose --profile observability down
cd /srv/vitriol

# 4. Subir mtcg-obs (red externa requiere mtcg-prod arriba → en fase 2.5,
#    si mtcg-prod aún no existe, setear OBS_NETWORK_NAME=infra_mtcg-network
#    temporalmente para adjuntarse a la red del stack infra vivo)
COMPOSE_PROJECT_NAME=mtcg-obs docker compose --env-file .env.obs \
  -f docker-compose.observability.yml -f docker-compose.observability.deploy.yml \
  up -d

# 5. Validación: health de los componentes
curl -sf http://localhost:9090/-/healthy && echo prometheus-OK
curl -sf http://localhost:3000/api/health && echo grafana-OK
curl -sf http://localhost:3100/ready && echo loki-OK
curl -sf http://localhost:3200/ready && echo tempo-OK
# + checks en Grafana UI: dashboards, datasources (uids fijos de VIT-45)
```

Rollback ventana A: `down` de `mtcg-obs` + `up --profile observability` del
stack infra (volúmenes intactos, mismo down/up en espejo).

### Ventana B — ingress (dentro del cutover de fase 3, requiere su aprobación)

```bash
# después del down del stack infra y del up de mtcg-prod (fase 3):
cd /srv/vitriol
# La red ahora es la de mtcg-prod: verificar OBS_NETWORK_NAME en .env.obs
COMPOSE_PROJECT_NAME=mtcg-obs docker compose --env-file .env.obs \
  --profile ingress \
  -f docker-compose.observability.yml -f docker-compose.observability.deploy.yml \
  up -d nginx
curl -skf https://localhost/health && echo ingress-OK
```

Rollback ventana B: `down` de nginx en mtcg-obs + `up` del nginx del stack
infra (vuelve a tener 80/443 al estar el infra up otra vez).

## Checklist de config a revisar en la ventana (lectura, ya verificada en repo)

- [x] `promtail/promtail-config.yml`: sin supuestos de nombre de proyecto.
- [x] `prometheus/prometheus.yml`: scrape por host ports + DNS interno — sin cambios.
- [ ] `external_labels.cluster: mtcg-dev` (prometheus.yml) y `cluster: mtcg-dev`
      (promtail): renombrar a `mtcg-prod` en la ventana (2 líneas).
- [x] `grafana/datasources`: uids fijos (VIT-45) — sobreviven por volumen.
- [ ] `uptime-kuma`: revisar monitores en su UI — si alguno apunta a
      `mtcg-<nombre>`, actualizar al nuevo nombre de contenedor.
- [x] `nginx/nginx.conf`: upstreams por DNS de Docker (map + resolver) — funciona desde otro proyecto.
- [x] TLS: `nginx/ssl/` ya existe en `/srv/vitriol` (el rsync del MR no lo pisa).

## Fuera de alcance de este plan

- Ejecutar las ventanas (fase 2.5 / fase 3 — aprobación del board).
- Apagar el proyecto `infra` definitivo (fase 4: imágenes locales `infra-*`).
- Migración de datos: no aplica (volúmenes external, decisión D2).
