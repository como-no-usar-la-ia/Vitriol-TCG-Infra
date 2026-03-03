"""normalize_rule_format_to_game_format

Revision ID: a1b2c3d4e5f6
Revises: e1a2b3c4d5e6
Create Date: 2026-03-03 12:00:00.000000

Normaliza rule_format para usar FK hacia game_format en lugar de duplicar
code, name, is_active. Esto permite que BFF y Flutter consulten game_format
que es la tabla compartida en mtcg-common.

Cambios:
1. Asegurar que rule_game y rule_format tengan datos MTG (seed si vacío)
2. Poblar game_format desde datos de rule_format
3. Agregar columna game_format_id a rule_format
4. Actualizar FKs basándose en (game_id, code)
5. Eliminar columnas duplicadas (code, name, is_active)
6. Agregar FK constraint hacia game_format
"""
from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision: str = 'a1b2c3d4e5f6'
down_revision: Union[str, None] = 'e1a2b3c4d5e6'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

# Datos de formatos MTG para seed si está vacío
MTG_FORMATS = [
    ("standard", "Standard", 60, None, 4, False),
    ("pioneer", "Pioneer", 60, None, 4, False),
    ("modern", "Modern", 60, None, 4, False),
    ("legacy", "Legacy", 60, None, 4, False),
    ("vintage", "Vintage", 60, None, 4, False),
    ("commander", "Commander", 100, 100, 1, True),
    ("pauper", "Pauper", 60, None, 4, False),
]


def upgrade() -> None:
    """Normalizar rule_format con FK hacia game_format."""

    # 1. Asegurar que rule_game tenga MTG (seed si vacío)
    op.execute("""
        INSERT INTO rule_game (id, code, name, active)
        SELECT gen_random_uuid(), 'mtg', 'Magic: The Gathering', true
        WHERE NOT EXISTS (SELECT 1 FROM rule_game WHERE code = 'mtg')
    """)

    # 2. Asegurar que rule_format tenga los formatos MTG (seed si vacío)
    op.execute("""
        DO $$
        DECLARE
            mtg_game_id uuid;
        BEGIN
            SELECT id INTO mtg_game_id FROM rule_game WHERE code = 'mtg';

            INSERT INTO rule_format (id, game_id, code, name, description, min_cards, max_cards, max_copies, is_singleton, is_active)
            SELECT
                gen_random_uuid(),
                mtg_game_id,
                fmt.code,
                fmt.name,
                NULL,
                fmt.min_cards,
                fmt.max_cards,
                fmt.max_copies,
                fmt.is_singleton,
                true
            FROM (VALUES
                ('standard', 'Standard', 60, NULL::integer, 4, false),
                ('pioneer', 'Pioneer', 60, NULL, 4, false),
                ('modern', 'Modern', 60, NULL, 4, false),
                ('legacy', 'Legacy', 60, NULL, 4, false),
                ('vintage', 'Vintage', 60, NULL, 4, false),
                ('commander', 'Commander', 100, 100, 1, true),
                ('pauper', 'Pauper', 60, NULL, 4, false)
            ) AS fmt(code, name, min_cards, max_cards, max_copies, is_singleton)
            WHERE NOT EXISTS (
                SELECT 1 FROM rule_format rf WHERE rf.game_id = mtg_game_id AND rf.code = fmt.code
            );
        END $$;
    """)

    # 3. Poblar game_format desde rule_format (solo si hay datos en game)
    op.execute("""
        DO $$
        BEGIN
            -- Solo insertar si existe el juego MTG en la tabla game
            IF EXISTS (SELECT 1 FROM game WHERE code = 'mtg') THEN
                INSERT INTO game_format (id, game_id, code, name, is_active, constraints, created_at, updated_at)
                SELECT
                    gen_random_uuid(),
                    g.id,
                    rf.code,
                    rf.name,
                    rf.is_active,
                    '{}'::jsonb,
                    NOW(),
                    NOW()
                FROM rule_format rf
                JOIN rule_game rg ON rf.game_id = rg.id
                JOIN game g ON g.code = rg.code
                WHERE NOT EXISTS (
                    SELECT 1 FROM game_format gf
                    WHERE gf.game_id = g.id AND gf.code = rf.code
                );
            END IF;
        END $$;
    """)

    # 4. Agregar columna game_format_id (inicialmente nullable)
    op.add_column(
        'rule_format',
        sa.Column('game_format_id', UUID(as_uuid=True), nullable=True)
    )

    # 5. Crear índice para la nueva columna
    op.create_index(
        'idx_rule_format_game_format',
        'rule_format',
        ['game_format_id']
    )

    # 6. Actualizar FKs usando sintaxis correcta de PostgreSQL
    op.execute("""
        UPDATE rule_format
        SET game_format_id = gf.id
        FROM game_format gf, game g, rule_game rg
        WHERE rule_format.game_id = rg.id
          AND rg.code = g.code
          AND gf.game_id = g.id
          AND rule_format.code = gf.code
    """)

    # 7. Si hay registros sin game_format_id (porque game no existe), crear game y game_format
    # Esto es para el caso donde game está vacío
    op.execute("""
        DO $$
        DECLARE
            missing_record record;
            new_game_id uuid;
            new_gf_id uuid;
        BEGIN
            FOR missing_record IN
                SELECT rf.id as rf_id, rf.code, rf.name, rf.is_active, rg.code as game_code, rg.name as game_name
                FROM rule_format rf
                JOIN rule_game rg ON rf.game_id = rg.id
                LEFT JOIN game g ON g.code = rg.code
                WHERE rf.game_format_id IS NULL
            LOOP
                -- Crear juego si no existe
                INSERT INTO game (id, code, name, is_active, created_at, updated_at)
                VALUES (gen_random_uuid(), missing_record.game_code, missing_record.game_name, true, NOW(), NOW())
                ON CONFLICT (code) DO NOTHING
                RETURNING id INTO new_game_id;

                IF new_game_id IS NULL THEN
                    SELECT id INTO new_game_id FROM game WHERE code = missing_record.game_code;
                END IF;

                -- Crear game_format
                INSERT INTO game_format (id, game_id, code, name, is_active, constraints, created_at, updated_at)
                VALUES (gen_random_uuid(), new_game_id, missing_record.code, missing_record.name, missing_record.is_active, '{}'::jsonb, NOW(), NOW())
                RETURNING id INTO new_gf_id;

                -- Actualizar rule_format
                UPDATE rule_format SET game_format_id = new_gf_id WHERE id = missing_record.rf_id;
            END LOOP;
        END $$;
    """)

    # 8. Hacer NOT NULL la columna (todos los registros deben tener FK válida)
    op.alter_column('rule_format', 'game_format_id', nullable=False)

    # 9. Crear constraint UNIQUE en game_format_id
    op.create_unique_constraint(
        'uq_rule_format_game_format',
        'rule_format',
        ['game_format_id']
    )

    # 10. Agregar FK constraint hacia game_format
    op.create_foreign_key(
        'fk_rule_format_game_format',
        'rule_format', 'game_format',
        ['game_format_id'], ['id'],
        ondelete='CASCADE'
    )

    # 11. Eliminar unique constraint viejo (game_id, code)
    op.drop_constraint('uq_rule_format_game_code', 'rule_format', type_='unique')

    # 12. Eliminar columnas duplicadas (ya están en game_format)
    op.drop_column('rule_format', 'is_active')
    op.drop_column('rule_format', 'name')
    op.drop_column('rule_format', 'code')

    # 13. Eliminar índice viejo de game_id (ahora usamos game_format_id)
    op.drop_index('idx_format_game', table_name='rule_format')

    # 14. Eliminar columna game_id (ya no se usa)
    op.drop_column('rule_format', 'game_id')


def downgrade() -> None:
    """Revertir normalización de rule_format."""

    # 1. Recrear columna game_id
    op.add_column('rule_format', sa.Column('game_id', UUID(as_uuid=True), nullable=True))

    # 2. Restaurar game_id desde game_format -> game
    op.execute("""
        UPDATE rule_format rf
        SET game_id = gf.game_id
        FROM game_format gf
        WHERE rf.game_format_id = gf.id
    """)

    # 3. Hacer NOT NULL game_id
    op.alter_column('rule_format', 'game_id', nullable=False)

    # 4. Recrear columnas eliminadas
    op.add_column('rule_format', sa.Column('code', sa.String(50), nullable=True))
    op.add_column('rule_format', sa.Column('name', sa.String(100), nullable=True))
    op.add_column('rule_format', sa.Column('is_active', sa.Boolean(), nullable=True, server_default=sa.true()))

    # 5. Restaurar datos desde game_format via JOIN
    op.execute("""
        UPDATE rule_format rf
        SET
            code = gf.code,
            name = gf.name,
            is_active = gf.is_active
        FROM game_format gf
        WHERE rf.game_format_id = gf.id
    """)

    # 6. Hacer NOT NULL las columnas restauradas
    op.alter_column('rule_format', 'code', nullable=False)
    op.alter_column('rule_format', 'name', nullable=False)
    op.alter_column('rule_format', 'is_active', nullable=False)

    # 7. Eliminar FK constraint
    op.drop_constraint('fk_rule_format_game_format', 'rule_format', type_='foreignkey')

    # 8. Eliminar unique constraint de game_format_id
    op.drop_constraint('uq_rule_format_game_format', 'rule_format', type_='unique')

    # 9. Eliminar índice de game_format_id
    op.drop_index('idx_rule_format_game_format', table_name='rule_format')

    # 10. Eliminar columna game_format_id
    op.drop_column('rule_format', 'game_format_id')

    # 11. Recrear unique constraint (game_id, code)
    op.create_unique_constraint(
        'uq_rule_format_game_code',
        'rule_format',
        ['game_id', 'code']
    )

    # 12. Recrear índice de game_id
    op.create_index('idx_format_game', 'rule_format', ['game_id'])
