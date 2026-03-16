"""add_avatar_id_to_auth_user

Revision ID: e4f5a6b7c8d9
Revises: d2e3f4a5b6c7
Create Date: 2026-03-16 10:00:00.000000

Agrega avatar_id a la tabla auth_user para los avatares alquímicos del perfil.
"""

from alembic import op
import sqlalchemy as sa

# revision identifiers
revision = "e4f5a6b7c8d9"
down_revision = "d2e3f4a5b6c7"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "auth_user",
        sa.Column(
            "avatar_id",
            sa.String(50),
            nullable=False,
            server_default="mercury",
        ),
    )


def downgrade() -> None:
    op.drop_column("auth_user", "avatar_id")
