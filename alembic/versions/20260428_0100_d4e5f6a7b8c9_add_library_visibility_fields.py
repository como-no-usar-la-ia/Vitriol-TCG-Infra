"""add is_visible to deck and is_for_sale to library_item

Revision ID: d4e5f6a7b8c9
Revises: c3d4e5f6a7b8
Create Date: 2026-04-28 01:00:00.000000
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "d4e5f6a7b8c9"
down_revision: str | None = "c3d4e5f6a7b8"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "deck",
        sa.Column("is_visible", sa.Boolean, nullable=False, server_default=sa.false()),
    )
    op.add_column(
        "library_item",
        sa.Column("is_for_sale", sa.Boolean, nullable=False, server_default=sa.false()),
    )


def downgrade() -> None:
    op.drop_column("library_item", "is_for_sale")
    op.drop_column("deck", "is_visible")
