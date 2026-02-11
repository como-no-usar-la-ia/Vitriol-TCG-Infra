-- BFF General Audit Log Schema
-- Provides persistent audit trail for all important BFF service events
-- including authentication, workflow, and security events.

-- Audit Log Table
CREATE TABLE IF NOT EXISTS audit_log (
    -- Primary key
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    -- Service identification
    service_name VARCHAR(100) NOT NULL DEFAULT 'bff-service',

    -- Event details
    event_type VARCHAR(100) NOT NULL,          -- login_success, item_added, item_deleted, etc.
    event_category VARCHAR(50) NOT NULL,       -- auth, workflow, security
    success BOOLEAN NOT NULL DEFAULT true,

    -- Context
    tenant_id VARCHAR(255) NOT NULL,
    user_id UUID,

    -- Request info
    request_id VARCHAR(100),
    correlation_id VARCHAR(100),
    ip_address VARCHAR(45),                    -- IPv6 compatible
    user_agent VARCHAR(500),

    -- Event details
    details JSONB,
    error_message TEXT,

    -- Timestamps
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL DEFAULT NOW() + INTERVAL '90 days'
);

-- Indexes for efficient querying
CREATE INDEX IF NOT EXISTS idx_audit_log_tenant_id ON audit_log(tenant_id);
CREATE INDEX IF NOT EXISTS idx_audit_log_user_id ON audit_log(user_id);
CREATE INDEX IF NOT EXISTS idx_audit_log_event_type ON audit_log(event_type);
CREATE INDEX IF NOT EXISTS idx_audit_log_event_category ON audit_log(event_category);
CREATE INDEX IF NOT EXISTS idx_audit_log_occurred_at ON audit_log(occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_log_tenant_created ON audit_log(tenant_id, occurred_at DESC);

-- Composite index for common audit queries
CREATE INDEX IF NOT EXISTS idx_audit_log_user_occurred ON audit_log(user_id, occurred_at DESC)
    WHERE user_id IS NOT NULL;

-- Index for expired logs cleanup
CREATE INDEX IF NOT EXISTS idx_audit_log_expires_at ON audit_log(expires_at);

-- Comment for documentation
COMMENT ON TABLE audit_log IS 'General audit log for BFF service events with 90-day retention';
COMMENT ON COLUMN audit_log.event_type IS 'Event type: login_success, item_added, item_deleted, etc.';
COMMENT ON COLUMN audit_log.event_category IS 'Event category: auth, workflow, security';
COMMENT ON COLUMN audit_log.expires_at IS 'Expiration date for automatic cleanup (90 days default)';
