-- Migration: Add location_type column to library_location
-- Date: 2026-02-09
-- Description: Adds location_type field to support categorizing locations (binder, box, sleeve, deck, etc.)

-- Add location_type column
ALTER TABLE library_location
ADD COLUMN IF NOT EXISTS location_type VARCHAR(50);

-- Add comment for documentation
COMMENT ON COLUMN library_location.location_type IS 'Type of location: binder, box, sleeve, deck, other, etc.';

-- Add index for filtering by location_type
CREATE INDEX IF NOT EXISTS idx_library_location_type ON library_location(location_type);
