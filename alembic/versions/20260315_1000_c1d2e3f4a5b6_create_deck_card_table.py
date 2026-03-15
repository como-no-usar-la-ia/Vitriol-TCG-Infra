"""create_deck_card_table

Revision ID: c1d2e3f4a5b6
Revises: b2c3d4e5f6a7
Create Date: 2026-03-15 10:00:00.000000

Introduce el modelo DeckCard que desacopla la lista de cartas de un mazo
(deck_card) del inventario físico (library_item).

Un DeckCard representa "quiero esta carta en mi mazo" sin implicar posesión
física. El inventario (LibraryItem) continúa representando cartas poseídas.

Los campos deck_id e is_sideboard se mantienen en library_item por ahora para
compatibilidad con el código existente. Se eliminarán en una migración futura
una vez que el código de la aplicación migre al nuevo modelo.
"""
from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = 'c1d2e3f4a5b6'
down_revision: Union[str, None] = 'b2c3d4e5f6a7'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Crear tabla deck_card y migrar datos existentes."""

    # 1. Crear tabla deck_card
    op.create_table(
        'deck_card',
        sa.Column('id', sa.dialects.postgresql.UUID(as_uuid=True), nullable=False,
                  server_default=sa.text('uuid_generate_v4()')),
        sa.Column('deck_id', sa.dialects.postgresql.UUID(as_uuid=True), nullable=False),
        # catalog_item_id no usa FK explícito: catalog_item pertenece a otro servicio
        sa.Column('catalog_item_id', sa.dialects.postgresql.UUID(as_uuid=True), nullable=False),
        # preferred_print_id: versión/arte preferida para impresión de proxies
        # NULL = usar catalog_item_id como fuente de imagen
        sa.Column('preferred_print_id', sa.dialects.postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column('quantity', sa.Integer(), nullable=False, server_default='1'),
        sa.Column('is_sideboard', sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False,
                  server_default=sa.text('NOW()')),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False,
                  server_default=sa.text('NOW()')),
        sa.PrimaryKeyConstraint('id', name='pk_deck_card'),
        sa.ForeignKeyConstraint(
            ['deck_id'], ['deck.id'],
            name='fk_deck_card_deck',
            ondelete='CASCADE',
        ),
        sa.UniqueConstraint(
            'deck_id', 'catalog_item_id', 'is_sideboard',
            name='uq_deck_card_per_deck',
        ),
        sa.CheckConstraint('quantity >= 1', name='chk_deck_card_quantity_min'),
        sa.CheckConstraint('quantity <= 99', name='chk_deck_card_quantity_max'),
    )

    op.create_index('idx_deck_card_deck_id', 'deck_card', ['deck_id'])
    op.create_index('idx_deck_card_catalog', 'deck_card', ['deck_id', 'catalog_item_id'])

    # 2. Migrar datos existentes de library_item → deck_card
    # Para cada carta asignada a un mazo (deck_id IS NOT NULL), crear un DeckCard
    # equivalente. Si hay múltiples LibraryItems del mismo catalog_item en el mismo mazo
    # (ej: 2 copias con distinta condición), se agregan las quantities.
    op.execute("""
        INSERT INTO deck_card (deck_id, catalog_item_id, quantity, is_sideboard, created_at, updated_at)
        SELECT
            li.deck_id,
            li.catalog_item_id,
            SUM(li.quantity)                    AS quantity,
            li.is_sideboard,
            MIN(li.created_at)                  AS created_at,
            NOW()                               AS updated_at
        FROM library_item li
        WHERE li.deck_id IS NOT NULL
        GROUP BY li.deck_id, li.catalog_item_id, li.is_sideboard
        ON CONFLICT (deck_id, catalog_item_id, is_sideboard) DO NOTHING
    """)


def downgrade() -> None:
    """Eliminar tabla deck_card. No restaura datos en library_item."""

    op.drop_index('idx_deck_card_catalog', table_name='deck_card')
    op.drop_index('idx_deck_card_deck_id', table_name='deck_card')
    op.drop_table('deck_card')
