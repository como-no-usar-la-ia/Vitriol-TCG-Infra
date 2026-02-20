"""
Unified models for Alembic autogenerate.

This package re-exports all SQLAlchemy models from all microservices
for Alembic's autogenerate functionality to detect schema changes.

Usage:
    from alembic.models import *  # noqa
"""

# The models are imported directly in env.py from the microservices.
# This directory is kept for potential future model consolidation.
