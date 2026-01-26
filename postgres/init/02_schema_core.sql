-- ===========================================
-- Core Schema: Games, Formats, Tenants
-- ===========================================

-- -------------------------------------------
-- Games (MTG, Pokemon, Yu-Gi-Oh, etc.)
-- -------------------------------------------
CREATE TABLE game (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code            VARCHAR(20) UNIQUE NOT NULL,  -- 'mtg', 'pokemon', 'yugioh'
    name            VARCHAR(100) NOT NULL,
    is_active       BOOLEAN DEFAULT TRUE,
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_game_code ON game(code);

-- -------------------------------------------
-- Game Formats (Commander, Standard, etc.)
-- -------------------------------------------
CREATE TABLE game_format (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    game_id         UUID NOT NULL REFERENCES game(id),
    code            VARCHAR(50) NOT NULL,         -- 'commander', 'standard'
    name            VARCHAR(100) NOT NULL,
    ruleset_version VARCHAR(20),
    constraints     JSONB DEFAULT '{}',           -- deck size, card limits, etc.
    is_active       BOOLEAN DEFAULT TRUE,
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(game_id, code)
);

CREATE INDEX idx_game_format_game ON game_format(game_id);

-- -------------------------------------------
-- Game Attribute Schema (for typed attributes)
-- -------------------------------------------
CREATE TABLE game_attribute_schema (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    game_id         UUID NOT NULL REFERENCES game(id),
    schema_version  INTEGER NOT NULL DEFAULT 1,
    json_schema     JSONB NOT NULL,               -- JSON Schema for card attributes
    is_current      BOOLEAN DEFAULT TRUE,
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(game_id, schema_version)
);

-- -------------------------------------------
-- Tenants (for multi-tenancy)
-- -------------------------------------------
CREATE TABLE tenant (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code            VARCHAR(50) UNIQUE NOT NULL,
    name            VARCHAR(200) NOT NULL,
    is_active       BOOLEAN DEFAULT TRUE,
    settings        JSONB DEFAULT '{}',
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW()
);

-- Insert default tenant for development
INSERT INTO tenant (code, name) VALUES ('default', 'Default Tenant');

-- Insert MTG as the first game
INSERT INTO game (code, name) VALUES ('mtg', 'Magic: The Gathering');

-- Insert common MTG formats
INSERT INTO game_format (game_id, code, name, constraints)
SELECT
    g.id,
    f.code,
    f.name,
    f.constraints::jsonb
FROM game g
CROSS JOIN (VALUES
    ('standard', 'Standard', '{"min_deck_size": 60, "max_copies": 4}'),
    ('modern', 'Modern', '{"min_deck_size": 60, "max_copies": 4}'),
    ('legacy', 'Legacy', '{"min_deck_size": 60, "max_copies": 4}'),
    ('vintage', 'Vintage', '{"min_deck_size": 60, "max_copies": 4}'),
    ('commander', 'Commander', '{"deck_size": 100, "max_copies": 1, "requires_commander": true}'),
    ('pioneer', 'Pioneer', '{"min_deck_size": 60, "max_copies": 4}'),
    ('pauper', 'Pauper', '{"min_deck_size": 60, "max_copies": 4, "rarity": "common"}')
) AS f(code, name, constraints)
WHERE g.code = 'mtg';
