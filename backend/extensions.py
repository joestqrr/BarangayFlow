"""Shared Flask extensions. Import db/migrate here to avoid cycles."""

from flask_migrate import Migrate
from flask_sqlalchemy import SQLAlchemy

db = SQLAlchemy()
migrate = Migrate()
