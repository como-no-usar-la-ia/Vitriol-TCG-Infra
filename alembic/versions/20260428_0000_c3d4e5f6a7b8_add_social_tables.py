"""add social tables (friendship, invite_code, user_profile_cache)

Revision ID: c3d4e5f6a7b8
Revises: b1c2d3e4f5a6
Create Date: 2026-04-28 00:00:00.000000
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import UUID

revision: str = "c3d4e5f6a7b8"
down_revision: str | None = "b1c2d3e4f5a6"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "social_friendship",
        sa.Column("user_id_1", UUID(as_uuid=True), nullable=False),
        sa.Column("user_id_2", UUID(as_uuid=True), nullable=False),
        sa.Column("status", sa.String(20), nullable=False, server_default="pending"),
        sa.Column("action_user_id", UUID(as_uuid=True), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.PrimaryKeyConstraint("user_id_1", "user_id_2", name="pk_social_friendship"),
        sa.CheckConstraint(
            "user_id_1::text < user_id_2::text",
            name="ck_friendship_canonical_order",
        ),
        sa.CheckConstraint(
            "status IN ('pending', 'accepted', 'blocked')",
            name="ck_friendship_status_valid",
        ),
        # FK referencial hacia auth_user (no ORM-level en Social Service)
        sa.ForeignKeyConstraint(
            ["user_id_1"], ["auth_user.id"], ondelete="CASCADE", name="fk_friendship_user1"
        ),
        sa.ForeignKeyConstraint(
            ["user_id_2"], ["auth_user.id"], ondelete="CASCADE", name="fk_friendship_user2"
        ),
    )
    op.create_index("ix_friendship_user1_status", "social_friendship", ["user_id_1", "status"])
    op.create_index("ix_friendship_user2_status", "social_friendship", ["user_id_2", "status"])
    op.create_index("ix_friendship_status", "social_friendship", ["status"])

    op.create_table(
        "social_invite_code",
        sa.Column(
            "id",
            UUID(as_uuid=True),
            nullable=False,
            server_default=sa.text("uuid_generate_v4()"),
        ),
        sa.Column("user_id", UUID(as_uuid=True), nullable=False),
        sa.Column("code", sa.String(12), nullable=False),
        sa.Column("is_active", sa.Boolean, nullable=False, server_default=sa.true()),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.PrimaryKeyConstraint("id", name="pk_social_invite_code"),
        sa.UniqueConstraint("user_id", name="uq_invite_code_user_id"),
        sa.UniqueConstraint("code", name="uq_invite_code_code"),
        sa.ForeignKeyConstraint(
            ["user_id"], ["auth_user.id"], ondelete="CASCADE", name="fk_invite_code_user"
        ),
    )
    op.create_index(
        "ix_invite_code_active",
        "social_invite_code",
        ["code"],
        postgresql_where=sa.text("is_active = TRUE"),
    )

    op.create_table(
        "social_user_profile_cache",
        sa.Column("user_id", UUID(as_uuid=True), nullable=False),
        sa.Column("full_name", sa.String(200), nullable=True),
        sa.Column("avatar_id", sa.String(100), nullable=True),
        sa.Column("total_cards", sa.Integer, nullable=False, server_default="0"),
        sa.Column("total_decks", sa.Integer, nullable=False, server_default="0"),
        sa.Column("primary_game", sa.String(50), nullable=True),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.PrimaryKeyConstraint("user_id", name="pk_social_user_profile_cache"),
        sa.ForeignKeyConstraint(
            ["user_id"], ["auth_user.id"], ondelete="CASCADE", name="fk_profile_cache_user"
        ),
    )
    op.create_index(
        "ix_user_profile_cache_updated_at", "social_user_profile_cache", ["updated_at"]
    )


def downgrade() -> None:
    op.drop_index("ix_user_profile_cache_updated_at", table_name="social_user_profile_cache")
    op.drop_table("social_user_profile_cache")

    op.drop_index("ix_invite_code_active", table_name="social_invite_code")
    op.drop_table("social_invite_code")

    op.drop_index("ix_friendship_status", table_name="social_friendship")
    op.drop_index("ix_friendship_user2_status", table_name="social_friendship")
    op.drop_index("ix_friendship_user1_status", table_name="social_friendship")
    op.drop_table("social_friendship")
