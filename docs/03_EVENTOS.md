# Sistema de Eventos MTCG

## Paquete `mtcg-events`

Paquete Python que define todos los esquemas de eventos del sistema usando Pydantic v2.

**Ubicación:** `/home/desarrollador/mtcg-events/`

## Instalación

```bash
cd /home/desarrollador/mtcg-events

# Crear entorno virtual
python3 -m venv .venv
source .venv/bin/activate

# Instalar en modo desarrollo
pip install -e ".[dev]"

# Verificar instalación
python -c "from mtcg_events import EventEnvelope; print('OK')"
```

## Estructura del Envelope

Todos los eventos siguen el mismo envelope base:

```python
from mtcg_events import EventEnvelope

envelope = EventEnvelope(
    event_id=uuid4(),                    # ID único del evento
    event_type="evt.ingest.accepted.v1", # Tipo (patrón: category.domain.action.version)
    schema_version=1,                    # Versión del schema del payload
    occurred_at=datetime.now(UTC),       # Timestamp UTC
    producer="ingest-service",           # Servicio que produjo el evento
    tenant_id="tenant-123",              # ID del tenant (multi-tenancy)
    user_id="user-456",                  # ID del usuario (opcional)
    correlation_id="corr-789",           # Para trazar flujos relacionados
    idempotency_key="idem-001",          # Para idempotencia
    payload={...}                        # Datos específicos del evento
)
```

## Convención de Nombres

```
{category}.{domain}.{action}.v{version}
```

| Categoría | Prefijo | Uso |
|-----------|---------|-----|
| Comandos | `cmd.` | Solicitudes de acción |
| Eventos | `evt.` | Hechos ocurridos |
| Sistema | `sys.` | Eventos técnicos |

**Ejemplos:**
- `cmd.ingest.submit.v1` - Comando para enviar ingesta
- `evt.catalog.resolved.v1` - Evento: carta fue resuelta
- `sys.health.check.v1` - Health check del sistema

## Tipos Compartidos

```python
from mtcg_events import (
    IngestionSource,   # scan, csv, import, paste
    CardCondition,     # mint, near_mint, lightly_played, played, heavily_played, damaged
    ResolutionReason,  # ambiguous, not_found, __REDACTADO_AUTHORIZATION__
    RemovalReason,     # user_action, system_cleanup
    TCGType,           # mtg, pokemon, yugioh
    DeckFormat,        # standard, modern, commander, etc.
)
```

## Comandos Disponibles

### IngestSubmitCommand

Solicitud para ingestar cartas al sistema.

```python
from mtcg_events import IngestSubmitCommand, IngestItemPayload, IngestionSource
from uuid import uuid4

cmd = IngestSubmitCommand(
    batch_id=uuid4(),
    source=IngestionSource.SCAN,
    tcg="mtg",
    items=[
        IngestItemPayload(raw_text="Lightning Bolt", quantity=4),
        IngestItemPayload(raw_text="Mountain", quantity=20),
    ]
)

# Convertir a payload para el envelope
payload = cmd.to_payload()
```

### LibraryUpsertItemCommand

Añadir o actualizar carta en la librería del usuario.

```python
from mtcg_events import LibraryUpsertItemCommand, CardCondition
from uuid import uuid4

cmd = LibraryUpsertItemCommand(
    card_id=uuid4(),
    catalog_card_id="scryfall-abc123",
    quantity=4,
    condition=CardCondition.NEAR_MINT,
    is_foil=True,
    language="en"
)
```

### DeckGenerateCommand

Solicitar generación de mazo con IA.

```python
from mtcg_events import DeckGenerateCommand, DeckConstraints, TCGType, DeckFormat
from uuid import uuid4

cmd = DeckGenerateCommand(
    request_id=uuid4(),
    tcg=TCGType.MTG,
    format=DeckFormat.COMMANDER,
    strategy="aggro",
    commander_id="scryfall-commander-id",
    constraints=DeckConstraints(
        max_budget=500.0,
        use_owned_only=True
    )
)
```

## Eventos Disponibles

### Dominio: Ingest

```python
from mtcg_events import IngestAcceptedEvent, IngestFailedEvent

# Crear evento de ingesta aceptada
event = IngestAcceptedEvent.create(
    event_id=uuid4(),
    occurred_at=datetime.now(UTC),
    tenant_id="tenant-123",
    user_id="user-456",
    correlation_id="corr-789",
    idempotency_key="idem-001",
    batch_id=uuid4(),
    source=IngestionSource.SCAN,
    item_count=5
)
```

### Dominio: Catalog

```python
from mtcg_events import (
    CatalogResolvedEvent,
    CatalogUnresolvedEvent,
    CatalogFailedEvent,
    ResolvedCardInfo,
    CandidateCard
)

# Carta resuelta exitosamente
card_info = ResolvedCardInfo(
    catalog_card_id="scryfall-abc123",
    name="Lightning Bolt",
    set_code="A25",
    set_name="Masters 25",
    collector_number="141",
    tcg="mtg",
    rarity="uncommon"
)

event = CatalogResolvedEvent.create(
    event_id=uuid4(),
    occurred_at=datetime.now(UTC),
    tenant_id="tenant-123",
    user_id="user-456",
    correlation_id="corr-789",
    idempotency_key="idem-001",
    batch_id=uuid4(),
    item_index=0,
    raw_text="Lightning Bolt",
    quantity=4,
    card_info=card_info
)
```

### Dominio: Library

```python
from mtcg_events import (
    LibraryItemAddedEvent,
    LibraryItemUpdatedEvent,
    LibraryItemRemovedEvent
)

# Carta añadida a la colección
event = LibraryItemAddedEvent.create(
    event_id=uuid4(),
    occurred_at=datetime.now(UTC),
    tenant_id="tenant-123",
    user_id="user-456",
    correlation_id="corr-789",
    idempotency_key="idem-001",
    item_id=uuid4(),
    catalog_card_id="scryfall-abc123",
    card_name="Lightning Bolt",
    quantity=4,
    condition=CardCondition.NEAR_MINT
)
```

### Dominio: Vector

```python
from mtcg_events import VectorIndexedEvent, VectorFailedEvent

# Embedding generado
event = VectorIndexedEvent.create(
    event_id=uuid4(),
    occurred_at=datetime.now(UTC),
    tenant_id="tenant-123",
    correlation_id="corr-789",
    idempotency_key="idem-001",
    catalog_card_id="scryfall-abc123",
    card_name="Lightning Bolt",
    embedding_model="text-embedding-3-small",
    embedding_dimensions=1536
)
```

### Dominio: Deck

```python
from mtcg_events import DeckGeneratedEvent, DeckFailedEvent, DeckCard

# Mazo generado
main_deck = [
    DeckCard(catalog_card_id="id1", card_name="Lightning Bolt", quantity=4, category="spell"),
    DeckCard(catalog_card_id="id2", card_name="Mountain", quantity=20, category="land"),
]

event = DeckGeneratedEvent.create(
    event_id=uuid4(),
    occurred_at=datetime.now(UTC),
    tenant_id="tenant-123",
    user_id="user-456",
    correlation_id="corr-789",
    idempotency_key="idem-001",
    request_id=uuid4(),
    deck_id=uuid4(),
    deck_name="Mono Red Burn",
    tcg=TCGType.MTG,
    format=DeckFormat.MODERN,
    main_deck=main_deck
)
```

## Serialización

Todos los modelos serializan a JSON compatible con NATS:

```python
# Serializar a JSON
json_str = event.model_dump_json()

# Deserializar
restored = IngestAcceptedEvent.model_validate_json(json_str)
```

## Tests

```bash
cd /home/desarrollador/mtcg-events
source .venv/bin/activate
pytest tests/ -v
```

## Inmutabilidad

Los eventos son inmutables (frozen). Una vez creados, no se pueden modificar:

```python
event = IngestAcceptedEvent.create(...)
event.tenant_id = "otro"  # ❌ Raises ValidationError
```

Esto refleja que los eventos representan hechos que ya ocurrieron.
