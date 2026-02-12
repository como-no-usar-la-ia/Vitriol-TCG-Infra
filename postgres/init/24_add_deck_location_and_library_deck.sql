-- ===========================================
-- Migration 24: Add deck location + library_item.deck_id
-- ===========================================
-- Purpose: Support physical decks with location tracking
--
-- Changes:
-- 1. Add location_id to deck (where physical deck is stored)
-- 2. Add deck_id to library_item (cards physically in a deck)
-- 3. Add constraint: card is in location XOR deck (not both)
-- ===========================================

-- -------------------------------------------
-- 1. Add location_id to deck table
-- -------------------------------------------
ALTER TABLE deck
    ADD COLUMN IF NOT EXISTS location_id UUID REFERENCES library_location(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_deck_location ON deck(location_id);

COMMENT ON COLUMN deck.location_id IS 'Physical storage location. NULL = theoretical deck only (not assembled)';

-- -------------------------------------------
-- 2. Add deck_id to library_item table
-- -------------------------------------------
ALTER TABLE library_item
    ADD COLUMN IF NOT EXISTS deck_id UUID REFERENCES deck(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_library_item_deck ON library_item(deck_id);

COMMENT ON COLUMN library_item.deck_id IS 'Deck this card is physically in. If set, location is derived from deck.location_id';

-- -------------------------------------------
-- 3. Add constraint: location_id XOR deck_id
--    A card can be in a location OR in a deck, not both
--    (but can be in neither = unassigned)
-- -------------------------------------------
ALTER TABLE library_item
    ADD CONSTRAINT chk_library_item_single_placement
    CHECK (NOT (location_id IS NOT NULL AND deck_id IS NOT NULL));

-- -------------------------------------------
-- 4. Update unique constraint to include deck_id
--    Current: UNIQUE(library_id, catalog_item_id, condition, language, is_foil, location_id)
--    New: include deck_id in the unique key
-- -------------------------------------------

-- First drop the old constraint (need to find its name)
DO $$
DECLARE
    constraint_name TEXT;
BEGIN
    SELECT conname INTO constraint_name
    FROM pg_constraint
    WHERE conrelid = 'library_item'::regclass
      AND contype = 'u'
      AND conname LIKE '%library_id%catalog_item_id%';

    IF constraint_name IS NOT NULL THEN
        EXECUTE format('ALTER TABLE library_item DROP CONSTRAINT %I', constraint_name);
    END IF;
END $$;

-- Add new unique constraint with deck_id
-- Note: PostgreSQL treats NULL as distinct in unique constraints, so:
--   (deck_id=NULL, location_id=X) and (deck_id=NULL, location_id=Y) are different
--   (deck_id=A, location_id=NULL) and (deck_id=B, location_id=NULL) are different
ALTER TABLE library_item
    ADD CONSTRAINT uq_library_item_pile
    UNIQUE(library_id, catalog_item_id, condition, language, is_foil, location_id, deck_id);

-- -------------------------------------------
-- 5. Add trigger to sync deck.card_count
--    When cards are added/removed from deck via library_item
-- -------------------------------------------
CREATE OR REPLACE FUNCTION update_deck_card_count()
RETURNS TRIGGER AS $$
DECLARE
    target_deck_id UUID;
BEGIN
    -- Determine which deck(s) need updating
    IF TG_OP = 'DELETE' THEN
        target_deck_id := OLD.deck_id;
    ELSIF TG_OP = 'INSERT' THEN
        target_deck_id := NEW.deck_id;
    ELSIF TG_OP = 'UPDATE' THEN
        -- If deck_id changed, update both old and new deck
        IF OLD.deck_id IS DISTINCT FROM NEW.deck_id THEN
            IF OLD.deck_id IS NOT NULL THEN
                UPDATE deck SET card_count = (
                    SELECT COALESCE(SUM(quantity), 0)
                    FROM library_item
                    WHERE deck_id = OLD.deck_id
                ) WHERE id = OLD.deck_id;
            END IF;
            target_deck_id := NEW.deck_id;
        ELSE
            target_deck_id := NEW.deck_id;
        END IF;
    END IF;

    -- Update the target deck's card count
    IF target_deck_id IS NOT NULL THEN
        UPDATE deck SET card_count = (
            SELECT COALESCE(SUM(quantity), 0)
            FROM library_item
            WHERE deck_id = target_deck_id
        ) WHERE id = target_deck_id;
    END IF;

    RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_library_item_deck_card_count_insert
AFTER INSERT ON library_item
FOR EACH ROW
WHEN (NEW.deck_id IS NOT NULL)
EXECUTE FUNCTION update_deck_card_count();

CREATE TRIGGER trg_library_item_deck_card_count_update
AFTER UPDATE ON library_item
FOR EACH ROW
WHEN (NEW.deck_id IS DISTINCT FROM OLD.deck_id)
EXECUTE FUNCTION update_deck_card_count();

CREATE TRIGGER trg_library_item_deck_card_count_delete
AFTER DELETE ON library_item
FOR EACH ROW
WHEN (OLD.deck_id IS NOT NULL)
EXECUTE FUNCTION update_deck_card_count();

-- -------------------------------------------
-- 6. Helper view: All cards with effective location
--    Resolves location from deck if deck_id is set
-- -------------------------------------------
CREATE OR REPLACE VIEW library_item_with_location AS
SELECT
    li.*,
    COALESCE(li.location_id, d.location_id) AS effective_location_id
FROM library_item li
LEFT JOIN deck d ON li.deck_id = d.id;

COMMENT ON VIEW library_item_with_location IS 'Library items with resolved location. If item is in a deck, effective_location_id comes from deck.location_id';
