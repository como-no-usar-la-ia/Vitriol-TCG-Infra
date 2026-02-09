-- Add condition_enum column to library_item table
-- This column stores the validated enum value for card condition

ALTER TABLE library_item ADD COLUMN IF NOT EXISTS condition_enum VARCHAR(20);

-- Add comment
COMMENT ON COLUMN library_item.condition_enum IS 'Card condition enum (for validation)';

-- Set default value for existing rows
UPDATE library_item SET condition_enum = 'near_mint' WHERE condition_enum IS NULL;

-- Set default for new rows
ALTER TABLE library_item ALTER COLUMN condition_enum SET DEFAULT 'near_mint';

-- Create index for faster filtering
CREATE INDEX IF NOT EXISTS idx_library_item_condition_enum ON library_item(condition_enum);
