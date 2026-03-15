"""remove_deck_fields_from_library_item

Revision ID: d2e3f4a5b6c7
Revises: c1d2e3f4a5b6
Create Date: 2026-03-15 11:00:00.000000

Elimina deck_id e is_sideboard de library_item.
La pertenencia a un mazo ahora se gestiona exclusivamente via DeckCard.
"""

from alembic import op
import sqlalchemy as sa

# revision identifiers
revision = "d2e3f4a5b6c7"
down_revision = "c1d2e3f4a5b6"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Eliminar unique constraint viejo (incluía deck_id e is_sideboard)
    op.drop_constraint("uq_library_item_pile", "library_item", type_="unique")

    # Eliminar índice que referenciaba deck_id (si existe)
    op.execute("DROP INDEX IF EXISTS idx_library_item_deck")

    # Eliminar check constraint de deck_id (si existe; no está en todos los entornos)
    op.execute(
        "ALTER TABLE library_item DROP CONSTRAINT IF EXISTS library_item_deck_xor_location"
    )

    # Eliminar columnas
    op.drop_column("library_item", "deck_id")
    op.drop_column("library_item", "is_sideboard")

    # Crear nuevo unique constraint sin deck_id ni is_sideboard
    op.create_unique_constraint(
        "uq_library_item_pile",
        "library_item",
        ["library_id", "catalog_item_id", "condition", "language", "is_foil", "location_id"],
    )


def downgrade() -> None:
    # Eliminar nuevo constraint
    op.drop_constraint("uq_library_item_pile", "library_item", type_="unique")

    # Restaurar columnas
    op.add_column(
        "library_item",
        sa.Column("is_sideboard", sa.Boolean(), nullable=False, server_default="false"),
    )
    op.add_column(
        "library_item",
        sa.Column(
            "deck_id",
            sa.UUID(),
            sa.ForeignKey("deck.id", ondelete="SET NULL"),
            nullable=True,
        ),
    )

    # Restaurar índice
    op.create_index("idx_library_item_deck", "library_item", ["deck_id"])

    # Restaurar unique constraint original
    op.create_unique_constraint(
        "uq_library_item_pile",
        "library_item",
        ["library_id", "catalog_item_id", "condition", "language", "is_foil", "location_id", "deck_id", "is_sideboard"],
    )
