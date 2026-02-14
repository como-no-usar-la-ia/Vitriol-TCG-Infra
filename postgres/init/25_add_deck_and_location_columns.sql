-- Migration: Add deck_id and location columns for full feature support
-- Date: 2026-02-14
-- Description: Adds missing columns for deck management and locations

-- =============================================================================
-- 1. Add deck_id to library_item (for cards in decks)
-- =============================================================================

ALTER TABLE library_item ADD COLUMN IF NOT EXISTS deck_id UUID REFERENCES deck(id) ON DELETE SET NULL;

-- Add index for deck lookups
CREATE INDEX IF NOT EXISTS idx_library_item_deck ON library_item(deck_id);

-- Drop old unique constraint and add new one with deck_id
ALTER TABLE library_item DROP CONSTRAINT IF EXISTS library_item_library_id_catalog_item_id_condition_language__key;
ALTER TABLE library_item ADD CONSTRAINT uq_library_item_pile UNIQUE (library_id, catalog_item_id, condition, language, is_foil, location_id, deck_id);

-- Add check constraint for single placement (card can be in location OR deck, not both)
ALTER TABLE library_item DROP CONSTRAINT IF EXISTS chk_library_item_single_placement;
ALTER TABLE library_item ADD CONSTRAINT chk_library_item_single_placement CHECK (NOT (location_id IS NOT NULL AND deck_id IS NOT NULL));

-- =============================================================================
-- 2. Add location_id to deck (for deck storage location)
-- =============================================================================

ALTER TABLE deck ADD COLUMN IF NOT EXISTS location_id UUID REFERENCES library_location(id) ON DELETE SET NULL;

-- Add index for location lookups
CREATE INDEX IF NOT EXISTS idx_deck_location ON deck(location_id);

-- =============================================================================
-- 3. Add location_type to library_location (for container types)
-- =============================================================================

ALTER TABLE library_location ADD COLUMN IF NOT EXISTS location_type VARCHAR(50);

-- Add index for type filtering
CREATE INDEX IF NOT EXISTS idx_library_location_type ON library_location(location_type);

-- =============================================================================
-- 4. Rename meta to metadata (consistency with model)
-- =============================================================================

ALTER TABLE library_location RENAME COLUMN meta TO metadata;

-- =============================================================================
-- Comments
-- =============================================================================

COMMENT ON COLUMN library_item.deck_id IS 'FK to deck - set when card is physically stored in a deck';
COMMENT ON COLUMN deck.location_id IS 'FK to library_location - physical storage location of the deck';
COMMENT ON COLUMN library_location.location_type IS 'Type of container: binder, box, sleeve, etc.';
COMMENT ON COLUMN library_location.metadata IS 'JSON metadata for location properties';
