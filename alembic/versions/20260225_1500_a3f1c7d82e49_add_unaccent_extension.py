"""add_unaccent_extension

Revision ID: a3f1c7d82e49
Revises: c9f4e8a27b31
Create Date: 2026-02-25 15:00:00.000000

Adds the PostgreSQL unaccent extension required for accent-insensitive
name lookups in the OCR translation pipeline. Used by find_by_any_translated_name
to match OCR output that lost accents (e.g. 'Dragon de Shivan') against
catalog entries that store the full accented form ('Dragón de Shivan').
"""
from typing import Sequence, Union

from alembic import op


# revision identifiers, used by Alembic.
revision: str = 'a3f1c7d82e49'
down_revision: Union[str, None] = 'c9f4e8a27b31'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.execute('CREATE EXTENSION IF NOT EXISTS unaccent')


def downgrade() -> None:
    op.execute('DROP EXTENSION IF EXISTS unaccent')
