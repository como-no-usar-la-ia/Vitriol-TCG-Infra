-- Migration 003: Standardize column naming (meta -> metadata)
-- Created: 2026-01-29
-- Description: Rename meta column to metadata for consistency

-- Rename column in library_location table
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'library_location'
        AND column_name = 'meta'
    ) THEN
        ALTER TABLE library_location
        RENAME COLUMN meta TO metadata;

        RAISE NOTICE 'Column library_location.meta renamed to metadata';
    ELSE
        RAISE NOTICE 'Column library_location.meta does not exist, skipping';
    END IF;
END $$;

-- Note: If there are other tables with 'meta' columns, add them here
-- ingestion_item uses 'metadata' already, so no change needed there

-- Comment on migration
COMMENT ON MIGRATION IS 'Standardized column naming: meta -> metadata';
