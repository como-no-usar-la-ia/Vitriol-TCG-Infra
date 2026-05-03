"""drop social_invite_code.is_active (columna muerta — siempre TRUE)

Revision ID: e2f3a4b5c6d7
Revises: e1f2a3b4c5d6
Create Date: 2026-05-02 17:30:00.000000

La columna `is_active` se setea siempre a TRUE en repository.create_invite_code
y nunca se actualiza a FALSE: cuando se "regenera", se borra el row entero
(`deactivate_and_replace_invite_code`). Por lo tanto la columna no discrimina
nada en producción y se elimina.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "e2f3a4b5c6d7"
down_revision: str | None = "e1f2a3b4c5d6"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_column("social_invite_code", "is_active")


def downgrade() -> None:
    op.add_column(
        "social_invite_code",
        sa.Column(
            "is_active",
            sa.Boolean(),
            nullable=False,
            server_default=sa.true(),
        ),
    )
