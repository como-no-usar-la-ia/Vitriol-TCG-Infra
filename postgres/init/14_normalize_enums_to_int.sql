-- ===========================================
-- Migration 14: Normalize ENUMs to Integer Columns
-- ===========================================
--
-- This migration normalizes VARCHAR/ENUM columns to SMALLINT for better storage efficiency
-- and type safety. Uses CHECK constraints to enforce valid values.
--
-- Integer mappings:
-- card_condition: 0=mint, 1=near_mint, 2=lightly_played, 3=moderately_played, 4=heavily_played, 5=damaged
-- audit_action: 0=added, 1=updated, 2=removed
-- ingestion_status: 0=pending, 1=processing, 2=completed, 3=failed
-- ingestion_source: 0=scan, 1=csv, 2=import, 3=paste, 4=api
-- ingestion_item_status: 0=pending, 1=resolved, 2=unresolved, 3=failed
--
-- Author: Claude Code
-- Date: 2026-02-10
-- Version: 2.0 (Integer normalization)
--
-- ===========================================

-- ===========================================
-- 1. ADD INTEGER ENUM COLUMNS WITH CHECK CONSTRAINTS
-- ===========================================

-- -------------------------------------------
-- library_item.condition_enum (SMALLINT)
-- 0=mint, 1=near_mint, 2=lightly_played, 3=moderately_played, 4=heavily_played, 5=damaged
-- -------------------------------------------
DO $$
BEGIN
    -- Check if column exists and its type
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'library_item' AND column_name = 'condition_enum'
    ) THEN
        -- Column exists, check if it's ENUM and convert to SMALLINT
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_name = 'library_item' AND column_name = 'condition_enum'
            AND data_type = 'USER-DEFINED'
        ) THEN
            -- Drop existing ENUM column and recreate as SMALLINT
            ALTER TABLE library_item DROP COLUMN condition_enum;
            ALTER TABLE library_item
                ADD COLUMN condition_enum SMALLINT NOT NULL DEFAULT 1;
            ALTER TABLE library_item
                ADD CONSTRAINT chk_library_item_condition_enum
                CHECK (condition_enum BETWEEN 0 AND 5);
            RAISE NOTICE 'library_item.condition_enum converted from ENUM to SMALLINT';
        ELSE
            -- Already SMALLINT or other numeric type, just add constraint if missing
            IF NOT EXISTS (
                SELECT 1 FROM pg_constraint
                WHERE conname = 'chk_library_item_condition_enum'
            ) THEN
                ALTER TABLE library_item
                    ADD CONSTRAINT chk_library_item_condition_enum
                    CHECK (condition_enum BETWEEN 0 AND 5);
            END IF;
            RAISE NOTICE 'library_item.condition_enum already SMALLINT';
        END IF;
    ELSE
        -- Column doesn't exist, add it as SMALLINT
        ALTER TABLE library_item
            ADD COLUMN condition_enum SMALLINT NOT NULL DEFAULT 1;
        ALTER TABLE library_item
            ADD CONSTRAINT chk_library_item_condition_enum
            CHECK (condition_enum BETWEEN 0 AND 5);
        RAISE NOTICE 'library_item.condition_enum created as SMALLINT';
    END IF;
END $$;

-- -------------------------------------------
-- library_item_audit.action_enum (SMALLINT)
-- 0=added, 1=updated, 2=removed
-- -------------------------------------------
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'library_item_audit' AND column_name = 'action_enum'
        AND data_type = 'USER-DEFINED'
    ) THEN
        ALTER TABLE library_item_audit DROP COLUMN action_enum;
        ALTER TABLE library_item_audit
            ADD COLUMN action_enum SMALLINT NOT NULL DEFAULT 0;
        ALTER TABLE library_item_audit
            ADD CONSTRAINT chk_library_item_audit_action_enum
            CHECK (action_enum BETWEEN 0 AND 2);
        RAISE NOTICE 'library_item_audit.action_enum converted from ENUM to SMALLINT';
    ELSIF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'library_item_audit' AND column_name = 'action_enum'
    ) THEN
        ALTER TABLE library_item_audit
            ADD COLUMN action_enum SMALLINT NOT NULL DEFAULT 0;
        ALTER TABLE library_item_audit
            ADD CONSTRAINT chk_library_item_audit_action_enum
            CHECK (action_enum BETWEEN 0 AND 2);
        RAISE NOTICE 'library_item_audit.action_enum created as SMALLINT';
    ELSE
        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
            WHERE conname = 'chk_library_item_audit_action_enum'
        ) THEN
            ALTER TABLE library_item_audit
                ADD CONSTRAINT chk_library_item_audit_action_enum
                CHECK (action_enum BETWEEN 0 AND 2);
        END IF;
        RAISE NOTICE 'library_item_audit.action_enum already SMALLINT';
    END IF;
END $$;

-- -------------------------------------------
-- ingestion.status_enum (SMALLINT)
-- 0=pending, 1=processing, 2=completed, 3=failed
-- -------------------------------------------
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'ingestion' AND column_name = 'status_enum'
        AND data_type = 'USER-DEFINED'
    ) THEN
        ALTER TABLE ingestion DROP COLUMN status_enum;
        ALTER TABLE ingestion
            ADD COLUMN status_enum SMALLINT NOT NULL DEFAULT 0;
        ALTER TABLE ingestion
            ADD CONSTRAINT chk_ingestion_status_enum
            CHECK (status_enum BETWEEN 0 AND 3);
        RAISE NOTICE 'ingestion.status_enum converted from ENUM to SMALLINT';
    ELSIF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'ingestion' AND column_name = 'status_enum'
    ) THEN
        ALTER TABLE ingestion
            ADD COLUMN status_enum SMALLINT NOT NULL DEFAULT 0;
        ALTER TABLE ingestion
            ADD CONSTRAINT chk_ingestion_status_enum
            CHECK (status_enum BETWEEN 0 AND 3);
        RAISE NOTICE 'ingestion.status_enum created as SMALLINT';
    ELSE
        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
            WHERE conname = 'chk_ingestion_status_enum'
        ) THEN
            ALTER TABLE ingestion
                ADD CONSTRAINT chk_ingestion_status_enum
                CHECK (status_enum BETWEEN 0 AND 3);
        END IF;
        RAISE NOTICE 'ingestion.status_enum already SMALLINT';
    END IF;
END $$;

-- -------------------------------------------
-- ingestion.source_enum (SMALLINT)
-- 0=scan, 1=csv, 2=import, 3=paste, 4=api
-- -------------------------------------------
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'ingestion' AND column_name = 'source_enum'
        AND data_type = 'USER-DEFINED'
    ) THEN
        ALTER TABLE ingestion DROP COLUMN source_enum;
        ALTER TABLE ingestion
            ADD COLUMN source_enum SMALLINT NOT NULL DEFAULT 2;
        ALTER TABLE ingestion
            ADD CONSTRAINT chk_ingestion_source_enum
            CHECK (source_enum BETWEEN 0 AND 4);
        RAISE NOTICE 'ingestion.source_enum converted from ENUM to SMALLINT';
    ELSIF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'ingestion' AND column_name = 'source_enum'
    ) THEN
        ALTER TABLE ingestion
            ADD COLUMN source_enum SMALLINT NOT NULL DEFAULT 2;
        ALTER TABLE ingestion
            ADD CONSTRAINT chk_ingestion_source_enum
            CHECK (source_enum BETWEEN 0 AND 4);
        RAISE NOTICE 'ingestion.source_enum created as SMALLINT';
    ELSE
        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
            WHERE conname = 'chk_ingestion_source_enum'
        ) THEN
            ALTER TABLE ingestion
                ADD CONSTRAINT chk_ingestion_source_enum
                CHECK (source_enum BETWEEN 0 AND 4);
        END IF;
        RAISE NOTICE 'ingestion.source_enum already SMALLINT';
    END IF;
END $$;

-- -------------------------------------------
-- ingestion_item.status_enum (SMALLINT)
-- 0=pending, 1=resolved, 2=unresolved, 3=failed
-- -------------------------------------------
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'ingestion_item' AND column_name = 'status_enum'
        AND data_type = 'USER-DEFINED'
    ) THEN
        ALTER TABLE ingestion_item DROP COLUMN status_enum;
        ALTER TABLE ingestion_item
            ADD COLUMN status_enum SMALLINT NOT NULL DEFAULT 0;
        ALTER TABLE ingestion_item
            ADD CONSTRAINT chk_ingestion_item_status_enum
            CHECK (status_enum BETWEEN 0 AND 3);
        RAISE NOTICE 'ingestion_item.status_enum converted from ENUM to SMALLINT';
    ELSIF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'ingestion_item' AND column_name = 'status_enum'
    ) THEN
        ALTER TABLE ingestion_item
            ADD COLUMN status_enum SMALLINT NOT NULL DEFAULT 0;
        ALTER TABLE ingestion_item
            ADD CONSTRAINT chk_ingestion_item_status_enum
            CHECK (status_enum BETWEEN 0 AND 3);
        RAISE NOTICE 'ingestion_item.status_enum created as SMALLINT';
    ELSE
        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
            WHERE conname = 'chk_ingestion_item_status_enum'
        ) THEN
            ALTER TABLE ingestion_item
                ADD CONSTRAINT chk_ingestion_item_status_enum
                CHECK (status_enum BETWEEN 0 AND 3);
        END IF;
        RAISE NOTICE 'ingestion_item.status_enum already SMALLINT';
    END IF;
END $$;

-- ===========================================
-- 2. MIGRATE DATA FROM VARCHAR TO INTEGER
-- ===========================================

-- -------------------------------------------
-- library_item.condition → condition_enum
-- -------------------------------------------
DO $$
BEGIN
    UPDATE library_item
        SET condition_enum = CASE condition
            WHEN 'mint' THEN 0
            WHEN 'near_mint' THEN 1
            WHEN 'lightly_played' THEN 2
            WHEN 'moderately_played' THEN 3
            WHEN 'heavily_played' THEN 4
            WHEN 'damaged' THEN 5
            ELSE 1  -- Default to near_mint for unknown values
        END
    WHERE condition_enum = 1 AND condition IS NOT NULL;

    RAISE NOTICE 'library_item.condition_enum data migrated';
END $$;

-- -------------------------------------------
-- library_item_audit.action → action_enum
-- -------------------------------------------
DO $$
BEGIN
    UPDATE library_item_audit
        SET action_enum = CASE action
            WHEN 'added' THEN 0
            WHEN 'updated' THEN 1
            WHEN 'removed' THEN 2
            ELSE 0  -- Default to added
        END
    WHERE action_enum = 0 AND action IS NOT NULL;

    RAISE NOTICE 'library_item_audit.action_enum data migrated';
END $$;

-- -------------------------------------------
-- ingestion.status → status_enum
-- -------------------------------------------
DO $$
BEGIN
    UPDATE ingestion
        SET status_enum = CASE status
            WHEN 'pending' THEN 0
            WHEN 'processing' THEN 1
            WHEN 'completed' THEN 2
            WHEN 'failed' THEN 3
            ELSE 0  -- Default to pending
        END
    WHERE status_enum = 0 AND status IS NOT NULL;

    RAISE NOTICE 'ingestion.status_enum data migrated';
END $$;

-- -------------------------------------------
-- ingestion.source → source_enum
-- -------------------------------------------
DO $$
BEGIN
    UPDATE ingestion
        SET source_enum = CASE LOWER(source)
            WHEN 'scan' THEN 0
            WHEN 'csv' THEN 1
            WHEN 'import' THEN 2
            WHEN 'paste' THEN 3
            WHEN 'api' THEN 4
            ELSE 2  -- Default to import
        END
    WHERE source_enum = 2 AND source IS NOT NULL;

    RAISE NOTICE 'ingestion.source_enum data migrated';
END $$;

-- -------------------------------------------
-- ingestion_item.status → status_enum
-- -------------------------------------------
DO $$
BEGIN
    UPDATE ingestion_item
        SET status_enum = CASE status
            WHEN 'pending' THEN 0
            WHEN 'resolved' THEN 1
            WHEN 'unresolved' THEN 2
            WHEN 'failed' THEN 3
            ELSE 0  -- Default to pending
        END
    WHERE status_enum = 0 AND status IS NOT NULL;

    RAISE NOTICE 'ingestion_item.status_enum data migrated';
END $$;

-- ===========================================
-- 3. FOREIGN KEYS (from previous migration)
-- ===========================================

-- user_library.tenant_id check constraint
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_user_library_tenant_check'
    ) THEN
        ALTER TABLE user_library
            ADD CONSTRAINT fk_user_library_tenant_check
            CHECK (
                tenant_id IN (
                    SELECT id::text FROM tenant
                    UNION
                    SELECT code FROM tenant
                )
            );
    END IF;
END $$;

-- ingestion.game_id → game(id)
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_ingestion_game'
    ) THEN
        ALTER TABLE ingestion
            ADD CONSTRAINT fk_ingestion_game
            FOREIGN KEY (game_id) REFERENCES game(id)
            ON DELETE SET NULL;
    END IF;
END $$;

-- ===========================================
-- 4. INDEXES
-- ===========================================

CREATE INDEX IF NOT EXISTS idx_library_location_library
    ON library_location(library_id);

CREATE INDEX IF NOT EXISTS idx_library_item_library
    ON library_item(library_id);

CREATE INDEX IF NOT EXISTS idx_library_item_location
    ON library_item(location_id)
    WHERE location_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_library_audit_library_time
    ON library_item_audit(library_id, occurred_at DESC);

-- ===========================================
-- 5. SYNC TRIGGERS (keep old and new columns in sync during transition)
-- ===========================================

-- Function to sync library_item condition columns
CREATE OR REPLACE FUNCTION sync_library_item_condition_columns()
RETURNS TRIGGER AS $$
BEGIN
    -- Sync from VARCHAR to INTEGER
    IF TG_OP = 'INSERT' OR TG_OP = 'UPDATE' THEN
        IF NEW.condition IS NOT NULL AND NEW.condition_enum = 1 THEN
            NEW.condition_enum := CASE NEW.condition
                WHEN 'mint' THEN 0
                WHEN 'near_mint' THEN 1
                WHEN 'lightly_played' THEN 2
                WHEN 'moderately_played' THEN 3
                WHEN 'heavily_played' THEN 4
                WHEN 'damaged' THEN 5
                ELSE 1
            END;
        END IF;
        -- Sync from INTEGER to VARCHAR
        IF NEW.condition_enum IS NOT NULL AND (NEW.condition IS NULL OR NEW.condition = '') THEN
            NEW.condition := CASE NEW.condition_enum
                WHEN 0 THEN 'mint'
                WHEN 1 THEN 'near_mint'
                WHEN 2 THEN 'lightly_played'
                WHEN 3 THEN 'moderately_played'
                WHEN 4 THEN 'heavily_played'
                WHEN 5 THEN 'damaged'
                ELSE 'near_mint'
            END;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS sync_library_item_condition_columns ON library_item;
CREATE TRIGGER sync_library_item_condition_columns
    BEFORE INSERT OR UPDATE ON library_item
    FOR EACH ROW
    EXECUTE FUNCTION sync_library_item_condition_columns();

-- Function to sync ingestion status columns
CREATE OR REPLACE FUNCTION sync_ingestion_status_columns()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' OR TG_OP = 'UPDATE' THEN
        -- Sync status
        IF NEW.status IS NOT NULL AND NEW.status_enum = 0 THEN
            NEW.status_enum := CASE NEW.status
                WHEN 'pending' THEN 0
                WHEN 'processing' THEN 1
                WHEN 'completed' THEN 2
                WHEN 'failed' THEN 3
                ELSE 0
            END;
        END IF;
        IF NEW.status_enum IS NOT NULL AND (NEW.status IS NULL OR NEW.status = '') THEN
            NEW.status := CASE NEW.status_enum
                WHEN 0 THEN 'pending'
                WHEN 1 THEN 'processing'
                WHEN 2 THEN 'completed'
                WHEN 3 THEN 'failed'
                ELSE 'pending'
            END;
        END IF;
        -- Sync source
        IF NEW.source IS NOT NULL AND NEW.source_enum = 2 THEN
            NEW.source_enum := CASE LOWER(NEW.source)
                WHEN 'scan' THEN 0
                WHEN 'csv' THEN 1
                WHEN 'import' THEN 2
                WHEN 'paste' THEN 3
                WHEN 'api' THEN 4
                ELSE 2
            END;
        END IF;
        IF NEW.source_enum IS NOT NULL AND (NEW.source IS NULL OR NEW.source = '') THEN
            NEW.source := CASE NEW.source_enum
                WHEN 0 THEN 'scan'
                WHEN 1 THEN 'csv'
                WHEN 2 THEN 'import'
                WHEN 3 THEN 'paste'
                WHEN 4 THEN 'api'
                ELSE 'import'
            END;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS sync_ingestion_status_columns ON ingestion;
CREATE TRIGGER sync_ingestion_status_columns
    BEFORE INSERT OR UPDATE ON ingestion
    FOR EACH ROW
    EXECUTE FUNCTION sync_ingestion_status_columns();

-- Function to sync ingestion_item status columns
CREATE OR REPLACE FUNCTION sync_ingestion_item_status_columns()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' OR TG_OP = 'UPDATE' THEN
        IF NEW.status IS NOT NULL AND NEW.status_enum = 0 THEN
            NEW.status_enum := CASE NEW.status
                WHEN 'pending' THEN 0
                WHEN 'resolved' THEN 1
                WHEN 'unresolved' THEN 2
                WHEN 'failed' THEN 3
                ELSE 0
            END;
        END IF;
        IF NEW.status_enum IS NOT NULL AND (NEW.status IS NULL OR NEW.status = '') THEN
            NEW.status := CASE NEW.status_enum
                WHEN 0 THEN 'pending'
                WHEN 1 THEN 'resolved'
                WHEN 2 THEN 'unresolved'
                WHEN 3 THEN 'failed'
                ELSE 'pending'
            END;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS sync_ingestion_item_status_columns ON ingestion_item;
CREATE TRIGGER sync_ingestion_item_status_columns
    BEFORE INSERT OR UPDATE ON ingestion_item
    FOR EACH ROW
    EXECUTE FUNCTION sync_ingestion_item_status_columns();

-- ===========================================
-- 6. UPDATED_at TRIGGERS
-- ===========================================

CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ingestion.updated_at trigger
DO $$
BEGIN
    ALTER TABLE ingestion
        ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();
END $$;

DROP TRIGGER IF EXISTS update_ingestion_timestamp ON ingestion;
CREATE TRIGGER update_ingestion_timestamp
    BEFORE UPDATE ON ingestion
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

-- ingestion_item.updated_at trigger
DO $$
BEGIN
    ALTER TABLE ingestion_item
        ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();
END $$;

DROP TRIGGER IF EXISTS update_ingestion_item_timestamp ON ingestion_item;
CREATE TRIGGER update_ingestion_item_timestamp
    BEFORE UPDATE ON ingestion_item
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

-- ===========================================
-- 7. VIEWS FOR HUMAN-READABLE LOOKUPS
-- ===========================================

-- Card condition lookup view
CREATE OR REPLACE VIEW v_card_condition_lookup AS
SELECT
    0 AS code, 'mint' AS name, 'Mint' AS display_name, 1 AS sort_order
UNION ALL SELECT 1, 'near_mint', 'Near Mint', 2
UNION ALL SELECT 2, 'lightly_played', 'Lightly Played', 3
UNION ALL SELECT 3, 'moderately_played', 'Moderately Played', 4
UNION ALL SELECT 4, 'heavily_played', 'Heavily Played', 5
UNION ALL SELECT 5, 'damaged', 'Damaged', 6;

-- Audit action lookup view
CREATE OR REPLACE VIEW v_audit_action_lookup AS
SELECT
    0 AS code, 'added' AS name, 'Added' AS display_name
UNION ALL SELECT 1, 'updated', 'Updated'
UNION ALL SELECT 2, 'removed', 'Removed';

-- Ingestion status lookup view
CREATE OR REPLACE VIEW v_ingestion_status_lookup AS
SELECT
    0 AS code, 'pending' AS name, 'Pending' AS display_name
UNION ALL SELECT 1, 'processing', 'Processing'
UNION ALL SELECT 2, 'completed', 'Completed'
UNION ALL SELECT 3, 'failed', 'Failed';

-- Ingestion source lookup view
CREATE OR REPLACE VIEW v_ingestion_source_lookup AS
SELECT
    0 AS code, 'scan' AS name, 'Scan' AS display_name
UNION ALL SELECT 1, 'csv', 'CSV Import'
UNION ALL SELECT 2, 'import', 'Import'
UNION ALL SELECT 3, 'paste', 'Paste'
UNION ALL SELECT 4, 'api', 'API';

-- Ingestion item status lookup view
CREATE OR REPLACE VIEW v_ingestion_item_status_lookup AS
SELECT
    0 AS code, 'pending' AS name, 'Pending' AS display_name
UNION ALL SELECT 1, 'resolved', 'Resolved'
UNION ALL SELECT 2, 'unresolved', 'Unresolved'
UNION ALL SELECT 3, 'failed', 'Failed';

-- ===========================================
-- 8. REINDEX pg_trgm (after DB rebuild)
-- ===========================================
REINDEX INDEX IF EXISTS idx_catalog_item_name_trgm;

-- ===========================================
-- 9. HELPER FUNCTIONS FOR ENUM CONVERSION
-- ===========================================

-- Function to convert condition string to int
CREATE OR REPLACE FUNCTION condition_to_int(cond TEXT) RETURNS SMALLINT AS $$
BEGIN
    RETURN CASE cond
        WHEN 'mint' THEN 0
        WHEN 'near_mint' THEN 1
        WHEN 'lightly_played' THEN 2
        WHEN 'moderately_played' THEN 3
        WHEN 'heavily_played' THEN 4
        WHEN 'damaged' THEN 5
        ELSE 1  -- Default to near_mint
    END;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- Function to convert condition int to string
CREATE OR REPLACE FUNCTION int_to_condition(code SMALLINT) RETURNS TEXT AS $$
BEGIN
    RETURN CASE code
        WHEN 0 THEN 'mint'
        WHEN 1 THEN 'near_mint'
        WHEN 2 THEN 'lightly_played'
        WHEN 3 THEN 'moderately_played'
        WHEN 4 THEN 'heavily_played'
        WHEN 5 THEN 'damaged'
        ELSE 'near_mint'
    END;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- ===========================================
-- 10. CLEANUP INSTRUCTIONS (for later)
-- ===========================================
--
-- After verifying all services use the integer columns:
--
-- 1. Drop old VARCHAR columns:
--    ALTER TABLE library_item DROP COLUMN condition;
--    ALTER TABLE library_item_audit DROP COLUMN action;
--    ALTER TABLE ingestion DROP COLUMN status;
--    ALTER TABLE ingestion DROP COLUMN source;
--    ALTER TABLE ingestion_item DROP COLUMN status;
--
-- 2. Rename *_enum columns to original names:
--    ALTER TABLE library_item RENAME COLUMN condition_enum TO condition;
--    ALTER TABLE library_item_audit RENAME COLUMN action_enum TO action;
--    ALTER TABLE ingestion RENAME COLUMN status_enum TO status;
--    ALTER TABLE ingestion RENAME COLUMN source_enum TO source;
--    ALTER TABLE ingestion_item RENAME COLUMN status_enum TO status;
--
-- 3. Drop sync triggers:
--    DROP TRIGGER sync_library_item_condition_columns ON library_item;
--    DROP TRIGGER sync_ingestion_status_columns ON ingestion;
--    DROP TRIGGER sync_ingestion_item_status_columns ON ingestion_item;
--    DROP FUNCTION sync_library_item_condition_columns();
--    DROP FUNCTION sync_ingestion_status_columns();
--    DROP FUNCTION sync_ingestion_item_status_columns();
--
-- ===========================================
