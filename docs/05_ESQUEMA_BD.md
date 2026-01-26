# Esquema de Base de Datos

## Diagrama de Entidades

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              CORE                                            │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌──────────────┐         ┌──────────────────┐         ┌──────────────────┐ │
│  │    tenant    │         │       game       │         │   game_format    │ │
│  ├──────────────┤         ├──────────────────┤         ├──────────────────┤ │
│  │ id           │         │ id               │────────▶│ id               │ │
│  │ code         │         │ code (mtg)       │         │ game_id          │ │
│  │ name         │         │ name             │         │ code (commander) │ │
│  │ settings     │         │ is_active        │         │ constraints      │ │
│  └──────────────┘         └──────────────────┘         └──────────────────┘ │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────┐
│                            CATALOG                                           │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌──────────────────────┐         ┌────────────────────────┐                │
│  │    catalog_item      │         │ catalog_item_external_id│                │
│  ├──────────────────────┤         ├────────────────────────┤                │
│  │ id                   │────────▶│ catalog_item_id        │                │
│  │ game_id              │         │ source (scryfall)      │                │
│  │ canonical_name       │         │ external_id            │                │
│  │ set_code             │         └────────────────────────┘                │
│  │ collector_number     │                                                    │
│  │ rarity               │         ┌────────────────────────┐                │
│  │ type_line            │         │   catalog_embedding    │                │
│  │ oracle_text          │────────▶├────────────────────────┤                │
│  │ mana_cost            │         │ catalog_item_id        │                │
│  │ attributes (jsonb)   │         │ embedding (vector)     │                │
│  │ image_uri            │         │ embedding_model        │                │
│  └──────────────────────┘         │ filters (jsonb)        │                │
│                                   └────────────────────────┘                │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────┐
│                            LIBRARY                                           │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌──────────────────────┐         ┌────────────────────────┐                │
│  │    user_library      │         │   library_location     │                │
│  ├──────────────────────┤         ├────────────────────────┤                │
│  │ id                   │────────▶│ library_id             │                │
│  │ tenant_id            │         │ name                   │                │
│  │ user_id              │         │ description            │                │
│  │ name                 │         └────────────────────────┘                │
│  └──────────────────────┘                   │                               │
│           │                                 │                               │
│           ▼                                 ▼                               │
│  ┌──────────────────────┐         ┌────────────────────────┐                │
│  │    library_item      │         │  library_item_audit    │                │
│  ├──────────────────────┤         ├────────────────────────┤                │
│  │ id                   │         │ library_item_id        │                │
│  │ library_id           │────────▶│ action                 │                │
│  │ catalog_item_id      │         │ delta (jsonb)          │                │
│  │ quantity             │         │ actor                  │                │
│  │ condition            │         │ occurred_at            │                │
│  │ language             │         └────────────────────────┘                │
│  │ is_foil              │                                                    │
│  │ location_id          │                                                    │
│  │ tags[]               │                                                    │
│  │ purchase_price       │                                                    │
│  └──────────────────────┘                                                    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────┐
│                           INGESTION                                          │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌──────────────────────┐         ┌────────────────────────┐                │
│  │     ingestion        │         │    ingestion_item      │                │
│  ├──────────────────────┤         ├────────────────────────┤                │
│  │ id                   │────────▶│ ingestion_id           │                │
│  │ tenant_id            │         │ item_index             │                │
│  │ user_id              │         │ raw_text               │                │
│  │ source               │         │ quantity               │                │
│  │ raw_payload (jsonb)  │         │ status                 │                │
│  │ status               │         │ catalog_item_id        │                │
│  │ correlation_id       │         │ candidates (jsonb)     │                │
│  └──────────────────────┘         └────────────────────────┘                │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────┐
│                              DECK                                            │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌──────────────────────┐         ┌────────────────────────┐                │
│  │        deck          │         │      deck_card         │                │
│  ├──────────────────────┤         ├────────────────────────┤                │
│  │ id                   │────────▶│ deck_id                │                │
│  │ tenant_id            │         │ catalog_item_id        │                │
│  │ user_id              │         │ quantity               │                │
│  │ game_id              │         │ zone (main/sideboard)  │                │
│  │ format_id            │         │ category               │                │
│  │ name                 │         │ is_owned               │                │
│  │ commander_id         │         └────────────────────────┘                │
│  │ is_generated         │                                                    │
│  └──────────────────────┘                                                    │
│                                                                              │
│  ┌──────────────────────┐                                                    │
│  │deck_generation_request│                                                   │
│  ├──────────────────────┤                                                    │
│  │ id                   │                                                    │
│  │ tenant_id            │                                                    │
│  │ game_id, format_id   │                                                    │
│  │ strategy             │                                                    │
│  │ constraints (jsonb)  │                                                    │
│  │ status               │                                                    │
│  │ deck_id (resultado)  │                                                    │
│  └──────────────────────┘                                                    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────┐
│                             OUTBOX                                           │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌──────────────────────┐         ┌────────────────────────┐                │
│  │    outbox_event      │         │   processed_event      │                │
│  ├──────────────────────┤         ├────────────────────────┤                │
│  │ id                   │         │ event_id               │                │
│  │ topic                │         │ consumer_name          │                │
│  │ event_id             │         │ processed_at           │                │
│  │ event_type           │         └────────────────────────┘                │
│  │ payload (jsonb)      │                                                    │
│  │ published_at         │                                                    │
│  │ retry_count          │                                                    │
│  └──────────────────────┘                                                    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Tablas Detalladas

### game

Juegos de cartas soportados.

| Columna | Tipo | Descripción |
|---------|------|-------------|
| id | UUID | Primary key |
| code | VARCHAR(20) | Código único (mtg, pokemon, yugioh) |
| name | VARCHAR(100) | Nombre completo |
| is_active | BOOLEAN | Si está activo |

**Datos iniciales:**
- `mtg` - Magic: The Gathering

### game_format

Formatos de juego.

| Columna | Tipo | Descripción |
|---------|------|-------------|
| id | UUID | Primary key |
| game_id | UUID | FK a game |
| code | VARCHAR(50) | Código (standard, commander) |
| name | VARCHAR(100) | Nombre |
| constraints | JSONB | Restricciones del formato |

**Datos iniciales (MTG):**
- Standard, Modern, Legacy, Vintage, Commander, Pioneer, Pauper

### catalog_item

Cartas del catálogo global (todas las cartas conocidas).

| Columna | Tipo | Descripción |
|---------|------|-------------|
| id | UUID | Primary key |
| game_id | UUID | FK a game |
| canonical_name | VARCHAR(300) | Nombre de la carta |
| set_code | VARCHAR(20) | Código del set (A25) |
| collector_number | VARCHAR(20) | Número de colección |
| rarity | VARCHAR(20) | Rareza |
| type_line | VARCHAR(300) | Línea de tipo |
| oracle_text | TEXT | Texto de reglas |
| mana_cost | VARCHAR(100) | Costo de maná |
| cmc | DECIMAL | Costo convertido |
| attributes | JSONB | Atributos específicos del juego |
| image_uri | TEXT | URL de imagen |

**Unique:** `(game_id, set_code, collector_number)`

### catalog_embedding

Embeddings vectoriales para búsqueda semántica.

| Columna | Tipo | Descripción |
|---------|------|-------------|
| id | UUID | Primary key |
| catalog_item_id | UUID | FK a catalog_item (1:1) |
| embedding | vector(1536) | Vector de embedding |
| embedding_model | VARCHAR(100) | Modelo usado |
| filters | JSONB | Filtros pre-computados |

**Índice HNSW** para búsqueda aproximada de vecinos cercanos.

### user_library

Colecciones de usuarios.

| Columna | Tipo | Descripción |
|---------|------|-------------|
| id | UUID | Primary key |
| tenant_id | UUID | FK a tenant |
| user_id | VARCHAR(200) | ID externo del usuario |
| name | VARCHAR(200) | Nombre de la colección |

**Unique:** `(tenant_id, user_id)`

### library_item

Cartas en la colección del usuario.

| Columna | Tipo | Descripción |
|---------|------|-------------|
| id | UUID | Primary key |
| library_id | UUID | FK a user_library |
| catalog_item_id | UUID | FK a catalog_item |
| quantity | INTEGER | Cantidad |
| condition | VARCHAR(20) | Estado físico |
| language | VARCHAR(10) | Idioma |
| is_foil | BOOLEAN | Es foil |
| location_id | UUID | FK a library_location |
| tags | TEXT[] | Etiquetas |
| purchase_price | DECIMAL | Precio de compra |

**Unique:** `(library_id, catalog_item_id, condition, language, is_foil, location_id)`

### outbox_event

Tabla outbox para publicación confiable de eventos.

| Columna | Tipo | Descripción |
|---------|------|-------------|
| id | UUID | Primary key |
| topic | VARCHAR(200) | Subject de NATS |
| event_id | UUID | ID del evento |
| event_type | VARCHAR(200) | Tipo de evento |
| payload | JSONB | Contenido del evento |
| published_at | TIMESTAMPTZ | Cuándo se publicó (NULL = pendiente) |
| retry_count | INTEGER | Intentos de publicación |

## Índices Importantes

```sql
-- Búsqueda de cartas por nombre (fuzzy)
CREATE INDEX idx_catalog_item_name_trgm ON catalog_item
  USING gin(canonical_name gin_trgm_ops);

-- Búsqueda vectorial (HNSW)
CREATE INDEX idx_catalog_embedding_vector ON catalog_embedding
  USING hnsw (embedding vector_cosine_ops);

-- Cartas del usuario
CREATE INDEX idx_library_item_catalog ON library_item(library_id, catalog_item_id);

-- Eventos pendientes de publicar
CREATE INDEX idx_outbox_unpublished ON outbox_event(occurred_at)
  WHERE published_at IS NULL;
```

## Queries Útiles

```sql
-- Ver todas las tablas
\dt

-- Estructura de una tabla
\d+ catalog_item

-- Cartas en una colección
SELECT ci.canonical_name, li.quantity, li.condition
FROM library_item li
JOIN catalog_item ci ON ci.id = li.catalog_item_id
WHERE li.library_id = '...';

-- Eventos pendientes de publicar
SELECT * FROM outbox_event WHERE published_at IS NULL;

-- Limpiar eventos publicados antiguos
SELECT cleanup_old_outbox_events(7);  -- más de 7 días
```
