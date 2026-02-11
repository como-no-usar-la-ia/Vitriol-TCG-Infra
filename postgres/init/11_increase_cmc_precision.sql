-- Increase CMC precision to support cards like Gleemax (CMC: 1,000,000)
-- Created: 2026-02-09

ALTER TABLE catalog_item
ALTER COLUMN cmc TYPE NUMERIC(10, 2);

-- Verify
\d catalog_item
