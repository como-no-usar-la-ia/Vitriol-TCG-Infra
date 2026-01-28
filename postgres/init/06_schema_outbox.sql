-- ===========================================
-- Outbox Pattern: Transactional Events
-- ===========================================

-- -------------------------------------------
-- Outbox Events (for reliable publishing)
-- -------------------------------------------
CREATE TABLE outbox_event (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),

    -- Event routing
    topic           VARCHAR(200) NOT NULL,        -- NATS subject
    partition_key   VARCHAR(200),                 -- tenant_id:user_id

    -- Event data
    event_id        UUID NOT NULL,
    event_type      VARCHAR(200) NOT NULL,
    payload         JSONB NOT NULL,

    -- Publishing status
    published_at    TIMESTAMPTZ,
    retry_count     INTEGER DEFAULT 0,
    last_error      TEXT,

    -- Timestamps
    occurred_at     TIMESTAMPTZ NOT NULL,
    created_at      TIMESTAMPTZ DEFAULT NOW()
);

-- Index for publisher to find unpublished events
CREATE INDEX idx_outbox_unpublished ON outbox_event(occurred_at)
    WHERE published_at IS NULL;

-- Index for cleanup of old published events
CREATE INDEX idx_outbox_published ON outbox_event(published_at)
    WHERE published_at IS NOT NULL;

-- -------------------------------------------
-- Processed Events (for idempotent consumers)
-- -------------------------------------------
CREATE TABLE processed_event (
    event_id        UUID NOT NULL,
    consumer_name   VARCHAR(100) NOT NULL,
    processed_at    TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (event_id, consumer_name)
);

CREATE INDEX idx_processed_event_consumer ON processed_event(consumer_name, processed_at);

-- -------------------------------------------
-- Outbox Poison (failed events that exceeded retry limit)
-- -------------------------------------------
CREATE TABLE outbox_poison (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    original_id     UUID NOT NULL,              -- Original outbox_event.id
    topic           VARCHAR(200) NOT NULL,      -- NATS subject
    event_id        UUID NOT NULL,
    event_type      VARCHAR(200) NOT NULL,
    payload         JSONB NOT NULL,
    retry_count     INTEGER NOT NULL,
    last_error      TEXT,
    moved_at        TIMESTAMPTZ DEFAULT NOW()
);

-- Index for querying poison events
CREATE INDEX idx_outbox_poison_moved_at ON outbox_poison(moved_at DESC);
CREATE INDEX idx_outbox_poison_event_id ON outbox_poison(event_id);

-- -------------------------------------------
-- Cleanup function for old outbox events
-- -------------------------------------------
CREATE OR REPLACE FUNCTION cleanup_old_outbox_events(retention_days INTEGER DEFAULT 7)
RETURNS INTEGER AS $$
DECLARE
    deleted_count INTEGER;
BEGIN
    DELETE FROM outbox_event
    WHERE published_at IS NOT NULL
      AND published_at < NOW() - (retention_days || ' days')::INTERVAL;

    GET DIAGNOSTICS deleted_count = ROW_COUNT;
    RETURN deleted_count;
END;
$$ LANGUAGE plpgsql;
