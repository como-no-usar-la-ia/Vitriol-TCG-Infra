-- ===========================================
-- Migration 23: Complete ENUM Normalization (Phase 2)
-- ===========================================
--
-- This migration completes the normalization of VARCHAR/ENUM columns to SMALLINT
-- by dropping the old VARCHAR columns and renaming the *_enum columns to the
-- original names.
--
-- Prerequisites: Migration 14_normalize_enums_to_int.sql must be applied first
--
-- Author: Claude Code
-- Date: 2026-02-10
-- Version: 1.0 (Phase 2 cleanup)
--
-- ===========================================

-- ===========================================
-- 1. DROP OLD VARCHAR COLUMNS
-- ===========================================

-- Drop library_item.condition (VARCHAR)
ALTER TABLE library_item DROP COLUMN IF EXISTS condition;

-- Drop library_item_audit.action (VARCHAR)
ALTER TABLE library_item_audit DROP COLUMN IF EXISTS action;

-- Drop ingestion.status (VARCHAR)
ALTER TABLE ingestion DROP COLUMN IF EXISTS status;

-- Drop ingestion.source (VARCHAR)
ALTER TABLE ingestion DROP COLUMN IF EXISTS source;

-- Drop ingestion_item.status (VARCHAR)
ALTER TABLE ingestion_item DROP COLUMN IF EXISTS status;

-- ===========================================
-- 2. RENAME *_enum COLUMNS TO ORIGINAL NAMES
-- ===========================================

-- Rename library_item.condition_enum → condition
ALTER TABLE library_item RENAME COLUMN condition_enum TO condition;

-- Rename library_item_audit.action_enum → action
ALTER TABLE library_item_audit RENAME COLUMN action_enum TO action;

-- Rename ingestion.status_enum → status
ALTER TABLE ingestion RENAME COLUMN status_enum TO status;

-- Rename ingestion.source_enum → source
ALTER TABLE ingestion RENAME COLUMN source_enum TO source;

-- Rename ingestion_item.status_enum → status
ALTER TABLE ingestion_item RENAME COLUMN status_enum TO status;

-- ===========================================
-- 3. DROP SYNC TRIGGERS
-- ===========================================

-- Drop library_item sync trigger
DROP TRIGGER IF EXISTS sync_library_item_condition_columns ON library_item;

-- Drop library_item_audit sync trigger
DROP TRIGGER IF EXISTS sync_library_item_audit_action_columns ON library_item_audit;

-- Drop ingestion sync triggers
DROP TRIGGER IF EXISTS sync_ingestion_status_columns ON ingestion;

-- Drop ingestion_item sync trigger
DROP TRIGGER IF EXISTS sync_ingestion_item_status_columns ON ingestion_item;

-- ===========================================
-- 4. DROP SYNC FUNCTIONS
-- ===========================================

DROP FUNCTION IF EXISTS sync_library_item_condition_columns();
DROP FUNCTION IF EXISTS sync_library_item_audit_action_columns();
DROP FUNCTION IF EXISTS sync_ingestion_status_columns();
DROP FUNCTION IF EXISTS sync_ingestion_item_status_columns();

-- ===========================================
-- 5. UPDATE UNIQUE CONSTRAINTS (if needed)
-- ===========================================

-- Note: The unique constraint on library_item already uses condition_enum
-- which is now renamed to condition, so the constraint should still work.
-- However, we need to ensure the constraint name is updated if it contains
-- the old column name.

-- Check if the old constraint exists and rename it if needed
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'library_item_library_id_catalog_item_id_condition_enum_language__key'
    ) THEN
        ALTER TABLE library_item
            DROP CONSTRAINT library_item_library_id_catalog_item_id_condition_enum_language__key;

        ALTER TABLE library_item
            ADD CONSTRAINT library_item_library_id_catalog_item_id_condition_language__key
            UNIQUE (library_id, catalog_item_id, condition, language, is_foil, location_id);

        RAISE NOTICE 'library_item unique constraint updated';
    END IF;
END $$;

-- ===========================================
-- 6. ADD DOCUMENTATION COMMENTS
-- ===========================================

COMMENT ON COLUMN library_item.condition IS 'Card condition enum: 0=mint, 1=near_mint, 2=lightly_played, 3=moderately_played, 4=heavily_played, 5=damaged';

COMMENT ON COLUMN library_item_audit.action IS 'Audit action enum: 0=added, 1=updated, 2=removed';

COMMENT ON COLUMN ingestion.status IS 'Ingestion status enum: 0=pending, 1=processing, 2=completed, 3=failed';

COMMENT ON COLUMN ingestion.source IS 'Ingestion source enum: 0=scan, 1=csv, 2=import, 3=paste, 4=api';

COMMENT ON COLUMN ingestion_item.status IS 'Item status enum: 0=pending, 1=resolved, 2=unresolved, 3=failed';

-- ===========================================
-- 7. VERIFY MIGRATION
-- ===========================================

-- This will display a confirmation message
DO $$
BEGIN
    RAISE NOTICE 'Migration 23 completed successfully!';
    RAISE NOTICE 'ENUM normalization is now complete.';
    RAISE NOTICE 'All VARCHAR columns have been dropped and *_enum columns have been renamed.';
END $$;
