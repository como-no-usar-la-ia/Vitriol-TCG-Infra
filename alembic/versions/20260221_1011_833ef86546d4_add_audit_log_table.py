"""add_audit_log_table

Revision ID: 833ef86546d4
Revises: bf4d00624d93
Create Date: 2026-02-21 10:11:48.772711

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


# revision identifiers, used by Alembic.
revision: str = '833ef86546d4'
down_revision: Union[str, None] = 'bf4d00624d93'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Apply the migration."""
    op.create_table(
        'audit_log',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('service_name', sa.String(100), nullable=False, server_default='bff-service'),
        sa.Column('event_type', sa.String(100), nullable=False),
        sa.Column('event_category', sa.String(50), nullable=False),
        sa.Column('success', sa.Boolean(), nullable=False, server_default='true'),
        sa.Column('tenant_id', sa.String(255), nullable=False),
        sa.Column('user_id', sa.UUID(), nullable=True),
        sa.Column('request_id', sa.String(100), nullable=True),
        sa.Column('correlation_id', sa.String(100), nullable=True),
        sa.Column('ip_address', sa.String(45), nullable=True),
        sa.Column('user_agent', sa.String(500), nullable=True),
        sa.Column('details', postgresql.JSONB(), nullable=True),
        sa.Column('error_message', sa.Text(), nullable=True),
        sa.Column('occurred_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint('id')
    )

    # Create indexes for common queries
    op.create_index('idx_audit_log_tenant', 'audit_log', ['tenant_id'])
    op.create_index('idx_audit_log_user', 'audit_log', ['user_id'])
    op.create_index('idx_audit_log_event_type', 'audit_log', ['event_type'])
    op.create_index('idx_audit_log_occurred_at', 'audit_log', ['occurred_at'])


def downgrade() -> None:
    """Revert the migration."""
    op.drop_index('idx_audit_log_occurred_at', table_name='audit_log')
    op.drop_index('idx_audit_log_event_type', table_name='audit_log')
    op.drop_index('idx_audit_log_user', table_name='audit_log')
    op.drop_index('idx_audit_log_tenant', table_name='audit_log')
    op.drop_table('audit_log')
