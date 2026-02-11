-- ===========================================
-- Migration 21: Make ingestion.source nullable
-- ===========================================
--
-- This is a temporary patch to allow the ingestion service to work
-- while we complete the enum normalization. The old `source` VARCHAR
-- column is deprecated in favor of `source_enum` SMALLINT.
--
-- This will be removed in a future migration when we drop the old column.
--
-- Author: Claude Code
-- Date: 2026-02-10
--
-- ===========================================

-- Make ingestion.source column nullable
ALTER TABLE ingestion ALTER COLUMN source DROP NOT NULL;

-- Also make ingestion.status nullable for consistency
ALTER TABLE ingestion ALTER COLUMN status DROP NOT NULL;

-- Make ingestion_item.status nullable for consistency
ALTER TABLE ingestion_item ALTER COLUMN status DROP NOT NULL;

RAISE NOTICE 'Deprecated VARCHAR columns made nullable';
