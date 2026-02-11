-- ===========================================
-- Migration: Índices Compuestos y Optimizaciones
-- ===========================================
--
-- Esta migración agrega índices compuestos para mejorar el rendimiento
-- de las consultas más comunes identificadas en el análisis.
--
-- Autor: Claude Code
-- Fecha: 2026-01-29
-- Versión: 1.0
--
-- ===========================================
-- TABLA DE CONTENIDOS
-- ===========================================
-- 1. Índices para catalog_item
-- 2. Índices para library_item
-- 3. Índices para user_library y library_location
-- 4. Índices para ingestion y ingestion_item
-- 5. Índices para outbox (tablas nuevas)
-- 6. Índices GIN para búsqueda full-text
-- 7. Partial indexes para filtros comunes
-- ===========================================

-- ===========================================
-- 1. ÍNDICES PARA catalog_item
-- ===========================================

-- -------------------------------------------
-- Índice compuesto para búsqueda por juego + nombre
-- -------------------------------------------
-- Útil para: SELECT * FROM catalog_item WHERE game_id = ? AND canonical_name LIKE ?
CREATE INDEX IF NOT EXISTS idx_catalog_item_game_name
    ON catalog_item(game_id, canonical_name);

-- -------------------------------------------
-- Índice compuesto para búsqueda por set + collector_number
-- -------------------------------------------
-- Útil para: SELECT * FROM catalog_item WHERE set_code = ? ORDER BY collector_number
CREATE INDEX IF NOT EXISTS idx_catalog_item_set_collector
    ON catalog_item(set_code, collector_number);

-- -------------------------------------------
-- Índice compuesto para búsqueda por rareza + set
-- -------------------------------------------
-- Útil para: SELECT * FROM catalog_item WHERE set_code = ? AND rarity = ?
CREATE INDEX IF NOT EXISTS idx_catalog_item_set_rarity
    ON catalog_item(set_code, rarity)
    WHERE rarity IS NOT NULL;

-- -------------------------------------------
-- Índice para cartas digitales (filtro negativo)
-- -------------------------------------------
-- Útil para: SELECT * FROM catalog_item WHERE is_digital = FALSE
CREATE INDEX IF NOT EXISTS idx_catalog_item_physical_cards
    ON catalog_item(game_id)
    WHERE is_digital = FALSE;

-- -------------------------------------------
-- Índice para cartas con imagen
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_catalog_item_has_image
    ON catalog_item(game_id, image_uri)
    WHERE image_uri IS NOT NULL;

-- ===========================================
-- 2. ÍNDICES PARA library_item
-- ===========================================

-- -------------------------------------------
-- Índice compuesto principal para tenant + user
-- -------------------------------------------
-- Útil para: SELECT * FROM library_item WHERE tenant_id = ? AND user_id = ?
CREATE INDEX IF NOT EXISTS idx_library_item_tenant_user
    ON library_item(tenant_id, user_id, created_at DESC);

-- -------------------------------------------
-- Índice compuesto para library + catalog
-- -------------------------------------------
-- Útil para: SELECT * FROM library_item WHERE library_id = ? AND catalog_item_id = ?
CREATE INDEX IF NOT EXISTS idx_library_item_library_catalog
    ON library_item(library_id, catalog_item_id);

-- -------------------------------------------
-- Índice para búsquedas con filtros de condición
-- -------------------------------------------
-- Útil para: SELECT * FROM library_item WHERE library_id = ? AND condition = ?
CREATE INDEX IF NOT EXISTS idx_library_item_library_condition
    ON library_item(library_id, condition)
    WHERE condition IS NOT NULL;

-- -------------------------------------------
-- Índice para búsquedas de foils
-- -------------------------------------------
-- Útil para: SELECT * FROM library_item WHERE library_id = ? AND is_foil = TRUE
CREATE INDEX IF NOT EXISTS idx_library_item_library_foil
    ON library_item(library_id)
    WHERE is_foil = TRUE;

-- -------------------------------------------
-- Índice para items sin ubicación (desubicados)
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_item_unlocated
    ON library_item(library_id)
    WHERE location_id IS NULL;

-- -------------------------------------------
-- Índice compuesto para filtros de precio
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_item_price_range
    ON library_item(library_id, purchase_price)
    WHERE purchase_price IS NOT NULL;

-- -------------------------------------------
-- Índice para items con fecha de purchase
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_item_purchase_date
    ON library_item(library_id, purchase_date DESC)
    WHERE purchase_date IS NOT NULL;

-- ===========================================
-- 3. ÍNDICES PARA user_library y library_location
-- ===========================================

-- -------------------------------------------
-- Índice para lookup rápido de user_library
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_user_library_tenant_user
    ON user_library(tenant_id, user_id)
    WHERE is_active = TRUE;

-- -------------------------------------------
-- Índice para locations por library y tipo
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_location_library_type
    ON library_location(library_id, location_type)
    WHERE location_type IS NOT NULL;

-- -------------------------------------------
-- Índice para buscar locations por nombre
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_location_name
    ON library_location(library_id, name)
    WHERE name IS NOT NULL;

-- ===========================================
-- 4. ÍNDICES PARA ingestion y ingestion_item
-- ===========================================

-- -------------------------------------------
-- Índice para ingestion por tenant y estado
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_ingestion_tenant_status
    ON ingestion(tenant_id, status, created_at DESC);

-- -------------------------------------------
-- Índice para ingestion por usuario y fecha
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_ingestion_user_date
    ON ingestion(user_id, created_at DESC);

-- -------------------------------------------
-- Índice para ingestion items por batch y estado
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_ingestion_item_batch_status
    ON ingestion_item(ingestion_id, status)
    WHERE status IN ('pending', 'resolved');

-- -------------------------------------------
-- Índice para ingestion items por catalog_item
-- -------------------------------------------
-- Útil para: SELECT * FROM ingestion_item WHERE catalog_item_id = ?
CREATE INDEX IF NOT EXISTS idx_ingestion_item_catalog
    ON ingestion_item(catalog_item_id)
    WHERE catalog_item_id IS NOT NULL;

-- -------------------------------------------
-- Índice para ingestion items fallidos
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_ingestion_item_failed
    ON ingestion_item(ingestion_id, status)
    WHERE status = 'failed';

-- ===========================================
-- 5. ÍNDICES PARA OUTBOX (tablas unificadas)
-- ===========================================

-- -------------------------------------------
-- Índice para outbox_event_unified por servicio y estado
-- -------------------------------------------
-- NOTA: Este índice se crea en la migración 0001
-- Aquí agregamos índices adicionales

-- -------------------------------------------
-- Índice para búsqueda por correlation_id en outbox
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_outbox_unified_correlation_lookup
    ON outbox_event_unified(correlation_id, service_name)
    WHERE correlation_id IS NOT NULL;

-- -------------------------------------------
-- Índice para outbox por idempotency_key
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_outbox_unified_idempotency_lookup
    ON outbox_event_unified(idempotency_key, service_name)
    WHERE idempotency_key IS NOT NULL;

-- -------------------------------------------
-- Índice para outbox fallidos (para DLQ)
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_outbox_unified_failed
    ON outbox_event_unified(service_name, retry_count, occurred_at)
    WHERE retry_count >= 3;

-- -------------------------------------------
-- Índice para processed_event por servicio
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_processed_unified_service
    ON processed_event_unified(service_name, processed_at DESC);

-- ===========================================
-- 6. ÍNDICES GIN PARA BÚSQUEDA FULL-TEXT
-- ===========================================

-- -------------------------------------------
-- Índice GIN para búsqueda full-text en catalog_item
-- -------------------------------------------
-- Útil para: SELECT * FROM catalog_item WHERE to_tsvector('english', canonical_name) @@ to_tsquery('Bolt')
CREATE INDEX IF NOT EXISTS idx_catalog_item_name_fts
    ON catalog_item USING gin(to_tsvector('english', canonical_name));

-- -------------------------------------------
-- Índice GIN para búsqueda en oracle_text
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_catalog_item_oracle_fts
    ON catalog_item USING gin(to_tsvector('english', oracle_text))
    WHERE oracle_text IS NOT NULL;

-- -------------------------------------------
-- Índice GIN para atributos JSONB (catalog_item)
-- -------------------------------------------
-- Útil para: SELECT * FROM catalog_item WHERE attributes @> '{"colors": ["U", "B"]}'
CREATE INDEX IF NOT EXISTS idx_catalog_item_attributes_gin
    ON catalog_item USING gin(attributes);

-- -------------------------------------------
-- Índice GIN para tags en library_item
-- -------------------------------------------
-- Útil para: SELECT * FROM library_item WHERE 'mythic' = ANY(tags)
CREATE INDEX IF NOT EXISTS idx_library_item_tags_gin
    ON library_item USING gin(tags)
    WHERE tags IS NOT NULL AND array_length(tags, 1) > 0;

-- -------------------------------------------
-- Índice GIN para meta_data JSONB
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_item_metadata_gin
    ON library_item USING gin(meta_data)
    WHERE meta_data IS NOT NULL;

-- ===========================================
-- 7. PARTIAL INDEXES PARA FILTROS COMUNES
-- ===========================================

-- -------------------------------------------
-- Índice para cartas MTG específicas (Core sets)
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_catalog_item_core_sets
    ON catalog_item(set_code, created_at)
    WHERE set_code IN ('m10', 'm11', 'm12', 'm13', 'm14', 'm15', 'm20', 'm21', 'm24', 'mom', 'mom2', 'mud', 'mul');

-- -------------------------------------------
-- Índice para cartas raras (mythic y rare)
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_catalog_item_rare_cards
    ON catalog_item(game_id, rarity, set_code)
    WHERE rarity IN ('mythic', 'rare');

-- -------------------------------------------
-- Índice para cartas comunes (usado en_bulk)
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_catalog_item_common_cards
    ON catalog_item(game_id, rarity)
    WHERE rarity IN ('common', 'uncommon');

-- -------------------------------------------
-- Índice para library items recientes (últimos 30 días)
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_item_recent
    ON library_item(tenant_id, user_id, created_at DESC)
    WHERE created_at > NOW() - INTERVAL '30 days';

-- -------------------------------------------
-- Índice para library items con purchase_price
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_item_valued
    ON library_item(library_id, purchase_price DESC, created_at DESC)
    WHERE purchase_price > 0;

-- -------------------------------------------
-- Índice para locations que tienen items
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_location_populated
    ON library_location(library_id, name)
    WHERE id IN (
        SELECT DISTINCT location_id FROM library_item WHERE location_id IS NOT NULL
    );

-- ===========================================
-- 8. ÍNDICES PARA AUDIT Y TRAIL
-- ===========================================

-- -------------------------------------------
-- Índice compuesto para audit trail de un item
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_audit_item_time
    ON library_item_audit(library_item_id, occurred_at DESC);

-- -------------------------------------------
-- Índice para audit por acción y fecha
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_audit_action_time
    ON library_item_audit(action, occurred_at DESC)
    WHERE action IN ('added', 'removed');

-- -------------------------------------------
-- Índice para audit por usuario
-- -------------------------------------------
CREATE INDEX IF NOT EXISTS idx_library_audit_user_time
    ON library_item_audit(user_id, occurred_at DESC)
    WHERE user_id IS NOT NULL;

-- ===========================================
-- 9. VISTAS DE OPTIMIZACIÓN
-- ===========================================

-- -------------------------------------------
-- Vista para catálogo de cartas raras
-- -------------------------------------------
CREATE OR REPLACE VIEW v_catalog_rare_cards AS
SELECT
    ci.id,
    ci.canonical_name,
    ci.set_code,
    ci.rarity,
    ci.type_line,
    ci.image_uri,
    g.name as game_name
FROM catalog_item ci
JOIN game g ON ci.game_id = g.id
WHERE ci.rarity IN ('mythic', 'rare')
  AND ci.is_digital = FALSE
ORDER BY ci.set_code, ci.canonical_name;

-- -------------------------------------------
-- Vista para resumen de library por condición
-- -------------------------------------------
CREATE OR REPLACE VIEW v_library_condition_summary AS
SELECT
    ul.tenant_id,
    ul.user_id,
    li.condition,
    COUNT(DISTINCT li.id) as unique_items,
    SUM(li.quantity) as total_cards,
    COUNT(DISTINCT li.catalog_item_id) as unique_cards
FROM user_library ul
JOIN library_item li ON li.library_id = ul.id
GROUP BY ul.tenant_id, ul.user_id, li.condition
ORDER BY ul.tenant_id, ul.user_id, li.condition;

-- -------------------------------------------
-- Vista para items sin ubicación
-- -------------------------------------------
CREATE OR REPLACE VIEW v_library_unlocated_items AS
SELECT
    ul.tenant_id,
    ul.user_id,
    li.id,
    li.catalog_card_id,
    li.card_name,
    li.quantity,
    li.condition,
    li.created_at
FROM user_library ul
JOIN library_item li ON li.library_id = ul.id
WHERE li.location_id IS NULL
ORDER BY ul.tenant_id, ul.user_id, li.created_at DESC;

-- -------------------------------------------
-- Vista para ingestions pendientes
-- -------------------------------------------
CREATE OR REPLACE VIEW v_ingestion_pending AS
SELECT
    i.id,
    i.tenant_id,
    i.user_id,
    i.source,
    i.status,
    i.total_items,
    i.resolved_items,
    i.failed_items,
    COUNT(ii.id) as pending_items,
    i.created_at
FROM ingestion i
LEFT JOIN ingestion_item ii ON ii.ingestion_id = ii.id AND ii.status = 'pending'
WHERE i.status IN ('pending', 'processing')
GROUP BY i.id, i.tenant_id, i.user_id, i.source, i.status,
         i.total_items, i.resolved_items, i.failed_items, i.created_at
ORDER BY i.created_at DESC;

-- ===========================================
-- 10. FUNCIONES DE ANÁLISIS
-- ===========================================

-- -------------------------------------------
-- Función para analizar fragmentación de índices
-- -------------------------------------------
CREATE OR REPLACE FUNCTION analyze_index_fragmentation()
RETURNS TABLE (
    tablename TEXT,
    indexname TEXT,
    idx_scan BIGINT,
    idx_tup_read BIGINT,
    idx_tup_fetch BIGINT,
    pg_size_pretty TEXT
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        schemaname||'.'||tablename as tablename,
        indexname,
        idx_scan,
        idx_tup_read,
        idx_tup_fetch,
        pg_size_pretty(pg_relation_size(indexrelid::regclass))
    FROM pg_stat_user_indexes
    WHERE schemaname = 'public'
    ORDER BY idx_scan DESC;
END;
$$ LANGUAGE plpgsql;

-- -------------------------------------------
-- Función para encontrar índices no usados
-- -------------------------------------------
CREATE OR REPLACE FUNCTION find_unused_indexes()
RETURNS TABLE (
    indexname TEXT,
    tablename TEXT,
    idx_scan BIGINT,
    size TEXT
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        i.indexname,
        i.tablename,
        i.idx_scan,
        pg_size_pretty(pg_relation_size(i.indexrelid)) as size
    FROM pg_stat_user_indexes i
    JOIN pg_tables t ON t.tablename = i.tablename AND t.schemaname = i.schemaname
    WHERE i.idx_scan = 0
      AND i.indexname NOT LIKE '%_pkey'
      AND i.indexname NOT LIKE '%_key'
    ORDER BY pg_relation_size(i.indexrelid) DESC;
END;
$$ LANGUAGE plpgsql;

-- -------------------------------------------
-- Función para sugerir índices faltantes
-- -------------------------------------------
CREATE OR REPLACE FUNCTION suggest_missing_indexes()
RETURNS TABLE (
    tablename TEXT,
    columnname TEXT,
    fk_name TEXT,
    suggestion TEXT
) AS $$
BEGIN
    -- Columnas FK sin índice
    RETURN QUERY
    SELECT
        c.table_name::text as tablename,
        c.column_name::text,
        tc.constraint_name::text as fk_name,
        'CREATE INDEX idx_'||c.table_name||'_'||c.column_name||
        ' ON '||c.table_name||'('||c.column_name||');' as suggestion
    FROM information_schema.table_constraints tc
    JOIN information_schema.key_column_usage kcu
        ON tc.constraint_name = kcu.constraint_name
    JOIN information_schema.constraint_column_usage ccu
        ON ccu.constraint_name = tc.constraint_name
    JOIN information_schema.columns c
        ON c.table_name = kcu.table_name
        AND c.column_name = kcu.column_name
    WHERE tc.constraint_type = 'FOREIGN KEY'
      AND c.table_name IN (
          SELECT table_name FROM information_schema.tables
          WHERE table_schema = 'public'
          AND table_type = 'BASE TABLE'
      )
      AND NOT EXISTS (
          SELECT 1 FROM pg_indexes i
          WHERE i.tablename = c.table_name
            AND i.indexdef LIKE '%'||c.column_name||'%'
      );
END;
$$ LANGUAGE plpgsql;

-- ===========================================
-- 11. ANALYZAR TABLAS DESPUÉS DE CREAR ÍNDICES
-- ===========================================

-- Actualizar estadísticas del optimizador
ANALYZE catalog_item;
ANALYZE library_item;
ANALYZE user_library;
ANALYZE library_location;
ANALYZE library_item_audit;
ANALYZE ingestion;
ANALYZE ingestion_item;
ANALYZE outbox_event;
ANALYZE processed_event;
ANALYZE outbox_poison;

-- ===========================================
-- 12. EJECUTAR FUNCIONES DE ANÁLISIS
-- ===========================================

-- Descomentar para ejecutar análisis después de la migración

-- SELECT * FROM analyze_index_fragmentation();
-- SELECT * FROM find_unused_indexes();
-- SELECT * FROM suggest_missing_indexes();

-- ===========================================
-- 13. ROLLBACK INSTRUCTIONS
-- ===========================================
--
-- Para eliminar índices creados en esta migración:
--
-- DROP INDEX IF EXISTS idx_catalog_item_game_name;
-- DROP INDEX IF EXISTS idx_catalog_item_set_collector;
-- DROP INDEX IF EXISTS idx_catalog_item_set_rarity;
-- DROP INDEX IF EXISTS idx_catalog_item_physical_cards;
-- DROP INDEX IF EXISTS idx_catalog_item_has_image;
-- DROP INDEX IF EXISTS idx_library_item_tenant_user;
-- DROP INDEX IF EXISTS idx_library_item_library_catalog;
-- DROP INDEX IF EXISTS idx_library_item_library_condition;
-- DROP INDEX IF EXISTS idx_library_item_library_foil;
-- DROP INDEX IF EXISTS idx_library_item_unlocated;
-- DROP INDEX IF EXISTS idx_library_item_price_range;
-- DROP INDEX IF EXISTS idx_library_item_purchase_date;
-- DROP INDEX IF EXISTS idx_user_library_tenant_user;
-- DROP INDEX IF EXISTS idx_library_location_library_type;
-- DROP INDEX IF EXISTS idx_library_location_name;
-- DROP INDEX IF EXISTS idx_ingestion_tenant_status;
-- DROP INDEX IF EXISTS idx_ingestion_user_date;
-- DROP INDEX IF EXISTS idx_ingestion_item_batch_status;
-- DROP INDEX IF EXISTS idx_ingestion_item_catalog;
-- DROP INDEX IF EXISTS idx_ingestion_item_failed;
-- DROP INDEX IF EXISTS idx_catalog_item_name_fts;
-- DROP INDEX IF EXISTS idx_catalog_item_oracle_fts;
-- DROP INDEX IF EXISTS idx_catalog_item_attributes_gin;
-- DROP INDEX IF EXISTS idx_library_item_tags_gin;
-- DROP INDEX IF EXISTS idx_library_item_metadata_gin;
-- DROP INDEX IF EXISTS idx_catalog_item_core_sets;
-- DROP INDEX IF EXISTS idx_catalog_item_rare_cards;
-- DROP INDEX IF EXISTS idx_catalog_item_common_cards;
-- DROP INDEX IF EXISTS idx_library_item_recent;
-- DROP INDEX IF EXISTS idx_library_item_valued;
-- DROP INDEX IF EXISTS idx_library_location_populated;
-- DROP INDEX IF EXISTS idx_library_audit_item_time;
-- DROP INDEX IF EXISTS idx_library_audit_action_time;
-- DROP INDEX IF EXISTS idx_library_audit_user_time;
--
-- DROP VIEW IF EXISTS v_catalog_rare_cards;
-- DROP VIEW IF EXISTS v_library_condition_summary;
-- DROP VIEW IF EXISTS v_library_unlocated_items;
-- DROP VIEW IF EXISTS v_ingestion_pending;
--
-- DROP FUNCTION IF EXISTS analyze_index_fragmentation();
-- DROP FUNCTION IF EXISTS find_unused_indexes();
-- DROP FUNCTION IF EXISTS suggest_missing_indexes();
--
-- ===========================================

-- ===========================================
-- 14. SIGUIENTES PASOS (POST-MIGRACIÓN)
-- ===========================================
--
-- Después de ejecutar esta migración:
--
-- 1. VERIFICAR ÍNDICES CREADOS:
--    \di (mostrar todos los índices)
--    SELECT indexname FROM pg_indexes WHERE tablename = 'library_item';
--
-- 2. VERIFICAR TAMAÑO DE ÍNDICES:
--    SELECT
--        indexname,
--        pg_size_pretty(pg_relation_size(indexrelid)) as size
--    FROM pg_indexes
--    WHERE tablename = 'library_item';
--
-- 3. VERIFICAR PLAN DE QUERY:
--    EXPLAIN ANALYZE
--    SELECT * FROM library_item WHERE tenant_id = 'xxx' AND user_id = 'yyy';
--
-- 4. EJECUTAR FUNCIONES DE ANÁLISIS:
--    SELECT * FROM analyze_index_fragmentation();
--    SELECT * FROM find_unused_indexes();
--    SELECT * FROM suggest_missing_indexes();
--
-- 5. MONITOREAR RENDIMIENTO:
--    - Comparar tiempos de queries antes/después
--    - Verificar que EXPLAIN ANALYZE usa los nuevos índices
--    - Monitorear pg_stat_user_indexes
--
-- ===========================================
