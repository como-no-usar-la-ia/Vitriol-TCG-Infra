# Database Migrations

This directory contains SQL migration scripts for the MTCG database.

## Applying Migrations

### Manual Execution

```bash
# Set environment variables
export PGHOST=localhost
export PGPORT=5432
export PGUSER=mtcg
export PGPASSWORD=__REDACTADO_CLAVE_EN_DATABASE_URL__
export PGDATABASE=mtcg

# Apply migrations in order
psql -f migrations/001_add_catalog_indexes.sql
psql -f migrations/002_add_library_indexes.sql
psql -f migrations/003_rename_meta_to_metadata.sql
```

### Using Docker Compose

```bash
# From infra directory
cd infra

# Apply all migrations
docker compose exec -T postgres psql -U mtcg -d mtcg < postgres/migrations/001_add_catalog_indexes.sql
docker compose exec -T postgres psql -U mtcg -d mtcg < postgres/migrations/002_add_library_indexes.sql
docker compose exec -T postgres psql -U mtcg -d mtcg < postgres/migrations/003_rename_meta_to_metadata.sql
```

## Migration Files

| File | Description | Risk |
|------|-------------|------|
| `001_add_catalog_indexes.sql` | Add performance indexes to catalog_item | Low - only adds indexes |
| `002_add_library_indexes.sql` | Add performance indexes to library_item | Low - only adds indexes |
| `003_rename_meta_to_metadata.sql` | Rename meta column to metadata | Low - column rename with check |

## Rolling Back

To roll back a migration:

```sql
-- Roll back 001: Drop indexes
DROP INDEX IF EXISTS idx_catalog_item_type_line;
DROP INDEX IF EXISTS idx_catalog_item_name_set;
DROP INDEX IF EXISTS idx_catalog_item_set_code;
DROP INDEX IF EXISTS idx_catalog_item_game_id;
DROP INDEX IF EXISTS idx_catalog_item_has_image;

-- Roll back 002: Drop indexes
DROP INDEX IF EXISTS idx_library_item_condition;
DROP INDEX IF EXISTS idx_library_item_purchase_price;
DROP INDEX IF EXISTS idx_library_item_is_foil;
DROP INDEX IF EXISTS idx_library_item_location;
DROP INDEX IF EXISTS idx_library_item_catalog_card_id;
DROP INDEX IF EXISTS idx_library_item_created_at;

-- Roll back 003: Rename column back
ALTER TABLE library_location RENAME COLUMN metadata TO meta;
```

## Verification

After applying migrations, verify:

```sql
-- Check indexes on catalog_item
SELECT indexname FROM pg_indexes WHERE tablename = 'catalog_item';

-- Check indexes on library_item
SELECT indexname FROM pg_indexes WHERE tablename = 'library_item';

-- Check column name in library_location
SELECT column_name FROM information_schema.columns
WHERE table_name = 'library_location' AND column_name = 'metadata';
```
