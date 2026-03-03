"""add_printed_names_to_catalog_item

Revision ID: c9f4e8a27b31
Revises: 833ef86546d4
Create Date: 2026-02-22 12:00:00.000000

Adds per-language printed name columns to catalog_item for multilingual OCR support.
Also adds a functional index on attributes->>'oracle_id' for fast translation imports.
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'c9f4e8a27b31'
down_revision: Union[str, None] = '833ef86546d4'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Apply the migration."""
    # Add per-language printed name columns
    op.add_column('catalog_item', sa.Column('printed_name_es', sa.String(300), nullable=True))
    op.add_column('catalog_item', sa.Column('printed_name_fr', sa.String(300), nullable=True))
    op.add_column('catalog_item', sa.Column('printed_name_it', sa.String(300), nullable=True))
    op.add_column('catalog_item', sa.Column('printed_name_pt', sa.String(300), nullable=True))
    op.add_column('catalog_item', sa.Column('printed_name_de', sa.String(300), nullable=True))

    # Functional index on attributes->>'oracle_id' for fast translation batch imports
    op.execute(
        "CREATE INDEX idx_catalog_item_oracle_id ON catalog_item ((attributes->>'oracle_id'))"
    )


def downgrade() -> None:
    """Revert the migration."""
    op.execute("DROP INDEX IF EXISTS idx_catalog_item_oracle_id")
    op.drop_column('catalog_item', 'printed_name_de')
    op.drop_column('catalog_item', 'printed_name_pt')
    op.drop_column('catalog_item', 'printed_name_it')
    op.drop_column('catalog_item', 'printed_name_fr')
    op.drop_column('catalog_item', 'printed_name_es')
