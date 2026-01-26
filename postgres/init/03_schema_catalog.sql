-- ===========================================
-- Catalog Schema: Card Repository
-- ===========================================

-- -------------------------------------------
-- Catalog Items (Global Card Repository)
-- -------------------------------------------
CREATE TABLE catalog_item (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    game_id             UUID NOT NULL REFERENCES game(id),

    -- Card identification
    canonical_name      VARCHAR(300) NOT NULL,
    set_code            VARCHAR(20) NOT NULL,
    collector_number    VARCHAR(20) NOT NULL,

    -- Card details
    rarity              VARCHAR(20),
    type_line           VARCHAR(300),
    oracle_text         TEXT,
    mana_cost           VARCHAR(100),
    cmc                 DECIMAL(5,2),

    -- Game-specific attributes (flexible schema)
    attributes          JSONB DEFAULT '{}',

    -- Images
    image_uri           TEXT,
    image_uri_small     TEXT,

    -- Metadata
    released_at         DATE,
    is_reprint          BOOLEAN DEFAULT FALSE,
    is_digital          BOOLEAN DEFAULT FALSE,

    -- Timestamps
    created_at          TIMESTAMPTZ DEFAULT NOW(),
    updated_at          TIMESTAMPTZ DEFAULT NOW(),

    -- Unique constraints
    UNIQUE(game_id, set_code, collector_number)
);

-- Indexes for common queries
CREATE INDEX idx_catalog_item_game ON catalog_item(game_id);
CREATE INDEX idx_catalog_item_name ON catalog_item(canonical_name);
CREATE INDEX idx_catalog_item_set ON catalog_item(set_code);
CREATE INDEX idx_catalog_item_name_trgm ON catalog_item USING gin(canonical_name gin_trgm_ops);

-- -------------------------------------------
-- External IDs (Scryfall, TCGPlayer, etc.)
-- -------------------------------------------
CREATE TABLE catalog_item_external_id (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    catalog_item_id UUID NOT NULL REFERENCES catalog_item(id) ON DELETE CASCADE,
    source          VARCHAR(50) NOT NULL,         -- 'scryfall', 'tcgplayer', 'gatherer'
    external_id     VARCHAR(200) NOT NULL,
    external_uri    TEXT,
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(catalog_item_id, source),
    UNIQUE(source, external_id)
);

CREATE INDEX idx_catalog_external_source ON catalog_item_external_id(source, external_id);

-- -------------------------------------------
-- Catalog Embeddings (for semantic search)
-- -------------------------------------------
CREATE TABLE catalog_embedding (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    catalog_item_id     UUID NOT NULL REFERENCES catalog_item(id) ON DELETE CASCADE UNIQUE,

    -- Vector embedding (1536 dimensions for OpenAI embeddings)
    embedding           vector(1536),

    -- Embedding metadata
    embedding_model     VARCHAR(100) NOT NULL,
    embedding_version   INTEGER DEFAULT 1,

    -- Pre-computed filters for hybrid search
    filters             JSONB DEFAULT '{}',       -- {colors: [], types: [], set_code: ""}

    -- Debug/audit
    doc_text            TEXT,                     -- Original text used for embedding

    created_at          TIMESTAMPTZ DEFAULT NOW(),
    updated_at          TIMESTAMPTZ DEFAULT NOW()
);

-- HNSW index for fast approximate nearest neighbor search
CREATE INDEX idx_catalog_embedding_vector ON catalog_embedding
    USING hnsw (embedding vector_cosine_ops)
    WITH (m = 16, ef_construction = 64);

CREATE INDEX idx_catalog_embedding_filters ON catalog_embedding USING gin(filters);
