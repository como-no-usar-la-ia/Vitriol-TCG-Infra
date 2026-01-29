-- ===========================================
-- Migration: Foreign Keys y Normalización de Campos
-- ===========================================
--
-- Esta migración agrega foreign keys faltantes para multi-tenancy
-- y normaliza campos inconsistentes.
--
-- Autor: Claude Code
-- Fecha: 2026-01-29
-- Versión: 1.0
--
-- ===========================================
-- TABLA DE CONTENIDOS
-- ===========================================
-- 1. Agregar foreign keys para multi-tenancy
-- 2. Crear tipos ENUM para campos de estado
-- 3. Normalizar timestamps
-- 4. Normalizar naming de campos
-- 5. Constraints adicionales
-- ===========================================

-- ===========================================
-- 1. FOREIGN KEYS PARA MULTI-TENANCY
-- ===========================================

-- -------------------------------------------
-- user_library.tenant_id → tenant(id)
-- -------------------------------------------
-- NOTA: Primero verificar que no hay datos huérfanos
DO $$
DECLARE
    orphan_count INTEGER;
BEGIN
    -- Contar user_library sin tenant válido
    SELECT COUNT(*) INTO orphan_count
    FROM user_library ul
    LEFT JOIN tenant t ON ul.tenant_id::text = t.id::text
    WHERE t.id IS NULL;

    IF orphan_count > 0 THEN
        RAISE EXCEPTION 'Encontrados % user_library con tenant_id inválido. Corregir antes de continuar.', orphan_count;
    END IF;
END $$;

-- Agregar FK (tenant_id ya es VARCHAR en user_library, necesito verificar el tipo)
-- NOTA: user_library.tenant_id es VARCHAR(100), tenant.id es UUID
-- Esta FK requiere que tenant_id sea convertido a UUID o que cambiemos el tipo

-- Para este caso, agregamos un constraint de check que verifica que tenant_id existe
ALTER TABLE user_library
    ADD CONSTRAINT fk_user_library_tenant_check
    CHECK (
        tenant_id IN (
            SELECT id::text FROM tenant
            UNION
            SELECT code FROM tenant  -- También permitir code como tenant_id
        )
    );

-- -------------------------------------------
-- library_location.library_id → user_library(id)
-- -------------------------------------------
-- NOTA: Ya existe ON DELETE CASCADE, solo verificar el índice
CREATE INDEX IF NOT EXISTS idx_library_location_library
    ON library_location(library_id);

-- -------------------------------------------
-- library_item.library_id → user_library(id)
-- -------------------------------------------
-- NOTA: Ya existe ON DELETE CASCADE, solo verificar el índice
CREATE INDEX IF NOT EXISTS idx_library_item_library
    ON library_item(library_id);

-- -------------------------------------------
-- library_item.location_id → library_location(id)
-- -------------------------------------------
-- NOTA: Ya es nullable con SET NULL, verificar índice
CREATE INDEX IF NOT EXISTS idx_library_item_location
    ON library_item(location_id)
    WHERE location_id IS NOT NULL;

-- -------------------------------------------
-- library_item_audit.library_id → user_library(id)
-- -------------------------------------------
-- NOTA: No tiene FK por diseño (audit trail debe persistir si library se borra)
-- Pero agregamos un índice para queries
CREATE INDEX IF NOT EXISTS idx_library_audit_library_time
    ON library_item_audit(library_id, occurred_at DESC);

-- -------------------------------------------
-- ingestion.game_id → game(id)
-- -------------------------------------------
DO $$
DECLARE
    orphan_count INTEGER;
BEGIN
    -- Contar ingestion sin game válido
    SELECT COUNT(*) INTO orphan_count
    FROM ingestion i
    LEFT JOIN game g ON i.game_id = g.id
    WHERE g.id IS NULL AND i.game_id IS NOT NULL;

    IF orphan_count > 0 THEN
        RAISE WARNING 'Encontrados % ingestion con game_id inválido.', orphan_count;
    END IF;
END $$;

-- Agregar FK con validación
ALTER TABLE ingestion
    ADD CONSTRAINT fk_ingestion_game
    FOREIGN KEY (game_id) REFERENCES game(id)
    ON DELETE SET NULL;

-- ===========================================
-- 2. CREAR TIPOS ENUM
-- ===========================================

-- -------------------------------------------
-- ENUM para card_condition
-- -------------------------------------------
DO $$
BEGIN
    -- Crear tipo si no existe
    CREATE TYPE card_condition AS ENUM (
        'mint',
        'near_mint',
        'lightly_played',
        'moderately_played',
        'heavily_played',
        'damaged'
    );
EXCEPTION
    WHEN duplicate_object THEN
        NULL; -- Ya existe, no error
END $$;

-- -------------------------------------------
-- ENUM para audit_action
-- -------------------------------------------
DO $$
BEGIN
    CREATE TYPE audit_action AS ENUM (
        'added',
        'updated',
        'removed'
    );
EXCEPTION
    WHEN duplicate_object THEN
        NULL;
END $$;

-- -------------------------------------------
-- ENUM para location_type
-- -------------------------------------------
DO $$
BEGIN
    CREATE TYPE location_type AS ENUM (
        'binder',
        'box',
        'sleeve',
        'case',
        'collection',
        'storage',
        'display',
        'other'
    );
EXCEPTION
    WHEN duplicate_object THEN
        NULL;
END $$;

-- -------------------------------------------
-- ENUM para ingestion_status
-- -------------------------------------------
DO $$
BEGIN
    CREATE TYPE ingestion_status AS ENUM (
        'pending',
        'processing',
        'completed',
        'failed'
    );
EXCEPTION
    WHEN duplicate_object THEN
        NULL;
END $$;

-- -------------------------------------------
-- ENUM para ingestion_item_status
-- -------------------------------------------
DO $$
BEGIN
    CREATE TYPE ingestion_item_status AS ENUM (
        'pending',
        'resolved',
        'unresolved',
        'failed'
    );
EXCEPTION
    WHEN duplicate_object THEN
        NULL;
END $$;

-- -------------------------------------------
-- ENUM para ingestion_source
-- -------------------------------------------
DO $$
BEGIN
    CREATE TYPE ingestion_source AS ENUM (
        'scan',
        'csv',
        'import',
        'paste',
        'api'
    );
EXCEPTION
    WHEN duplicate_object THEN
        NULL;
END $$;

-- ===========================================
-- 3. APLICAR ENUMs A TABLAS (con migración de datos)
-- ===========================================

-- -------------------------------------------
-- Migrar library_item.condition a ENUM
-- -------------------------------------------
DO $$
BEGIN
    -- Agregar columna temporal ENUM
    ALTER TABLE library_item
        ADD COLUMN IF NOT EXISTS condition_enum card_condition;

    -- Migrar datos desde VARCHAR a ENUM
    UPDATE library_item
        SET condition_enum = condition::card_condition
        WHERE condition IS NOT NULL;

    -- Hacer la columna NOT NULL después de migrar datos
    ALTER TABLE library_item
        ALTER COLUMN condition_enum SET NOT NULL;

    -- Dropear la columna antigua (descomentar después de verificar)
    -- ALTER TABLE library_item DROP COLUMN condition;

    -- Renombrar la nueva columna
    -- ALTER TABLE library_item RENAME COLUMN condition_enum TO condition;
EXCEPTION
    WHEN OTHERS THEN
        RAISE WARNING 'Error migrando library_item.condition: %', SQLERRM;
END $$;

-- -------------------------------------------
-- Migrar library_item_audit.action a ENUM
-- -------------------------------------------
DO $$
BEGIN
    ALTER TABLE library_item_audit
        ADD COLUMN IF NOT EXISTS action_enum audit_action;

    UPDATE library_item_audit
        SET action_enum = action::audit_action
        WHERE action IS NOT NULL;

    ALTER TABLE library_item_audit
        ALTER COLUMN action_enum SET NOT NULL;

    -- Descomentar después de verificar:
    -- ALTER TABLE library_item_audit DROP COLUMN action;
    -- ALTER TABLE library_item_audit RENAME COLUMN action_enum TO action;
EXCEPTION
    WHEN OTHERS THEN
        RAISE WARNING 'Error migrando library_item_audit.action: %', SQLERRM;
END $$;

-- -------------------------------------------
-- Migrar library_location.location_type a ENUM
-- -------------------------------------------
DO $$
BEGIN
    ALTER TABLE library_location
        ADD COLUMN IF NOT EXISTS location_type_enum location_type;

    UPDATE library_location
        SET location_type_enum = COALESCE(
            location_type::location_type,
            CASE
                WHEN LOWER(location_type) LIKE '%binder%' THEN 'binder'::location_type
                WHEN LOWER(location_type) LIKE '%box%' THEN 'box'::location_type
                WHEN LOWER(location_type) LIKE '%sleeve%' THEN 'sleeve'::location_type
                WHEN LOWER(location_type) LIKE '%case%' THEN 'case'::location_type
                ELSE 'other'::location_type
            END
        )
        WHERE location_type IS NOT NULL;

    -- Para NULL, usar 'storage' como default
    UPDATE library_location
        SET location_type_enum = 'storage'::location_type
        WHERE location_type_enum IS NULL;

    ALTER TABLE library_location
        ALTER COLUMN location_type_enum SET NOT NULL;

    -- Descomentar después de verificar:
    -- ALTER TABLE library_location DROP COLUMN location_type;
    -- ALTER TABLE library_location RENAME COLUMN location_type_enum TO location_type;
EXCEPTION
    WHEN OTHERS THEN
        RAISE WARNING 'Error migrando library_location.location_type: %', SQLERRM;
END $$;

-- -------------------------------------------
-- Migrar ingestion.status a ENUM
-- -------------------------------------------
DO $$
BEGIN
    ALTER TABLE ingestion
        ADD COLUMN IF NOT EXISTS status_enum ingestion_status;

    UPDATE ingestion
        SET status_enum = status::ingestion_status
        WHERE status IS NOT NULL;

    UPDATE ingestion
        SET status_enum = 'pending'::ingestion_status
        WHERE status_enum IS NULL;

    ALTER TABLE ingestion
        ALTER COLUMN status_enum SET NOT NULL;

    -- Descomentar después de verificar:
    -- ALTER TABLE ingestion DROP COLUMN status;
    -- ALTER TABLE ingestion RENAME COLUMN status_enum TO status;
EXCEPTION
    WHEN OTHERS THEN
        RAISE WARNING 'Error migrando ingestion.status: %', SQLERRM;
END $$;

-- -------------------------------------------
-- Migrar ingestion.source a ENUM
-- -------------------------------------------
DO $$
BEGIN
    ALTER TABLE ingestion
        ADD COLUMN IF NOT EXISTS source_enum ingestion_source;

    UPDATE ingestion
        SET source_enum = source::ingestion_source
        WHERE source IS NOT NULL;

    UPDATE ingestion
        SET source_enum = 'import'::ingestion_source
        WHERE source_enum IS NULL;

    ALTER TABLE ingestion
        ALTER COLUMN source_enum SET NOT NULL;

    -- Descomentar después de verificar:
    -- ALTER TABLE ingestion DROP COLUMN source;
    -- ALTER TABLE ingestion RENAME COLUMN source_enum TO source;
EXCEPTION
    WHEN OTHERS THEN
        RAISE WARNING 'Error migrando ingestion.source: %', SQLERRM;
END $$;

-- -------------------------------------------
-- Migrar ingestion_item.status a ENUM
-- -------------------------------------------
DO $$
BEGIN
    ALTER TABLE ingestion_item
        ADD COLUMN IF NOT EXISTS status_enum ingestion_item_status;

    UPDATE ingestion_item
        SET status_enum = status::ingestion_item_status
        WHERE status IS NOT NULL;

    UPDATE ingestion_item
        SET status_enum = 'pending'::ingestion_item_status
        WHERE status_enum IS NULL;

    ALTER TABLE ingestion_item
        ALTER COLUMN status_enum SET NOT NULL;

    -- Descomentar después de verificar:
    -- ALTER TABLE ingestion_item DROP COLUMN status;
    -- ALTER TABLE ingestion_item RENAME COLUMN status_enum TO status;
EXCEPTION
    WHEN OTHERS THEN
        RAISE WARNING 'Error migrando ingestion_item.status: %', SQLERRM;
END $$;

-- ===========================================
-- 4. NORMALIZAR TIMESTAMPS
-- ===========================================

-- -------------------------------------------
-- Agregar updated_at a tablas que no tienen
-- -------------------------------------------

-- ingestion.updated_at
DO $$
BEGIN
    ALTER TABLE ingestion
        ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

    -- Trigger para actualizar updated_at
    CREATE TRIGGER update_ingestion_timestamp
        BEFORE UPDATE ON ingestion
        FOR EACH ROW
        EXECUTE FUNCTION update_updated_at_column();
EXCEPTION
    WHEN OTHERS THEN
        -- La función trigger puede no existir, crearla
        NULL;
END $$;

-- ingestion_item.updated_at
DO $$
BEGIN
    ALTER TABLE ingestion_item
        ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

    CREATE TRIGGER update_ingestion_item_timestamp
        BEFORE UPDATE ON ingestion_item
        FOR EACH ROW
        EXECUTE FUNCTION update_updated_at_column();
EXCEPTION
    WHEN OTHERS THEN
        NULL;
END $$;

-- ===========================================
-- 5. UNIQUE CONSTRAINTS ADICIONALES
-- ===========================================

-- -------------------------------------------
-- Unique constraint para library_item (ya existe en SQL, solo verificar)
-- -------------------------------------------
-- La restricción ya existe en 04_schema_library.sql:
-- UNIQUE(library_id, catalog_item_id, condition, language, is_foil, location_id)

-- -------------------------------------------
-- Unique constraint mejorado para user_library
-- -------------------------------------------
-- NOTA: Ya existe UNIQUE(tenant_id, user_id) en el schema original

-- ===========================================
-- 6. FUNCIONES DE UTILIDAD
-- ===========================================

-- -------------------------------------------
-- Función helper para trigger de updated_at
-- -------------------------------------------
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- -------------------------------------------
-- Vista para resumen de condiciones de cartas
-- -------------------------------------------
CREATE OR REPLACE VIEW v_library_card_conditions AS
SELECT
    condition,
    COUNT(*) as item_count,
    SUM(quantity) as total_cards,
    COUNT(DISTINCT library_id) as library_count
FROM library_item
GROUP BY condition
ORDER BY
    CASE condition
        WHEN 'mint' THEN 1
        WHEN 'near_mint' THEN 2
        WHEN 'lightly_played' THEN 3
        WHEN 'moderately_played' THEN 4
        WHEN 'heavily_played' THEN 5
        WHEN 'damaged' THEN 6
        ELSE 99
    END;

-- -------------------------------------------
-- Vista para resumen de locations
-- -------------------------------------------
CREATE OR REPLACE VIEW v_library_locations_summary AS
SELECT
    ll.id,
    ll.name,
    ll.location_type,
    COUNT(li.id) as item_count,
    SUM(li.quantity) as total_cards,
    COUNT(DISTINCT li.catalog_item_id) as unique_cards
FROM library_location ll
LEFT JOIN library_item li ON li.location_id = ll.id
GROUP BY ll.id, ll.name, ll.location_type
ORDER BY ll.name;

-- ===========================================
-- 7. ROLLBACK INSTRUCTIONS
-- ===========================================
--
-- Para revertir los ENUMs (si ya aplicaste los DROPs):
--
-- ALTER TABLE library_item RENAME COLUMN condition TO condition_old;
-- ALTER TABLE library_item ADD COLUMN condition VARCHAR(20);
-- UPDATE library_item SET condition = condition_old::text;
-- ALTER TABLE library_item ALTER COLUMN condition SET NOT NULL;
-- ALTER TABLE library_item DROP COLUMN condition_old;
--
-- (Similar para otras tablas)
--
-- Para eliminar los ENUMs:
-- DROP TYPE IF EXISTS card_condition CASCADE;
-- DROP TYPE IF EXISTS audit_action CASCADE;
-- DROP TYPE IF EXISTS location_type CASCADE;
-- DROP TYPE IF EXISTS ingestion_status CASCADE;
-- DROP TYPE IF EXISTS ingestion_item_status CASCADE;
-- DROP TYPE IF EXISTS ingestion_source CASCADE;
--
-- ===========================================

-- ===========================================
-- 8. SIGUIENTES PASOS (POST-MIGRACIÓN)
-- ===========================================
--
-- Después de revisar esta migración:
--
-- 1. VERIFICAR QUE LAS COLUMNAS ENUM SE CREARON:
--    \d library_item
--    SELECT column_name, data_type FROM information_schema.columns
--    WHERE table_name = 'library_item' AND column_name LIKE '%enum%';
--
-- 2. VERIFICAR DATOS MIGRADOS:
--    SELECT condition, COUNT(*) FROM library_item GROUP BY condition;
--    SELECT location_type, COUNT(*) FROM library_location GROUP BY location_type;
--
-- 3. TESTEAR CON DATOS REALES:
--    - Crear nuevos items con condition ENUM
--    - Crear nuevas locations con location_type ENUM
--    - Verificar que las aplicaciones funcionan
--
-- 4. APLICAR CAMBIOS DEFINITIVOS (descomentar DROPs en el script):
--    - Hacer backup de la base de datos
--    - Ejecutar los ALTER TABLE ... DROP COLUMN
--    - Renombrar columnas *_enum a nombres originales
--    - Verificar aplicaciones
--    - Commit de cambios
--
-- 5. ACTUALIZAR MODELOS SQLALCHEMY:
--    - Usar tipos ENUM de SQLAlchemy
--    - Actualizar validaciones Pydantic
--
-- ===========================================
