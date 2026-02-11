-- Migration 001: Add missing indexes to catalog_item table
-- Created: 2026-01-29
-- Description: Add performance indexes for frequently queried columns

-- Index for filtering by type_line (e.g., "Instant", "Creature")
CREATE INDEX IF NOT EXISTS idx_catalog_item_type_line
ON catalog_item(type_line);

-- Composite index for name + set lookup (common search pattern)
CREATE INDEX IF NOT EXISTS idx_catalog_item_name_set
ON catalog_item(canonical_name, set_code);

-- Index for set_code filtering (used in advanced filters)
CREATE INDEX IF NOT EXISTS idx_catalog_item_set_code
ON catalog_item(set_code);

-- Index for game filtering
CREATE INDEX IF NOT EXISTS idx_catalog_item_game_id
ON catalog_item(game_id);

-- Partial index for cards with images (commonly queried)
CREATE INDEX IF NOT EXISTS idx_catalog_item_has_image
ON catalog_item(id)
WHERE image_uri IS NOT NULL;

-- Comment on migration
COMMENT ON MIGRATION IS 'Added performance indexes to catalog_item table';
