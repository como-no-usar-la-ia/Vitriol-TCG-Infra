-- Migration 22: Add sync trigger for library_item_audit action ↔ action_enum
-- Date: 2026-02-10
-- Purpose: Keep VARCHAR action and SMALLINT action_enum columns in sync during transition period
-- Pattern: Matches existing sync triggers in 14_normalize_enums_to_int.sql

-- Function to sync library_item_audit action columns
CREATE OR REPLACE FUNCTION sync_library_item_audit_action_columns()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' OR TG_OP = 'UPDATE' THEN
        -- Sync from VARCHAR to INTEGER
        IF NEW.action IS NOT NULL AND NEW.action_enum = 0 THEN
            NEW.action_enum := CASE NEW.action
                WHEN 'added' THEN 0
                WHEN 'updated' THEN 1
                WHEN 'removed' THEN 2
                ELSE 0
            END;
        END IF;
        -- Sync from INTEGER to VARCHAR
        IF NEW.action_enum IS NOT NULL AND (NEW.action IS NULL OR NEW.action = '') THEN
            NEW.action := CASE NEW.action_enum
                WHEN 0 THEN 'added'
                WHEN 1 THEN 'updated'
                WHEN 2 THEN 'removed'
                ELSE 'added'
            END;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS sync_library_item_audit_action_columns ON library_item_audit;
CREATE TRIGGER sync_library_item_audit_action_columns
    BEFORE INSERT OR UPDATE ON library_item_audit
    FOR EACH ROW
    EXECUTE FUNCTION sync_library_item_audit_action_columns();
