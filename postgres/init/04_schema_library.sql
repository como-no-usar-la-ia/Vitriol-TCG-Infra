-- ===========================================
-- Library Schema: User Collections
-- ===========================================

-- -------------------------------------------
-- User Library (Collection Container)
-- -------------------------------------------
CREATE TABLE user_library (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id       UUID NOT NULL REFERENCES tenant(id),
    user_id         VARCHAR(200) NOT NULL,        -- External user ID
    name            VARCHAR(200) DEFAULT 'My Collection',
    settings        JSONB DEFAULT '{}',
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(tenant_id, user_id)
);

CREATE INDEX idx_user_library_tenant ON user_library(tenant_id);
CREATE INDEX idx_user_library_user ON user_library(tenant_id, user_id);

-- -------------------------------------------
-- Library Locations (Binders, Boxes, etc.)
-- -------------------------------------------
CREATE TABLE library_location (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    library_id      UUID NOT NULL REFERENCES user_library(id) ON DELETE CASCADE,
    name            VARCHAR(200) NOT NULL,
    description     TEXT,
    meta            JSONB DEFAULT '{}',
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(library_id, name)
);

CREATE INDEX idx_library_location_library ON library_location(library_id);

-- -------------------------------------------
-- Library Items (User's Cards)
-- -------------------------------------------
CREATE TABLE library_item (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    library_id      UUID NOT NULL REFERENCES user_library(id) ON DELETE CASCADE,
    catalog_item_id UUID NOT NULL REFERENCES catalog_item(id),

    -- Quantity and condition
    quantity        INTEGER NOT NULL DEFAULT 1 CHECK (quantity >= 0),
    condition       VARCHAR(20) DEFAULT 'near_mint',
    language        VARCHAR(10) DEFAULT 'en',
    is_foil         BOOLEAN DEFAULT FALSE,

    -- Organization
    location_id     UUID REFERENCES library_location(id) ON DELETE SET NULL,
    tags            TEXT[] DEFAULT '{}',
    notes           TEXT,

    -- Pricing
    purchase_price  DECIMAL(10,2),
    purchase_date   DATE,

    -- Timestamps
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW(),

    -- A "pile" is uniquely identified by these attributes
    UNIQUE(library_id, catalog_item_id, condition, language, is_foil, location_id)
);

-- Critical indexes for library queries
CREATE INDEX idx_library_item_library ON library_item(library_id);
CREATE INDEX idx_library_item_catalog ON library_item(library_id, catalog_item_id);
CREATE INDEX idx_library_item_location ON library_item(location_id);
CREATE INDEX idx_library_item_tags ON library_item USING gin(tags);

-- -------------------------------------------
-- Library Item Audit Trail
-- -------------------------------------------
CREATE TABLE library_item_audit (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    library_item_id UUID NOT NULL,                -- Not FK, item might be deleted
    library_id      UUID NOT NULL,

    -- Audit info
    action          VARCHAR(20) NOT NULL,         -- 'added', 'updated', 'removed'
    delta           JSONB NOT NULL,               -- {quantity: +2} or {condition: "played"}
    actor           VARCHAR(200),                 -- Who made the change
    reason          TEXT,                         -- Why (batch import, manual, etc.)

    -- Context
    correlation_id  VARCHAR(100),

    occurred_at     TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_library_audit_item ON library_item_audit(library_item_id);
CREATE INDEX idx_library_audit_library ON library_item_audit(library_id);
CREATE INDEX idx_library_audit_time ON library_item_audit(occurred_at);
