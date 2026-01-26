# Infraestructura MTCG

## Requisitos

- Docker Engine 20.10+
- Docker Compose v2+
- ~500MB de espacio en disco

## Inicio Rápido

```bash
cd /home/desarrollador/mtcg-infra

# Levantar todos los servicios
docker compose up -d

# Verificar estado
docker compose ps

# Ver logs en tiempo real
docker compose logs -f
```

## Servicios

### NATS JetStream

Message broker para comunicación event-driven.

| Puerto | Protocolo | Uso |
|--------|-----------|-----|
| 4222 | NATS | Conexiones de clientes |
| 8222 | HTTP | Monitoreo y métricas |

**Conexión:**
```
__REDACTADO_NATS_USER_PASS__//localhost:4222
```

**Monitoreo:**
```
http://localhost:8222
http://localhost:8222/jsz    # JetStream info
http://localhost:8222/varz   # Variables del servidor
```

### PostgreSQL + pgvector

Base de datos relacional con extensión para búsqueda vectorial.

| Puerto | Protocolo | Uso |
|--------|-----------|-----|
| 5432 | PostgreSQL | Conexiones de clientes |

**Conexión:**
```
Host:     localhost
Puerto:   5432
Database: mtcg
Usuario:  mtcg
Password: __REDACTADO_CLAVE_EN_DATABASE_URL__
```

**Connection String:**
```
postgresql://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg
```

## NATS Streams

El sistema usa 4 streams de JetStream:

| Stream | Subjects | Retención | Propósito |
|--------|----------|-----------|-----------|
| `S_CMD` | `cmd.>` | WorkQueue, 24h | Comandos (solicitudes de trabajo) |
| `S_EVT` | `evt.>` | Limits, 7 días | Eventos de negocio |
| `S_SYS` | `sys.>` | Limits, 7 días | Eventos de sistema |
| `S_DLQ` | `dlq.>` | Limits, 30 días | Dead Letter Queue |

### Verificar Streams

```bash
# Listar streams
docker run --rm --network mtcg-infra_default natsio/nats-box \
  nats stream list -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222

# Info de un stream específico
docker run --rm --network mtcg-infra_default natsio/nats-box \
  nats stream info S_EVT -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222
```

### Publicar Mensaje de Prueba

```bash
docker run --rm --network mtcg-infra_default natsio/nats-box \
  nats pub "evt.test.hello.v1" '{"message": "Hello MTCG!"}' \
  -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222
```

### Suscribirse a Eventos

```bash
# Escuchar todos los eventos
docker run --rm --network mtcg-infra_default natsio/nats-box \
  nats sub "evt.>" -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222
```

## Esquema de Base de Datos

### Extensiones Habilitadas

| Extensión | Propósito |
|-----------|-----------|
| `vector` | Búsqueda por similitud vectorial (pgvector) |
| `uuid-ossp` | Generación de UUIDs |
| `pg_trgm` | Búsqueda fuzzy por trigramas |

### Tablas Principales

```
┌─────────────────────┐     ┌─────────────────────┐
│       game          │     │     game_format     │
│  (mtg, pokemon...)  │────▶│ (standard, modern)  │
└─────────────────────┘     └─────────────────────┘
          │
          ▼
┌─────────────────────┐     ┌─────────────────────┐
│   catalog_item      │────▶│ catalog_embedding   │
│  (cartas globales)  │     │   (vectores)        │
└─────────────────────┘     └─────────────────────┘
          │
          ▼
┌─────────────────────┐     ┌─────────────────────┐
│   user_library      │────▶│   library_item      │
│  (colecciones)      │     │ (cartas del usuario)│
└─────────────────────┘     └─────────────────────┘
```

### Conectar y Explorar

```bash
# Conectar con psql
docker exec -it mtcg-postgres psql -U mtcg -d mtcg

# Comandos útiles dentro de psql:
\dt                    # Listar tablas
\d+ catalog_item       # Describir tabla
SELECT * FROM game;    # Ver juegos
SELECT * FROM tenant;  # Ver tenants
```

### Datos Precargados

**Juegos:**
- `mtg` - Magic: The Gathering

**Formatos MTG:**
- Standard, Modern, Legacy, Vintage, Commander, Pioneer, Pauper

**Tenant:**
- `default` - Tenant de desarrollo

## Operaciones Comunes

### Reiniciar Servicios

```bash
docker compose restart
```

### Ver Logs de un Servicio

```bash
docker compose logs -f nats      # Solo NATS
docker compose logs -f postgres  # Solo PostgreSQL
```

### Detener Todo

```bash
docker compose down
```

### Reset Completo (Borra Datos)

```bash
docker compose down -v
docker compose up -d
```

### Recrear Streams de NATS

```bash
docker compose up nats-setup
```

## Troubleshooting

### PostgreSQL no acepta conexiones

```bash
# Verificar que está corriendo
docker compose ps

# Ver logs
docker compose logs postgres

# Verificar healthcheck
docker inspect mtcg-postgres | grep -A 10 Health
```

### NATS no tiene streams

```bash
# Re-ejecutar setup
docker compose rm -f nats-setup
docker compose up nats-setup
```

### Limpiar todo y empezar de nuevo

```bash
docker compose down -v --remove-orphans
docker compose up -d
```

## Variables de Entorno

Estas variables están configuradas en `docker-compose.yml`:

| Variable | Valor | Descripción |
|----------|-------|-------------|
| `POSTGRES_USER` | mtcg | Usuario de PostgreSQL |
| `POSTGRES_PASSWORD` | __REDACTADO_CLAVE_EN_DATABASE_URL__ | Contraseña (solo dev) |
| `POSTGRES_DB` | mtcg | Nombre de la base de datos |

> ⚠️ **Nota**: Las credenciales actuales son solo para desarrollo. En producción usar secrets apropiados.
