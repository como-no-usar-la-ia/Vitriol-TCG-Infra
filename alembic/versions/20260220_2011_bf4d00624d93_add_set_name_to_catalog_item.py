"""add set_name to catalog_item

Revision ID: bf4d00624d93
Revises: f5b8723263e1
Create Date: 2026-02-20 20:11:48.576785

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'bf4d00624d93'
down_revision: Union[str, None] = 'f5b8723263e1'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Add set_name column to catalog_item and populate from attributes."""
    # Add the column (nullable first)
    op.add_column(
        'catalog_item',
        sa.Column('set_name', sa.String(300), nullable=True)
    )

    # Populate from attributes JSONB field
    op.execute("""
        UPDATE catalog_item
        SET set_name = attributes->>'set_name'
        WHERE attributes ? 'set_name'
    """)


def downgrade() -> None:
    """Remove set_name column from catalog_item."""
    op.drop_column('catalog_item', 'set_name')
