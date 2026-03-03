"""add_is_sideboard_to_library_item

Revision ID: b2c3d4e5f6a7
Revises: a1b2c3d4e5f6
Create Date: 2026-03-03 13:00:00.000000

Agrega columna is_sideboard a library_item para distinguir entre
cartas del main deck y sideboard cuando están en un mazo.
"""
from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = 'b2c3d4e5f6a7'
down_revision: Union[str, None] = 'a1b2c3d4e5f6'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Agregar columna is_sideboard y actualizar unique constraint."""

    # 1. Agregar columna is_sideboard con default False
    op.add_column(
        'library_item',
        sa.Column('is_sideboard', sa.Boolean(), nullable=False, server_default=sa.false())
    )

    # 2. Crear índice para consultas por deck
    op.create_index(
        'idx_library_item_deck',
        'library_item',
        ['deck_id']
    )

    # 3. Eliminar el unique constraint viejo
    op.drop_constraint('uq_library_item_pile', 'library_item', type_='unique')

    # 4. Crear el nuevo unique constraint incluyendo is_sideboard
    op.create_unique_constraint(
        'uq_library_item_pile',
        'library_item',
        ['library_id', 'catalog_item_id', 'condition', 'language', 'is_foil', 'location_id', 'deck_id', 'is_sideboard']
    )


def downgrade() -> None:
    """Revertir cambios."""

    # 1. Eliminar el unique constraint con is_sideboard
    op.drop_constraint('uq_library_item_pile', 'library_item', type_='unique')

    # 2. Recrear el unique constraint original
    op.create_unique_constraint(
        'uq_library_item_pile',
        'library_item',
        ['library_id', 'catalog_item_id', 'condition', 'language', 'is_foil', 'location_id', 'deck_id']
    )

    # 3. Eliminar índice de deck
    op.drop_index('idx_library_item_deck', table_name='library_item')

    # 4. Eliminar columna is_sideboard
    op.drop_column('library_item', 'is_sideboard')
