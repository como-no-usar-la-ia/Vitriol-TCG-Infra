"""fix friendship canonical CHECK to use native uuid comparison

Revision ID: e1f2a3b4c5d6
Revises: d4e5f6a7b8c9
Create Date: 2026-05-02 17:00:00.000000

Reemplaza la check constraint `user_id_1::text < user_id_2::text` por la
comparación nativa `user_id_1 < user_id_2`. Para UUIDs canónicos el ordering
hexadecimal coincide con el bytewise nativo de Postgres, pero evitamos los
casts a text en cada validación.
"""

from collections.abc import Sequence

from alembic import op

revision: str = "e1f2a3b4c5d6"
down_revision: str | None = "d4e5f6a7b8c9"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_constraint(
        "ck_friendship_canonical_order",
        "social_friendship",
        type_="check",
    )
    op.create_check_constraint(
        "ck_friendship_canonical_order",
        "social_friendship",
        "user_id_1 < user_id_2",
    )


def downgrade() -> None:
    op.drop_constraint(
        "ck_friendship_canonical_order",
        "social_friendship",
        type_="check",
    )
    op.create_check_constraint(
        "ck_friendship_canonical_order",
        "social_friendship",
        "user_id_1::text < user_id_2::text",
    )
