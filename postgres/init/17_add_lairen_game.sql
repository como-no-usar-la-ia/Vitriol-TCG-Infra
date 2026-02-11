-- ===========================================
-- Add Lairen TCG to supported games
-- ===========================================

-- Add Lairen TCG as a new supported game
INSERT INTO game (code, name)
VALUES ('lairen', 'Lairen TCG')
ON CONFLICT (code) DO NOTHING;

-- Add Lairen format (standard/default deck building rules)
-- Lairen uses: 40 card minimum deck, 3 copies max per card (based on typical TCG rules)
INSERT INTO game_format (game_id, code, name, constraints)
SELECT
    g.id,
    'standard',
    'Standard',
    '{"min_deck_size": 40, "max_copies": 3, "sideboard_size": 10}'::jsonb
FROM game g
WHERE g.code = 'lairen'
ON CONFLICT DO NOTHING;

-- Add Lairen-specific attributes to the schema documentation
-- This is a comment for reference; actual validation is done by the catalog service
COMMENT ON TABLE game IS 'Supported trading card games (MTG, Pokemon, Yu-Gi-Oh, Lairen)';
