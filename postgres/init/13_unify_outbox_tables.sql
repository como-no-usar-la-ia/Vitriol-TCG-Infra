-- ===========================================
-- Migration: Unificar Outbox y Processed Events
-- ===========================================
--
-- Esta migración unifica las tablas duplicadas de outbox y processed_event
-- entre Catalog y Library services en una sola tabla con service_name.
--
-- Autor: Claude Code
-- Fecha: 2026-01-29
-- Versión: 1.0
--
-- ===========================================
-- TABLA DE CONTENIDOS
-- ===========================================
-- 1. Crear nuevas tablas unificadas
-- 2. Migrar datos desde tablas existentes
-- 3. Crear índices optimizados
-- 4. Crear función de limpieza
-- 5. Instrucciones de rollback
-- ===========================================

-- ===========================================
-- 1. NUEVAS TABLAS UNIFICADAS
-- ===========================================

-- -------------------------------------------
-- Outbox Events Unificado (todos los servicios)
-- -------------------------------------------
-- Esta tabla reemplaza: outbox_event, library_outbox_event
CREATE TABLE IF NOT EXISTS outbox_event_unified (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),

    -- Service identification
    service_name    VARCHAR(50) NOT NULL,        -- 'catalog', 'library', 'ingest', etc.

    -- Event envelope (campos completos de EventEnvelope)
    event_id        VARCHAR(100) NOT NULL,
    event_type      VARCHAR(255) NOT NULL,
    schema_version  INTEGER NOT NULL DEFAULT 1,
    occurred_at     TIMESTAMPTZ NOT NULL,
    producer        VARCHAR(255) NOT NULL DEFAULT 'mtcg-service',

    -- Routing y partitioning
    topic           VARCHAR(255) NOT NULL,        -- NATS subject
    partition_key   VARCHAR(255),                 -- tenant_id:user_id
    tenant_id       VARCHAR(100) NOT NULL,
    user_id         VARCHAR(200) NOT NULL,
    correlation_id  VARCHAR(100),
    idempotency_key VARCHAR(100),

    -- Event payload
    payload         JSONB NOT NULL,

    -- Publishing status
    published       BOOLEAN DEFAULT FALSE,
    published_at    TIMESTAMPTZ,
    retry_count     INTEGER DEFAULT 0,
    last_error      TEXT,
    last_attempt_at TIMESTAMPTZ,

    -- Timestamps
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW(),

    -- Constraints
    UNIQUE(service_name, event_id),
    CHECK (service_name IN ('catalog', 'library', 'ingest', 'search', 'bff', 'vector', 'deckbuilder'))
);

-- -------------------------------------------
-- Processed Events Unificado (todos los servicios)
-- -------------------------------------------
-- Esta tabla reemplaza: processed_event, library_processed_event
CREATE TABLE IF NOT EXISTS processed_event_unified (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),

    -- Service identification
    service_name    VARCHAR(50) NOT NULL,        -- 'catalog', 'library', etc.

    -- Event tracking
    event_id        VARCHAR(100) NOT NULL,
    consumer_name   VARCHAR(255) NOT NULL,
    processed_at    TIMESTAMPTZ DEFAULT NOW(),

    -- Constraints
    UNIQUE(service_name, event_id, consumer_name),
    CHECK (service_name IN ('catalog', 'library', 'ingest', 'search', 'bff', 'vector', 'deckbuilder'))
);

-- -------------------------------------------
-- Outbox Poison Unificado (todos los servicios)
-- -------------------------------------------
-- Esta tabla reemplaza: outbox_poison, library_outbox_poison
CREATE TABLE IF NOT EXISTS outbox_poison_unified (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),

    -- Service identification
    service_name    VARCHAR(50) NOT NULL,

    -- Original event info
    original_id     UUID NOT NULL,
    topic           VARCHAR(255) NOT NULL,
    event_id        VARCHAR(100) NOT NULL,
    event_type      VARCHAR(255) NOT NULL,
    payload         JSONB NOT NULL,

    -- Error info
    retry_count     INTEGER NOT NULL,
    last_error      TEXT,
    moved_at        TIMESTAMPTZ DEFAULT NOW(),

    CHECK (service_name IN ('catalog', 'library', 'ingest', 'search', 'bff', 'vector', 'deckbuilder'))
);

-- ===========================================
-- 2. MIGRACIÓN DE DATOS EXISTENTES
-- ===========================================

-- -------------------------------------------
-- Migrar outbox_event (catalog) a outbox_event_unified
-- -------------------------------------------
INSERT INTO outbox_event_unified (
    id, service_name, event_id, event_type, payload,
    published_at, retry_count, last_error, occurred_at, created_at,
    topic, partition_key
)
SELECT
    id,
    'catalog' as service_name,
    event_id::text,
    event_type,
    payload,
    published_at,
    retry_count,
    last_error,
    occurred_at,
    created_at,
    topic,
    partition_key
FROM outbox_event
ON CONFLICT (service_name, event_id) DO NOTHING;

-- -------------------------------------------
-- Migrar library_outbox_event a outbox_event_unified
-- -------------------------------------------
-- Migrar library_outbox_event a outbox_event_unified
-- -------------------------------------------
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'library_outbox_event') THEN
        INSERT INTO outbox_event_unified (
            service_name, event_id, event_type, schema_version, occurred_at, producer,
            topic, tenant_id, user_id, correlation_id, idempotency_key, payload,
            published, published_at, retry_count, last_error, created_at
        )
        SELECT
            'library' as service_name,
            event_id,
            event_type,
            schema_version,
            occurred_at,
            producer,
            event_type as topic,
            tenant_id,
            user_id,
            correlation_id,
            idempotency_key,
            payload,
            published,
            published_at,
            failed_attempts as retry_count,
            error_message as last_error,
            created_at
        FROM library_outbox_event
        ON CONFLICT (service_name, event_id) DO NOTHING;
        RAISE NOTICE 'Migrated library_outbox_event to outbox_event_unified';
    ELSE
        RAISE NOTICE 'library_outbox_event does not exist, skipping migration';
    END IF;
END $$;

-- -------------------------------------------
-- Migrar processed_event (catalog) a processed_event_unified
-- -------------------------------------------
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'processed_event') THEN
        INSERT INTO processed_event_unified (
            event_id, consumer_name, processed_at, service_name
        )
        SELECT
            event_id::text,
            consumer_name,
            processed_at,
            'catalog' as service_name
        FROM processed_event
        ON CONFLICT (service_name, event_id, consumer_name) DO NOTHING;
        RAISE NOTICE 'Migrated processed_event to processed_event_unified';
    ELSE
        RAISE NOTICE 'processed_event does not exist, skipping migration';
    END IF;
END $$;

-- -------------------------------------------
-- Migrar library_processed_event a processed_event_unified
-- -------------------------------------------
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'library_processed_event') THEN
        INSERT INTO processed_event_unified (
            event_id, consumer_name, processed_at, service_name
        )
        SELECT
            event_id,
            consumer_name,
            processed_at,
            'library' as service_name
        FROM library_processed_event
        ON CONFLICT (service_name, event_id, consumer_name) DO NOTHING;
        RAISE NOTICE 'Migrated library_processed_event to processed_event_unified';
    ELSE
        RAISE NOTICE 'library_processed_event does not exist, skipping migration';
    END IF;
END $$;

-- -------------------------------------------
-- Migrar outbox_poison a outbox_poison_unified
-- -------------------------------------------
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'outbox_poison') THEN
        INSERT INTO outbox_poison_unified (
            id, service_name, original_id, topic, event_id, event_type,
            payload, retry_count, last_error, moved_at
        )
        SELECT
            id,
            'catalog' as service_name,
            original_id,
            topic,
            event_id::text,
            event_type,
            payload,
            retry_count,
            last_error,
            moved_at
        FROM outbox_poison
        ON CONFLICT DO NOTHING;
        RAISE NOTICE 'Migrated outbox_poison to outbox_poison_unified';
    ELSE
        RAISE NOTICE 'outbox_poison does not exist, skipping migration';
    END IF;
END $$;

-- -------------------------------------------
-- Migrar library_outbox_poison a outbox_poison_unified
-- -------------------------------------------
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'library_outbox_poison') THEN
        INSERT INTO outbox_poison_unified (
            service_name, original_id, topic, event_id, event_type,
            payload, retry_count, last_error
        )
        SELECT
            'library' as service_name,
            id as original_id,
            event_type as topic,
            event_id,
            event_type,
            payload,
            failed_attempts as retry_count,
            error_message as last_error
        FROM library_outbox_poison
        ON CONFLICT DO NOTHING;
        RAISE NOTICE 'Migrated library_outbox_poison to outbox_poison_unified';
    ELSE
        RAISE NOTICE 'library_outbox_poison does not exist, skipping migration';
    END IF;
END $$;

-- ===========================================
-- 3. ÍNDICES OPTIMIZADOS
-- ===========================================

-- -------------------------------------------
-- Índices para outbox_event_unified
-- -------------------------------------------

-- Índice principal para publisher: encontrar eventos no publicados
CREATE INDEX idx_outbox_unified_unpublished
    ON outbox_event_unified(occurred_at)
    WHERE published = FALSE;

-- Índice para limpieza de eventos antiguos ya publicados
CREATE INDEX idx_outbox_unified_published
    ON outbox_event_unified(published_at)
    WHERE published = TRUE;

-- Índice compuesto para queries multi-tenant
CREATE INDEX idx_outbox_unified_tenant_user
    ON outbox_event_unified(tenant_id, user_id, occurred_at DESC);

-- Índice por servicio para particionamiento lógico
CREATE INDEX idx_outbox_unified_service
    ON outbox_event_unified(service_name, occurred_at DESC);

-- Índice para búsqueda por correlation_id (debugging)
CREATE INDEX idx_outbox_unified_correlation
    ON outbox_event_unified(correlation_id)
    WHERE correlation_id IS NOT NULL;

-- Índice para idempotency_key lookup
CREATE INDEX idx_outbox_unified_idempotency
    ON outbox_event_unified(idempotency_key)
    WHERE idempotency_key IS NOT NULL;

-- -------------------------------------------
-- Índices para processed_event_unified
-- -------------------------------------------

-- Índice para verificar si un evento fue procesado
CREATE INDEX idx_processed_unified_lookup
    ON processed_event_unified(service_name, event_id, consumer_name, processed_at DESC);

-- Índice para limpieza de eventos antiguos
CREATE INDEX idx_processed_unified_cleanup
    ON processed_event_unified(processed_at DESC);

-- -------------------------------------------
-- Índices para outbox_poison_unified
-- -------------------------------------------

-- Índice principal para consultar poison events
CREATE INDEX idx_poison_unified_service_moved
    ON outbox_poison_unified(service_name, moved_at DESC);

-- Índice para buscar por event_id
CREATE INDEX idx_poison_unified_event_id
    ON outbox_poison_unified(event_id);

-- ===========================================
-- 4. FUNCIONES DE UTILIDAD
-- ===========================================

-- -------------------------------------------
-- Función mejorada de limpieza de outbox antiguo
-- -------------------------------------------
CREATE OR REPLACE FUNCTION cleanup_old_outbox_events_unified(
    retention_days INTEGER DEFAULT 7,
    service_name_filter VARCHAR DEFAULT NULL
)
RETURNS INTEGER AS $$
DECLARE
    deleted_count INTEGER;
BEGIN
    DELETE FROM outbox_event_unified
    WHERE published = TRUE
      AND published_at < NOW() - (retention_days || ' days')::INTERVAL
      AND (service_name_filter IS NULL OR service_name = service_name_filter);

    GET DIAGNOSTICS deleted_count = ROW_COUNT;
    RETURN deleted_count;
END;
$$ LANGUAGE plpgsql;

-- -------------------------------------------
-- Función para limpiar processed_events antiguos
-- -------------------------------------------
CREATE OR REPLACE FUNCTION cleanup_old_processed_events(
    retention_days INTEGER DEFAULT 30,
    service_name_filter VARCHAR DEFAULT NULL
)
RETURNS INTEGER AS $$
DECLARE
    deleted_count INTEGER;
BEGIN
    DELETE FROM processed_event_unified
    WHERE processed_at < NOW() - (retention_days || ' days')::INTERVAL
      AND (service_name_filter IS NULL OR service_name = service_name_filter);

    GET DIAGNOSTICS deleted_count = ROW_COUNT;
    RETURN deleted_count;
END;
$$ LANGUAGE plpgsql;

-- -------------------------------------------
-- Función para limpiar poison events antiguos
-- -------------------------------------------
CREATE OR REPLACE FUNCTION cleanup_old_poison_events(
    retention_days INTEGER DEFAULT 90,
    service_name_filter VARCHAR DEFAULT NULL
)
RETURNS INTEGER AS $$
DECLARE
    deleted_count INTEGER;
BEGIN
    DELETE FROM outbox_poison_unified
    WHERE moved_at < NOW() - (retention_days || ' days')::INTERVAL
      AND (service_name_filter IS NULL OR service_name = service_name_filter);

    GET DIAGNOSTICS deleted_count = ROW_COUNT;
    RETURN deleted_count;
END;
$$ LANGUAGE plpgsql;

-- -------------------------------------------
-- Vista para estadísticas de outbox por servicio
-- --------------------------------===========
CREATE OR REPLACE VIEW v_outbox_stats_by_service AS
SELECT
    service_name,
    COUNT(*) as total_events,
    COUNT(*) FILTER (WHERE published = FALSE) as pending_events,
    COUNT(*) FILTER (WHERE published = TRUE) as published_events,
    COUNT(*) FILTER (WHERE retry_count > 0) as retried_events,
    COUNT(*) FILTER (WHERE last_error IS NOT NULL) as failed_events,
    MAX(occurred_at) as last_event_at,
    MAX(published_at) FILTER (WHERE published = TRUE) as last_published_at
FROM outbox_event_unified
GROUP BY service_name
ORDER BY service_name;

-- ===========================================
-- 5. ROLLBACK INSTRUCTIONS
-- ===========================================
--
-- Si necesitas revertir esta migración:
--
-- 1. Eliminar tablas unificadas:
--    DROP TABLE IF EXISTS outbox_poison_unified CASCADE;
--    DROP TABLE IF EXISTS processed_event_unified CASCADE;
--    DROP TABLE IF EXISTS outbox_event_unified CASCADE;
--
-- 2. Los datos originales permanecen en las tablas antiguas
--    (outbox_event, library_outbox_event, etc.)
--
-- 3. Eliminar vistas y funciones nuevas:
--    DROP VIEW IF EXISTS v_outbox_stats_by_service;
--    DROP FUNCTION IF EXISTS cleanup_old_poison_events;
--    DROP FUNCTION IF EXISTS cleanup_old_processed_events;
--    DROP FUNCTION IF EXISTS cleanup_old_outbox_events_unified;
--
-- ===========================================

-- ===========================================
-- 6. SIGUIENTES PASOS (POST-MIGRACIÓN)
-- ===========================================
--
-- Después de ejecutar esta migración:
--
-- 1. VERIFICAR DATOS MIGRADOS:
--    SELECT service_name, COUNT(*) FROM outbox_event_unified GROUP BY service_name;
--    SELECT service_name, COUNT(*) FROM processed_event_unified GROUP BY service_name;
--
-- 2. ACTUALIZAR CÓDIGO DE AMBOS SERVICIOS:
--    - Catalog Service: Usar outbox_event_unified en lugar de outbox_event
--    - Library Service: Usar outbox_event_unified en lugar de library_outbox_event
--    - Actualizar modelos SQLAlchemy
--    - Actualizar repositories
--
-- 3. PROBAR CON DATOS REALES:
--    - Ejecutar tests de integración
--    - Verificar que consumers funcionan
--    - Verificar que outbox relay funciona
--
-- 4. UNA VEZ VERIFICADO (opcional - después de período de transición):
--    - Renombrar tablas antiguas con sufijo _backup
--    - Después de X días, eliminar tablas _backup
--
-- ===========================================
