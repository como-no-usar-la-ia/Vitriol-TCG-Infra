-- BFF Authentication Schema
-- Tables for user management, JWT tokens, and audit logging

-- ================================================================================
-- auth_user
-- Users with email/password authentication
-- ================================================================================
CREATE TABLE IF NOT EXISTS auth_user (
    -- Primary key
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    -- Tenant and user identification
    tenant_id UUID NOT NULL DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL DEFAULT gen_random_uuid(),

    -- Authentication
    email VARCHAR(255) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,

    -- User info
    full_name VARCHAR(255),
    role VARCHAR(50) NOT NULL DEFAULT 'user',  -- 'user', 'admin'

    -- Account status
    is_active BOOLEAN NOT NULL DEFAULT true,
    is_verified BOOLEAN NOT NULL DEFAULT false,  -- Email verification (future)
    verified_at TIMESTAMPTZ,

    -- Timestamps
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_login_at TIMESTAMPTZ,

    -- Constraints
    CONSTRAINT auth_user_email_format CHECK (email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'),
    CONSTRAINT auth_user_role_check CHECK (role IN ('user', 'admin'))
);

-- Indexes
CREATE INDEX idx_auth_user_tenant_id ON auth_user(tenant_id);
CREATE INDEX idx_auth_user_user_id ON auth_user(user_id);
CREATE INDEX idx_auth_user_email ON auth_user(email);
CREATE INDEX idx_auth_user_is_active ON auth_user(is_active);

-- ================================================================================
-- auth_refresh_token
-- Refresh tokens for JWT rotation
-- ================================================================================
CREATE TABLE IF NOT EXISTS auth_refresh_token (
    -- Primary key
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    -- Foreign key to auth_user
    user_id UUID NOT NULL REFERENCES auth_user(id) ON DELETE CASCADE,
    tenant_id UUID NOT NULL,

    -- Token details
    token_hash VARCHAR(255) NOT NULL UNIQUE,  -- SHA256 hash of the token
    device_info VARCHAR(500),  -- User agent, IP, etc.
    is_revoked BOOLEAN NOT NULL DEFAULT false,

    -- Token lifecycle
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    rotated_to_id UUID REFERENCES auth_refresh_token(id) ON DELETE SET NULL,  -- Token rotation chain

    -- Timestamps
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Last used tracking
    last_used_at TIMESTAMPTZ,
    last_used_ip VARCHAR(45),  -- IPv6 compatible
    last_used_user_agent VARCHAR(500)
);

-- Indexes
CREATE INDEX idx_auth_refresh_token_user_id ON auth_refresh_token(user_id) WHERE is_revoked = false;
CREATE INDEX idx_auth_refresh_token_tenant_id ON auth_refresh_token(tenant_id);
CREATE INDEX idx_auth_refresh_token_token_hash ON auth_refresh_token(token_hash);
CREATE INDEX idx_auth_refresh_token_expires_at ON auth_refresh_token(expires_at) WHERE is_revoked = false;

-- ================================================================================
-- auth_audit_log
-- Audit trail for authentication events
-- ================================================================================
CREATE TABLE IF NOT EXISTS auth_audit_log (
    -- Primary key
    id BIGSERIAL PRIMARY KEY,

    -- User reference
    user_id UUID REFERENCES auth_user(id) ON DELETE SET NULL,
    tenant_id UUID NOT NULL,

    -- Event details
    event_type VARCHAR(50) NOT NULL,  -- 'register', 'login', 'logout', 'refresh', 'password_change', '__REDACTADO_PASSWORD_CHANGE__'
    event_status VARCHAR(20) NOT NULL,  -- 'success', 'failure'

    -- Request context
    ip_address VARCHAR(45),
    user_agent VARCHAR(500),
    request_id VARCHAR(100),  -- Correlation ID

    -- Additional metadata
    metadata JSONB DEFAULT '{}',

    -- Timestamp
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Constraints
    CONSTRAINT auth_audit_log_event_type_check CHECK (
        event_type IN ('register', 'login', 'logout', 'refresh', 'password_change', '__REDACTADO_PASSWORD_CHANGE__')
    ),
    CONSTRAINT auth_audit_log_event_status_check CHECK (
        event_status IN ('success', 'failure')
    )
);

-- Indexes
CREATE INDEX idx_auth_audit_log_user_id ON auth_audit_log(user_id);
CREATE INDEX idx_auth_audit_log_tenant_id ON auth_audit_log(tenant_id);
CREATE INDEX idx_auth_audit_log_event_type ON auth_audit_log(event_type);
CREATE INDEX idx_auth_audit_log_occurred_at ON auth_audit_log(occurred_at DESC);
CREATE INDEX idx_auth_audit_log_request_id ON auth_audit_log(request_id);

-- Composite index for common queries
CREATE INDEX idx_auth_audit_log_user_occurred_at ON auth_audit_log(user_id, occurred_at DESC);

-- ================================================================================
-- Function to update updated_at timestamp
-- ================================================================================
CREATE OR REPLACE FUNCTION update_auth_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Triggers for updated_at
CREATE TRIGGER auth_user_updated_at
    BEFORE UPDATE ON auth_user
    FOR EACH ROW
    EXECUTE FUNCTION update_auth_updated_at();

CREATE TRIGGER auth_refresh_token_updated_at
    BEFORE UPDATE ON auth_refresh_token
    FOR EACH ROW
    EXECUTE FUNCTION update_auth_updated_at();

-- ================================================================================
-- Comments
-- ================================================================================
COMMENT ON TABLE auth_user IS 'Users with email/password authentication for BFF API Gateway';
COMMENT ON TABLE auth_refresh_token IS 'Refresh tokens for JWT rotation with device tracking';
COMMENT ON TABLE auth_audit_log IS 'Audit trail for all authentication events';

COMMENT ON COLUMN auth_user.tenant_id IS 'Tenant ID for multi-tenancy - auto-generated on registration';
COMMENT ON COLUMN auth_user.user_id IS 'User ID - unique identifier within the tenant';
COMMENT ON COLUMN auth_refresh_token.token_hash IS 'SHA256 hash of the refresh token (never store plain tokens)';
COMMENT ON COLUMN auth_refresh_token.rotated_to_id IS 'Reference to the new token after rotation';
COMMENT ON COLUMN auth_audit_log.event_type IS 'Type of auth event: register, login, logout, refresh, password_change, __REDACTADO_PASSWORD_CHANGE__';
