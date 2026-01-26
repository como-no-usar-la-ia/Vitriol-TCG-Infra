# Guía Rápida MTCG

## Prerequisitos

- Docker y Docker Compose
- Python 3.11+
- Git

## 1. Levantar Infraestructura

```bash
cd /home/desarrollador/mtcg-infra
docker compose up -d
```

Verificar que todo esté corriendo:

```bash
docker compose ps
```

Deberías ver:
```
NAME            STATUS
mtcg-nats       Up (healthy)
mtcg-postgres   Up (healthy)
```

## 2. Instalar Paquete de Eventos

```bash
cd /home/desarrollador/mtcg-events

# Crear y activar entorno virtual
python3 -m venv .venv
source .venv/bin/activate

# Instalar
pip install -e ".[dev]"
```

## 3. Verificar Conexiones

### PostgreSQL

```bash
docker exec -it mtcg-postgres psql -U mtcg -d mtcg -c "SELECT * FROM game;"
```

Resultado esperado:
```
 code |         name
------+----------------------
 mtg  | Magic: The Gathering
```

### NATS

```bash
curl -s http://localhost:8222/jsz | python3 -m json.tool | head -20
```

Deberías ver información de JetStream con 4 streams.

## 4. Probar Eventos

```python
# test_evento.py
from datetime import datetime, UTC
from uuid import uuid4
from mtcg_events import IngestAcceptedEvent, IngestionSource

# Crear un evento
event = IngestAcceptedEvent.create(
    event_id=uuid4(),
    occurred_at=datetime.now(UTC),
    tenant_id="default",
    user_id="test-user",
    correlation_id=str(uuid4()),
    idempotency_key=str(uuid4()),
    batch_id=uuid4(),
    source=IngestionSource.PASTE,
    item_count=3
)

# Serializar a JSON (para enviar por NATS)
json_data = event.model_dump_json(indent=2)
print(json_data)
```

Ejecutar:
```bash
python test_evento.py
```

## 5. Publicar Evento en NATS

```bash
# Publicar un evento de prueba
docker run --rm --network mtcg-infra_default natsio/nats-box \
  nats pub "evt.test.hello.v1" \
  '{"message": "Hola desde MTCG!"}' \
  -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222
```

## 6. Suscribirse a Eventos

En una terminal:
```bash
# Escuchar todos los eventos
docker run --rm -it --network mtcg-infra_default natsio/nats-box \
  nats sub "evt.>" -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222
```

En otra terminal, publicar:
```bash
docker run --rm --network mtcg-infra_default natsio/nats-box \
  nats pub "evt.library.item_added.v1" \
  '{"card": "Lightning Bolt", "quantity": 4}' \
  -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222
```

## Comandos Útiles

### Infraestructura

```bash
# Estado
docker compose ps

# Logs
docker compose logs -f

# Reiniciar
docker compose restart

# Detener
docker compose down

# Reset completo
docker compose down -v && docker compose up -d
```

### Base de Datos

```bash
# Conectar
docker exec -it mtcg-postgres psql -U mtcg -d mtcg

# Ver tablas
\dt

# Ver formatos MTG
SELECT * FROM game_format;

# Salir
\q
```

### NATS

```bash
# Ver streams
docker run --rm --network mtcg-infra_default natsio/nats-box \
  nats stream list -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222

# Info de un stream
docker run --rm --network mtcg-infra_default natsio/nats-box \
  nats stream info S_EVT -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222
```

### Tests

```bash
cd /home/desarrollador/mtcg-events
source .venv/bin/activate
pytest tests/ -v
```

## Estructura de Directorios

```
/home/desarrollador/
├── mtcg-infra/           # Infraestructura Docker
│   ├── docker-compose.yml
│   ├── docs/             # Documentación
│   ├── nats/             # Scripts NATS
│   └── postgres/         # Scripts PostgreSQL
│
└── mtcg-events/          # Paquete de eventos Python
    ├── src/mtcg_events/
    │   ├── commands/     # Comandos (cmd.*)
    │   ├── events/       # Eventos (evt.*)
    │   ├── envelope.py   # Base envelope
    │   └── types.py      # Enums compartidos
    └── tests/
```

## Próximos Pasos

1. **Poblar catálogo**: Importar cartas de Scryfall
2. **Primer servicio**: Implementar Ingest Service
3. **Flujo completo**: Ingest → Catalog → Library
