"""Standalone Alembic env (no Flask). Run from backend/: alembic upgrade head."""

import logging
import os
import sys
from logging.config import fileConfig

from alembic import context

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

config = context.config

if config.config_file_name is not None:
    fileConfig(config.config_file_name)
logger = logging.getLogger("alembic.env")

from dotenv import load_dotenv

load_dotenv()

from config import database_uri  # noqa: E402
import models  # noqa: F401,E402
from database import Base  # noqa: E402

config.set_main_option("sqlalchemy.url", database_uri())
target_metadata = Base.metadata


def run_migrations_offline() -> None:
    url = config.get_main_option("sqlalchemy.url")
    context.configure(
        url=url, target_metadata=target_metadata, literal_binds=True
    )

    with context.begin_transaction():
        context.run_migrations()


def run_migrations_online() -> None:
    from sqlalchemy import engine_from_config

    section = config.get_section(config.config_ini_section, {})
    section["sqlalchemy.url"] = database_uri()
    connectable = engine_from_config(section, prefix="sqlalchemy.")

    with connectable.connect() as connection:
        context.configure(connection=connection, target_metadata=target_metadata)

        with context.begin_transaction():
            context.run_migrations()


if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
