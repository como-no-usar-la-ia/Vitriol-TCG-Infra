"""create_rule_tables

Revision ID: e1a2b3c4d5e6
Revises: 7ec57c8f37bc
Create Date: 2026-03-02 00:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB, UUID

# revision identifiers, used by Alembic.
revision: str = 'e1a2b3c4d5e6'
down_revision: Union[str, None] = '7ec57c8f37bc'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Crear tablas del Rule Engine Service."""

    # 1. rule_game — sin dependencias externas
    op.create_table(
        'rule_game',
        sa.Column('id', UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column('code', sa.String(20), nullable=False, unique=True),
        sa.Column('name', sa.String(100), nullable=False),
        sa.Column('active', sa.Boolean(), nullable=False, server_default=sa.true()),
    )

    # 2. rule_format → FK a rule_game.id
    op.create_table(
        'rule_format',
        sa.Column('id', UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column('game_id', UUID(as_uuid=True), sa.ForeignKey('rule_game.id'), nullable=False),
        sa.Column('code', sa.String(50), nullable=False),
        sa.Column('name', sa.String(100), nullable=False),
        sa.Column('description', sa.Text(), nullable=True),
        sa.Column('min_cards', sa.Integer(), nullable=False),
        sa.Column('max_cards', sa.Integer(), nullable=True),
        sa.Column('max_copies', sa.Integer(), nullable=False, server_default='4'),
        sa.Column('is_singleton', sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column('is_active', sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column('legal_sets', JSONB(), nullable=True),
        sa.Column('banned_date_cutoff', sa.Date(), nullable=True),
        sa.UniqueConstraint('game_id', 'code', name='uq_rule_format_game_code'),
    )
    op.create_index('idx_format_game', 'rule_format', ['game_id'])

    # 3. rule_format_constraint → FK a rule_format.id ON DELETE CASCADE
    op.create_table(
        'rule_format_constraint',
        sa.Column('id', UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column(
            'format_id',
            UUID(as_uuid=True),
            sa.ForeignKey('rule_format.id', ondelete='CASCADE'),
            nullable=False,
        ),
        sa.Column('constraint_type', sa.String(50), nullable=False),
        sa.Column('constraint_value', JSONB(), nullable=False),
        sa.Column('created_at', sa.DateTime(), server_default=sa.func.now()),
    )

    # 4. rule_banned_card → FK a rule_format.id ON DELETE CASCADE
    op.create_table(
        'rule_banned_card',
        sa.Column('id', UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column(
            'format_id',
            UUID(as_uuid=True),
            sa.ForeignKey('rule_format.id', ondelete='CASCADE'),
            nullable=False,
        ),
        sa.Column('canonical_name', sa.String(300), nullable=False),
        sa.Column('ban_type', sa.String(20), nullable=False, server_default='banned'),
        sa.Column('reason', sa.Text(), nullable=True),
        sa.Column('announced_date', sa.Date(), nullable=False),
        sa.Column('effective_date', sa.Date(), nullable=True),
        sa.UniqueConstraint('format_id', 'canonical_name', name='uq_banned_card_format_name'),
    )
    op.create_index('idx_banned_card_format', 'rule_banned_card', ['format_id'])
    op.create_index('idx_banned_card_name', 'rule_banned_card', ['canonical_name'])

    # 5. rule_card_limit → FK a rule_format.id ON DELETE CASCADE
    op.create_table(
        'rule_card_limit',
        sa.Column('id', UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column(
            'format_id',
            UUID(as_uuid=True),
            sa.ForeignKey('rule_format.id', ondelete='CASCADE'),
            nullable=False,
        ),
        sa.Column('canonical_name', sa.String(300), nullable=False),
        sa.Column('max_copies', sa.Integer(), nullable=False),
        sa.Column('reason', sa.Text(), nullable=True),
        sa.UniqueConstraint('format_id', 'canonical_name', name='uq_card_limit_format_name'),
    )
    op.create_index('idx_card_limit_format', 'rule_card_limit', ['format_id'])
    op.create_index('idx_card_limit_name', 'rule_card_limit', ['canonical_name'])


def downgrade() -> None:
    """Eliminar tablas del Rule Engine Service (orden inverso)."""

    # Indexes de rule_card_limit
    op.drop_index('idx_card_limit_name', table_name='rule_card_limit')
    op.drop_index('idx_card_limit_format', table_name='rule_card_limit')
    op.drop_table('rule_card_limit')

    # Indexes de rule_banned_card
    op.drop_index('idx_banned_card_name', table_name='rule_banned_card')
    op.drop_index('idx_banned_card_format', table_name='rule_banned_card')
    op.drop_table('rule_banned_card')

    op.drop_table('rule_format_constraint')

    # Index de rule_format
    op.drop_index('idx_format_game', table_name='rule_format')
    op.drop_table('rule_format')

    op.drop_table('rule_game')
