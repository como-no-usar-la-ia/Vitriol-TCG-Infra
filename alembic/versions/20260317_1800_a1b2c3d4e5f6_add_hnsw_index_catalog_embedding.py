"""add hnsw index to catalog_embedding

Revision ID: a1b2c3d4e5f6
Revises: f5a6b7c8d9e0
Create Date: 2026-03-17 18:00:00.000000

"""

from alembic import op

# revision identifiers, used by Alembic.
revision = "a1b2c3d4e5f6"
down_revision = "f5a6b7c8d9e0"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Índice HNSW para búsqueda vectorial por cosine distance.
    # m=16: conexiones por nodo (default recomendado).
    # ef_construction=64: calidad de construcción (más alto = más preciso, más lento).
    op.execute(
        """
        CREATE INDEX IF NOT EXISTS ix_catalog_embedding_hnsw
        ON catalog_embedding
        USING hnsw (embedding vector_cosine_ops)
        WITH (m = 16, ef_construction = 64)
        """
    )


def downgrade() -> None:
    op.execute("DROP INDEX IF EXISTS ix_catalog_embedding_hnsw")
