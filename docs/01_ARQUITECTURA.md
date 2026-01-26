# Arquitectura MTCG

## Visión General

El sistema MTCG (Multi-TCG Card Collection Management) es una plataforma para gestionar colecciones de cartas de trading card games (Magic: The Gathering, Pokémon, Yu-Gi-Oh!, etc.).

## Arquitectura de Alto Nivel

```
┌─────────────────────────────────────────────────────────────────────────┐
│                              CLIENTES                                    │
│                    (Web App, Mobile App, CLI)                           │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│                           BFF API Gateway                                │
│                    (Autenticación, Rate Limiting)                        │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                    ┌───────────────┼───────────────┐
                    ▼               ▼               ▼
            ┌─────────────┐ ┌─────────────┐ ┌─────────────┐
            │   Ingest    │ │   Library   │ │ Deckbuilder │
            │   Service   │ │   Service   │ │   Service   │
            └─────────────┘ └─────────────┘ └─────────────┘
                    │               │               │
                    └───────────────┼───────────────┘
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│                         NATS JetStream                                   │
│              (Mensajería Event-Driven, Streams, Consumers)              │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                    ┌───────────────┼───────────────┐
                    ▼               ▼               ▼
            ┌─────────────┐ ┌─────────────┐ ┌─────────────┐
            │   Catalog   │ │   Vector    │ │   Search    │
            │   Service   │ │   Indexer   │ │   Service   │
            └─────────────┘ └─────────────┘ └─────────────┘
                    │               │               │
                    └───────────────┼───────────────┘
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│                     PostgreSQL + pgvector                                │
│                  (Datos relacionales + Búsqueda semántica)              │
└─────────────────────────────────────────────────────────────────────────┘
```

## Componentes Actuales

### 1. Infraestructura (`mtcg-infra/`)

Contenedores Docker que proveen la base del sistema:

| Componente | Tecnología | Puerto | Propósito |
|------------|------------|--------|-----------|
| Message Broker | NATS JetStream | 4222, 8222 | Comunicación event-driven entre servicios |
| Base de Datos | PostgreSQL 16 + pgvector | 5432 | Persistencia y búsqueda vectorial |

### 2. Esquemas de Eventos (`mtcg-events/`)

Paquete Python compartido con modelos Pydantic v2 para todos los eventos y comandos del sistema. Garantiza consistencia en los contratos entre microservicios.

## Flujo de Datos Principal

```
1. Usuario escanea/importa cartas
         │
         ▼
2. BFF recibe petición → Publica cmd.ingest.submit.v1
         │
         ▼
3. Ingest Service valida → Publica evt.ingest.accepted.v1
         │
         ▼
4. Catalog Service resuelve cartas → Publica evt.catalog.resolved.v1
         │
         ▼
5. Library Service añade a colección → Publica evt.library.item_added.v1
         │
         ▼
6. Vector Indexer genera embeddings → Publica evt.vector.indexed.v1
         │
         ▼
7. Search Service actualiza índices → Listo para búsquedas
```

## Patrones Clave

### Event-Driven Architecture

Los servicios se comunican exclusivamente mediante eventos a través de NATS JetStream:
- **Comandos (`cmd.*`)**: Solicitudes de acción (ej: "ingesta estas cartas")
- **Eventos (`evt.*`)**: Hechos ocurridos (ej: "carta fue resuelta")
- **Sistema (`sys.*`)**: Eventos técnicos (ej: "health check")

### Multi-Tenancy

Todos los datos están segregados por `tenant_id`. Cada query filtra por tenant.

### Idempotencia

Todas las operaciones aceptan `idempotency_key` para garantizar que procesar el mismo mensaje múltiples veces produce el mismo resultado.

### Outbox Pattern

Las escrituras a base de datos y publicación de eventos ocurren en una sola transacción para garantizar consistencia.

## Próximos Pasos

1. **Poblar Catálogo**: Importar cartas desde Scryfall API
2. **Ingest Service**: Primer microservicio para aceptar cartas
3. **Catalog Service**: Resolución de nombres a cartas específicas
4. **Library Service**: Gestión de colecciones de usuarios
