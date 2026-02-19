# Exporters - Métricas de Infraestructura

## Descripción

Los exporters son componentes que exponen métricas de sistemas que no tienen soporte nativo para Prometheus. MTCG usa tres exporters principales para monitorear infraestructura.

---

## cAdvisor - Container Metrics

### Propósito

Monitorea containers Docker en tiempo real:
- CPU, memoria, disco, red por container
- filesystem usage
- Container lifecycle events

### Configuración

El container `mtcg-cadvisor` expone métricas en puerto 8080.

### Acceso

- **Métricas**: http://localhost:8080/metrics
- **UI**: http://localhost:8080 (básica)
- **Container**: `mtcg-cadvisor`

### Métricas Principales

| Métrica | Tipo | Descripción |
|---------|------|-------------|
| `container_cpu_usage_seconds_total` | Counter | CPU time usado |
| `container_memory_working_set_bytes` | Gauge | Memoria de trabajo |
| `container_fs_usage_bytes` | Gauge | Uso de filesystem |
| `container_network_receive_bytes_total` | Counter | Bytes recibidos |
| `container_network_transmit_bytes_total` | Counter | Bytes enviados |

### Queries Útiles

```promql
# CPU por container
rate(container_cpu_usage_seconds_total{name!=""}[5m]) * 100

# Memoria por container
container_memory_working_set_bytes{name!=""}

# Top 5 containers por CPU
topk(5, rate(container_cpu_usage_seconds_total{name!=""}[5m]))

# Network I/O por container
rate(container_network_receive_bytes_total{name!=""}[5m])
```

### Dashboard en Grafana

El dashboard **MTCG Overview** incluye:
- Container CPU Usage (timeseries)
- Container Memory Usage (timeseries)

---

## Node Exporter - Hardware Metrics

### Propósito

Monitorea el hardware del host:
- CPU, memoria, disco, red a nivel de sistema
- filesystem usage
- Hardware sensors (si disponibles)

### Configuración

El container `mtcg-node-exporter` expone métricas en puerto 9100.

### Acceso

- **Métricas**: http://localhost:9100/metrics
- **Container**: `mtcg-node-exporter`

### Métricas Principales

| Métrica | Tipo | Descripción |
|---------|------|-------------|
| `node_cpu_seconds_total` | Counter | CPU time por modo |
| `node_memory_MemTotal_bytes` | Gauge | Memoria total |
| `node_memory_MemAvailable_bytes` | Gauge | Memoria disponible |
| `node_filesystem_size_bytes` | Gauge | Tamaño de filesystem |
| `node_filesystem_avail_bytes` | Gauge | Espacio disponible |
| `node_network_receive_bytes_total` | Counter | Bytes recibidos |
| `node_load1/5/15` | Gauge | Load average |

### Queries Útiles

```promql
# CPU usage del host
(1 - avg(node_load5{}) / count(node_cpu_seconds_total{mode="idle"})) * 100

# Memoria usada (%)
(1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100

# Disco usado (%) por mountpoint
(1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}) * 100

# Network traffic
rate(node_network_receive_bytes_total{device!="lo"}[5m])
```

### Dashboard en Grafana

El dashboard **MTCG Overview** incluye:
- Host CPU (gauge)
- Host Memory (gauge)
- Host Disk Usage (gauge)
- Network Traffic (stat)

---

## PostgreSQL Exporter - Database Metrics

### Propósito

Monitorea PostgreSQL:
- Conexiones
- Queries lentos
- Locks
- Tamaño de tablas
- Transaction rates

### Configuración

El container `mtcg-postgres-exporter` se conecta a PostgreSQL y expone métricas en puerto 9187.

### Acceso

- **Métricas**: http://localhost:9187/metrics
- **Container**: `mtcg-postgres-exporter`

### Métricas Principales

| Métrica | Tipo | Descripción |
|---------|------|-------------|
| `pg_up` | Gauge | PostgreSQL está up (1) o down (0) |
| `pg_stat_activity_count` | Gauge | Conexiones activas |
| `pg_stat_database_xact_commit` | Counter | Transacciones commiteadas |
| `pg_stat_database_xact_rollback` | Counter | Transacciones rollback |
| `pg_database_size_bytes` | Gauge | Tamaño de base de datos |
| `pg_locks_count` | Gauge | Número de locks |

### Queries Útiles

```promql
# Conexiones activas
pg_stat_activity_count{datname="mtcg"}

# TPS (transactions per second)
rate(pg_stat_database_xact_commit{datname="mtcg"}[5m])

# Rollback rate
rate(pg_stat_database_xact_rollback{datname="mtcg"}[5m])

# Tamaño de base de datos
pg_database_size_bytes{datname="mtcg"}

# Queries activas
pg_stat_activity_count{datname="mtcg", state="active"}
```

### Dashboard en Grafana

Los dashboards de servicios incluyen:
- DB Connections (timeseries)
- DB Query Duration (histogram)

---

## Configuración Común

### docker-compose.observability.yml

```yaml
services:
  cadvisor:
    image: gcr.io/cadvisor/cadvisor:latest
    container_name: mtcg-cadvisor
    ports:
      - "8080:8080"
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:rw
      - /sys:/sys:ro
      - /var/lib/docker/:/var/lib/docker:ro

  node-exporter:
    image: prom/node-exporter:latest
    container_name: mtcg-node-exporter
    ports:
      - "9100:9100"
    volumes:
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /:/rootfs:ro

  postgres-exporter:
    image: prometheuscommunity/postgres-exporter:latest
    container_name: mtcg-postgres-exporter
    ports:
      - "9187:9187"
    environment:
      DATA_SOURCE_NAME: "postgresql://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@postgres:5432/mtcg?sslmode=disable"
```

## Troubleshooting

### cAdvisor No Ve Containers

```bash
# Verificar acceso a Docker socket
docker exec mtcg-cadvisor ls -la /var/run/docker.sock

# Ver logs
docker logs mtcg-cadvisor --tail 50
```

### Node Exporter Métricas Vacías

```bash
# Verificar mounts
docker exec mtcg-node-exporter ls -la /host/proc

# Verificar que ve el host
docker exec mtcg-node-exporter cat /host/proc/meminfo
```

### PostgreSQL Exporter No Conecta

```bash
# Verificar string de conexión
docker exec mtcg-postgres-exporter env | grep DATA_SOURCE

# Probar conexión manual
docker exec mtcg-postgres-exporter psql $DATA_SOURCE_NAME -c "SELECT 1"

# Ver logs
docker logs mtcg-postgres-exporter --tail 50
```

## Alertas Relacionadas

Las alertas para infraestructura están en `prometheus/alerts.yml`:

```yaml
- alert: PostgresDown
  expr: up{job="postgres"} == 0
  for: 1m
  labels:
    severity: critical

- alert: PostgresTooManyConnections
  expr: pg_stat_activity_count > 80
  for: 5m
  labels:
    severity: warning
```

## Agregar Nuevo Exporter

1. Agregar servicio a `docker-compose.observability.yml`
2. Agregar target a `prometheus/prometheus.yml`
3. Crear dashboard en Grafana
4. Agregar alertas si es necesario
