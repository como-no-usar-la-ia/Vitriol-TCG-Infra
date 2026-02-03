-- Migration 002: Add missing indexes to library_item table
-- Created: 2026-01-29
-- Description: Add performance indexes for filtering and sorting

-- Index for condition filtering (used in advanced filters)
CREATE INDEX IF NOT EXISTS idx_library_item_condition
ON library_item(condition);

-- Index for price range filtering (used in advanced filters)
CREATE INDEX IF NOT EXISTS idx_library_item_purchase_price
ON library_item(purchase_price)
WHERE purchase_price IS NOT NULL;

-- Index for foil filtering
CREATE INDEX IF NOT EXISTS idx_library_item_is_foil
ON library_item(is_foil)
WHERE is_foil = TRUE;

-- Composite index for location lookup (common query pattern)
CREATE INDEX IF NOT EXISTS idx_library_item_location
ON library_item(location_id)
WHERE location_id IS NOT NULL;

-- Index for catalog_item_id (frequent joins)
CREATE INDEX IF NOT EXISTS idx_library_item_catalog_card_id
ON library_item(catalog_card_id);

-- Index for created_at sorting (recent items)
CREATE INDEX IF NOT EXISTS idx_library_item_created_at
ON library_item(created_at DESC);

-- Comment on migration
COMMENT ON MIGRATION IS 'Added performance indexes to library_item table';
