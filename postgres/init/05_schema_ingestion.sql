-- ===========================================
-- Ingestion Schema: Card Import Processing
-- ===========================================

-- -------------------------------------------
-- Ingestion Batches
-- -------------------------------------------
CREATE TABLE ingestion (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id       UUID NOT NULL REFERENCES tenant(id),
    user_id         VARCHAR(200) NOT NULL,
    game_id         UUID REFERENCES game(id),

    -- Source information
    source          VARCHAR(20) NOT NULL,         -- 'scan', 'csv', 'import', 'paste'

    -- Raw data
    raw_payload     JSONB NOT NULL,               -- Original input data
    image_ref       TEXT,                         -- S3/storage reference for scans

    -- Processing status
    status          VARCHAR(20) DEFAULT 'pending', -- pending, processing, completed, failed
    error_code      VARCHAR(50),
    error_message   TEXT,

    -- Stats
    total_items     INTEGER DEFAULT 0,
    resolved_items  INTEGER DEFAULT 0,
    failed_items    INTEGER DEFAULT 0,

    -- Tracing
    correlation_id  VARCHAR(100) NOT NULL,
    idempotency_key VARCHAR(100),

    -- Timestamps
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    started_at      TIMESTAMPTZ,
    completed_at    TIMESTAMPTZ,

    UNIQUE(idempotency_key)
);

CREATE INDEX idx_ingestion_tenant ON ingestion(tenant_id);
CREATE INDEX idx_ingestion_user ON ingestion(tenant_id, user_id);
CREATE INDEX idx_ingestion_status ON ingestion(status);
CREATE INDEX idx_ingestion_correlation ON ingestion(correlation_id);

-- -------------------------------------------
-- Ingestion Items (Individual Cards)
-- -------------------------------------------
CREATE TABLE ingestion_item (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    ingestion_id    UUID NOT NULL REFERENCES ingestion(id) ON DELETE CASCADE,
    item_index      INTEGER NOT NULL,

    -- Input
    raw_text        TEXT NOT NULL,
    quantity        INTEGER DEFAULT 1,
    metadata        JSONB DEFAULT '{}',

    -- Resolution result
    status          VARCHAR(20) DEFAULT 'pending', -- pending, resolved, unresolved, failed
    catalog_item_id UUID REFERENCES catalog_item(id),

    -- For ambiguous matches
    candidates      JSONB DEFAULT '[]',           -- [{catalog_item_id, confidence, name}]
    resolution_reason VARCHAR(50),                -- 'ambiguous', 'not_found', '__REDACTADO_AUTHORIZATION__'

    -- Timestamps
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    resolved_at     TIMESTAMPTZ,

    UNIQUE(ingestion_id, item_index)
);

CREATE INDEX idx_ingestion_item_ingestion ON ingestion_item(ingestion_id);
CREATE INDEX idx_ingestion_item_status ON ingestion_item(status);
