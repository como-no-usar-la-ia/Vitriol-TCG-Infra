-- ===========================================
-- Deck Schema: Deck Building
-- ===========================================

-- -------------------------------------------
-- Decks
-- -------------------------------------------
CREATE TABLE deck (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id       UUID NOT NULL REFERENCES tenant(id),
    user_id         VARCHAR(200) NOT NULL,
    game_id         UUID NOT NULL REFERENCES game(id),
    format_id       UUID REFERENCES game_format(id),

    -- Deck info
    name            VARCHAR(200) NOT NULL,
    description     TEXT,

    -- Commander (if applicable)
    commander_id    UUID REFERENCES catalog_item(id),

    -- Generation info
    is_generated    BOOLEAN DEFAULT FALSE,
    generation_request_id UUID,
    strategy_notes  TEXT,

    -- Stats (denormalized for quick access)
    card_count      INTEGER DEFAULT 0,
    estimated_price DECIMAL(10,2),

    -- Status
    is_public       BOOLEAN DEFAULT FALSE,
    is_archived     BOOLEAN DEFAULT FALSE,

    -- Timestamps
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_deck_tenant ON deck(tenant_id);
CREATE INDEX idx_deck_user ON deck(tenant_id, user_id);
CREATE INDEX idx_deck_format ON deck(format_id);

-- -------------------------------------------
-- Deck Cards
-- -------------------------------------------
CREATE TABLE deck_card (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    deck_id         UUID NOT NULL REFERENCES deck(id) ON DELETE CASCADE,
    catalog_item_id UUID NOT NULL REFERENCES catalog_item(id),

    -- Quantity and zone
    quantity        INTEGER NOT NULL DEFAULT 1 CHECK (quantity > 0),
    zone            VARCHAR(20) DEFAULT 'main',   -- 'main', 'sideboard', 'maybeboard'
    category        VARCHAR(50),                  -- 'creature', 'land', 'spell', etc.

    -- Ownership tracking
    is_owned        BOOLEAN DEFAULT FALSE,

    -- Timestamps
    created_at      TIMESTAMPTZ DEFAULT NOW(),

    UNIQUE(deck_id, catalog_item_id, zone)
);

CREATE INDEX idx_deck_card_deck ON deck_card(deck_id);
CREATE INDEX idx_deck_card_catalog ON deck_card(catalog_item_id);

-- -------------------------------------------
-- Deck Generation Requests
-- -------------------------------------------
CREATE TABLE deck_generation_request (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id       UUID NOT NULL REFERENCES tenant(id),
    user_id         VARCHAR(200) NOT NULL,

    -- Request parameters
    game_id         UUID NOT NULL REFERENCES game(id),
    format_id       UUID REFERENCES game_format(id),
    strategy        VARCHAR(100),
    commander_id    UUID REFERENCES catalog_item(id),
    constraints     JSONB DEFAULT '{}',

    -- Status
    status          VARCHAR(20) DEFAULT 'pending', -- pending, processing, completed, failed
    error_code      VARCHAR(50),
    error_message   TEXT,

    -- Result
    deck_id         UUID REFERENCES deck(id),

    -- Tracing
    correlation_id  VARCHAR(100) NOT NULL,

    -- Timestamps
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    started_at      TIMESTAMPTZ,
    completed_at    TIMESTAMPTZ
);

CREATE INDEX idx_deck_gen_tenant ON deck_generation_request(tenant_id);
CREATE INDEX idx_deck_gen_status ON deck_generation_request(status);
