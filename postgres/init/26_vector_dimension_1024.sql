-- ===========================================
-- Migration 26: Change embedding dimensions from 1536 to 1024 (BGE-M3)
-- Date: 2026-02-15
-- ===========================================

-- Drop existing HNSW index
DROP INDEX IF EXISTS idx_catalog_embedding_vector;

-- Change column type to 1024 dimensions (BGE-M3)
ALTER TABLE catalog_embedding
    ALTER COLUMN embedding TYPE vector(1024);

-- Recreate HNSW index for cosine similarity search
CREATE INDEX idx_catalog_embedding_vector
    ON catalog_embedding
    USING hnsw (embedding vector_cosine_ops)
    WITH (m = 16, ef_construction = 64);
