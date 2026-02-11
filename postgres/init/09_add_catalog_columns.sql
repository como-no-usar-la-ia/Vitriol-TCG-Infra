-- Migration: Add missing columns to catalog_item table
-- Date: 2026-02-09
-- Description: Add set_name and price columns to catalog_item

-- Add set_name column
ALTER TABLE catalog_item
ADD COLUMN IF NOT EXISTS set_name VARCHAR(300);

-- Add price columns (stored as integers in cents/eurocents)
ALTER TABLE catalog_item
ADD COLUMN IF NOT EXISTS price_usd INTEGER,
ADD COLUMN IF NOT EXISTS price_usd_foil INTEGER,
ADD COLUMN IF NOT EXISTS price_eur INTEGER;

-- Create indexes for performance
CREATE INDEX IF NOT EXISTS idx_catalog_item_set_name ON catalog_item(set_name);
CREATE INDEX IF NOT EXISTS idx_catalog_item_price_usd ON catalog_item(price_usd);
CREATE INDEX IF NOT EXISTS idx_catalog_item_price_usd_foil ON catalog_item(price_usd_foil);
CREATE INDEX IF NOT EXISTS idx_catalog_item_price_eur ON catalog_item(price_eur);

-- Add comment for documentation
COMMENT ON COLUMN catalog_item.set_name IS 'Full name of the card set (e.g., "Dominaria United")';
COMMENT ON COLUMN catalog_item.price_usd IS 'Price in USD cents (e.g., 1499 = $14.99)';
COMMENT ON COLUMN catalog_item.price_usd_foil IS 'Foil price in USD cents';
COMMENT ON COLUMN catalog_item.price_eur IS 'Price in EUR cents (e.g., 1299 = €12.99)';
