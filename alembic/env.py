"""
Alembic Environment Configuration

This module configures Alembic to work with the Multi-TCG database.
It imports all SQLAlchemy models from all microservices to enable
autogenerate functionality.

Usage:
    cd infra/alembic && alembic upgrade head
    cd infra/alembic && alembic revision --autogenerate -m "description"

NOTE: Models are aligned with DB schema. Autogenerate should produce
0 operations when models match the database exactly.
"""

import asyncio
import os
import sys
from logging.config import fileConfig

from alembic import context
from sqlalchemy import pool
from sqlalchemy.engine import Connection
from sqlalchemy.ext.asyncio import async_engine_from_config
from sqlalchemy.schema import MetaData

# Add project paths to sys.path
PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# Add all microservice src directories
MICROSERVICES = ["catalog", "library", "ingest", "bff", "vector", "search", "rules", "auth", "social"]
for svc in MICROSERVICES:
    src_path = os.path.join(PROJECT_ROOT, "microservices", svc, "src")
    sys.path.insert(0, src_path)

# Alembic Config object
config = context.config

# Setup logging
if config.config_file_name is not None:
    fileConfig(config.config_file_name)


def get_database_url() -> str:
    """Get the database URL from environment variable or config."""
    url = os.getenv("DATABASE_URL")
    if url:
        return url
    return config.get_main_option("sqlalchemy.url", "postgresql://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg")


# Tables to completely ignore (not in models, won't be managed by Alembic)
IGNORED_TABLES = {
    # Legacy outbox (use *_unified versions)
    "outbox_event",
    "outbox_poison",
    "processed_event",
    # Unused feature tables
    "deck_card",
    "deck_generation_request",
    "game_attribute_schema",
    "audit_log",
}


def include_object(object, name, type_, reflected, compare_to):
    """Filter out ignored tables from autogenerate."""
    if type_ == "table" and name in IGNORED_TABLES:
        return False
    return True


# Collect all metadata from all services
target_metadata = None

try:
    import warnings

    from sqlalchemy.schema import MetaData

    # Suppress "Table already exists" warnings
    warnings.filterwarnings("ignore", message="Table.*already exists within the given MetaData")

    combined_metadata = MetaData()

    # Import all models from all services
    # Catalog models (Game, GameFormat, CatalogItem, etc.)
    from catalog_service.db.models import Base as CatalogBase
    for table in CatalogBase.metadata.tables.values():
        table.tometadata(combined_metadata)

    # Library models (UserLibrary, LibraryItem, Deck, etc.)
    from library_service.db.models import Base as LibraryBase
    for table in LibraryBase.metadata.tables.values():
        table.tometadata(combined_metadata)

    # Ingest models (Ingestion, IngestionItem)
    from ingest_service.db.models import Base as IngestBase
    for table in IngestBase.metadata.tables.values():
        table.tometadata(combined_metadata)

    # BFF models (AuditLog)
    from bff_service.db.models import Base as BFFBase
    for table in BFFBase.metadata.tables.values():
        table.tometadata(combined_metadata)

    # Vector models
    try:
        from vector_service.db.models import Base as VectorBase
        for table in VectorBase.metadata.tables.values():
            table.tometadata(combined_metadata)
    except ImportError:
        pass

    # Search models
    try:
        from search_service.db.models import Base as SearchBase
        for table in SearchBase.metadata.tables.values():
            table.tometadata(combined_metadata)
    except ImportError:
        pass

    # Rules models
    try:
        from rules_service.database import Base as RulesBase
        for table in RulesBase.metadata.tables.values():
            table.tometadata(combined_metadata)
    except ImportError:
        pass

    # Auth models (AuthRefreshToken, AuthOneTimeToken, AuthAuditLog)
    try:
        from auth_service.db.models import Base as AuthBase
        for table in AuthBase.metadata.tables.values():
            table.tometadata(combined_metadata)
    except ImportError:
        pass

    # Social models (Friendship, InviteCode, UserProfileCache)
    try:
        from social_service.db.models import Base as SocialBase  # noqa: F401
        for table in SocialBase.metadata.tables.values():
            table.tometadata(combined_metadata)
    except ImportError:
        pass

    target_metadata = combined_metadata
    print(f"✅ Loaded {len(combined_metadata.tables)} tables from all services")

except ImportError as e:
    print(f"Warning: Could not import models: {e}")
    print("Autogenerate will not work correctly.")
    target_metadata = None


def run_migrations_offline() -> None:
    """Run migrations in 'offline' mode."""
    url = get_database_url()
    context.configure(
        url=url,
        target_metadata=target_metadata,
        literal_binds=True,
        dialect_opts={"paramstyle": "named"},
        # Full comparison
        compare_type=True,
        compare_server_default=True,
        include_object=include_object,
    )

    with context.begin_transaction():
        context.run_migrations()


def do_run_migrations(connection: Connection) -> None:
    """Run migrations with the given connection."""
    context.configure(
        connection=connection,
        target_metadata=target_metadata,
        # Full comparison
        compare_type=True,
        compare_server_default=True,
        include_object=include_object,
    )

    with context.begin_transaction():
        context.run_migrations()


async def run_async_migrations() -> None:
    """Run migrations in 'online' mode with async engine."""
    configuration = config.get_section(config.config_ini_section, {})
    configuration["sqlalchemy.url"] = get_database_url()

    connectable = async_engine_from_config(
        configuration,
        prefix="sqlalchemy.",
        poolclass=pool.NullPool,
    )

    async with connectable.connect() as connection:
        await connection.run_sync(do_run_migrations)

    await connectable.dispose()


def run_migrations_online() -> None:
    """Run migrations in 'online' mode."""
    asyncio.run(run_async_migrations())


if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
