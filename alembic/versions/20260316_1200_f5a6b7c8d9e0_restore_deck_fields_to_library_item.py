"""restore_deck_fields_to_library_item

Revision ID: f5a6b7c8d9e0
Revises: e4f5a6b7c8d9
Create Date: 2026-03-16 12:00:00.000000

Restaura deck_id e is_sideboard en library_item.

Contexto: la migración d2e3f4a5b6c7 los eliminó cuando se introdujo DeckCard,
pero esto rompió la colección: los items físicos perdieron su ubicación de mazo.

DeckCard (lista abstracta) y library_item.deck_id (ubicación física) son
conceptos complementarios y deben coexistir.

Recuperación de datos:
- Para cada deck_card, se busca el library_item con el mismo catalog_item_id
  y location_id NULL. Si hay varios, se toma el más antiguo (created_at).
- Se corrige card_count en deck con el valor real desde deck_card.
"""

from alembic import op
import sqlalchemy as sa

revision = "f5a6b7c8d9e0"
down_revision = "e4f5a6b7c8d9"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # 1. Eliminar unique constraint actual (no incluye deck_id ni is_sideboard)
    op.drop_constraint("uq_library_item_pile", "library_item", type_="unique")

    # 2. Agregar columna is_sideboard
    op.add_column(
        "library_item",
        sa.Column(
            "is_sideboard",
            sa.Boolean(),
            nullable=False,
            server_default=sa.text("false"),
        ),
    )

    # 3. Agregar columna deck_id con FK a deck
    op.add_column(
        "library_item",
        sa.Column(
            "deck_id",
            sa.UUID(),
            nullable=True,
        ),
    )
    op.create_foreign_key(
        "library_item_deck_id_fkey",
        "library_item",
        "deck",
        ["deck_id"],
        ["id"],
        ondelete="SET NULL",
    )
    op.create_index("idx_library_item_deck", "library_item", ["deck_id"])

    # 4. Recuperación de datos: asignar deck_id desde deck_card
    # Para cada deck_card, tomar el library_item más antiguo con el mismo
    # catalog_item_id y sin ubicación asignada (location_id IS NULL).
    op.execute("""
        WITH ranked_items AS (
            SELECT
                dc.deck_id,
                li.id AS library_item_id,
                ROW_NUMBER() OVER (
                    PARTITION BY dc.catalog_item_id, dc.deck_id
                    ORDER BY li.created_at
                ) AS rn
            FROM deck_card dc
            JOIN library_item li
                ON li.catalog_item_id = dc.catalog_item_id
               AND li.location_id IS NULL
               AND li.deck_id IS NULL
        )
        UPDATE library_item
        SET deck_id = ranked_items.deck_id
        FROM ranked_items
        WHERE library_item.id = ranked_items.library_item_id
          AND ranked_items.rn = 1
    """)

    # 5. Corregir card_count en deck (estaba desactualizado)
    op.execute("""
        UPDATE deck
        SET card_count = (
            SELECT COALESCE(SUM(dc.quantity), 0)
            FROM deck_card dc
            WHERE dc.deck_id = deck.id
        )
    """)

    # 6. Crear nuevo unique constraint que incluye deck_id e is_sideboard
    op.create_unique_constraint(
        "uq_library_item_pile",
        "library_item",
        ["library_id", "catalog_item_id", "condition", "language", "is_foil", "location_id", "deck_id", "is_sideboard"],
    )


def downgrade() -> None:
    op.drop_constraint("uq_library_item_pile", "library_item", type_="unique")
    op.drop_index("idx_library_item_deck", table_name="library_item")
    op.drop_constraint("library_item_deck_id_fkey", "library_item", type_="foreignkey")
    op.drop_column("library_item", "deck_id")
    op.drop_column("library_item", "is_sideboard")
    op.create_unique_constraint(
        "uq_library_item_pile",
        "library_item",
        ["library_id", "catalog_item_id", "condition", "language", "is_foil", "location_id"],
    )
