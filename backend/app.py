"""BarangayFlow Flask API — Phase 4 with auth + RBAC.

Run from backend/ folder:
    pip install -r requirements.txt
    flask --app app db upgrade
    flask --app app seed
    python app.py

Health check:
    GET http://localhost:5000/api/health
"""

from flask import Flask, jsonify
from flask_cors import CORS
from dotenv import load_dotenv

from config import Config
from extensions import db, migrate

load_dotenv()


def create_app():
    app = Flask(__name__)
    app.config.from_object(Config)

    CORS(app, origins=app.config["CORS_ORIGINS"].split(",") if app.config["CORS_ORIGINS"] != "*" else "*")

    db.init_app(app)
    migrate.init_app(app, db)

    # Import models so Flask-Migrate sees them.
    import models  # noqa: F401

    from routes.admin import admin_bp
    from routes.auth import auth_bp
    from routes.document_types import doc_types_bp
    from routes.health import health_bp
    from routes.notifications import notifications_bp
    from routes.reports import reports_bp
    from routes.requests import requests_bp
    from routes.staff import staff_bp

    # Blueprints (notifications: in-app authoritative, push/email pluggable
    # via services/notifications.py — nothing paid wired by default)
    app.register_blueprint(health_bp)
    app.register_blueprint(auth_bp)
    app.register_blueprint(admin_bp)
    app.register_blueprint(doc_types_bp)
    app.register_blueprint(requests_bp)
    app.register_blueprint(staff_bp)
    app.register_blueprint(reports_bp)
    app.register_blueprint(notifications_bp)

    @app.after_request
    def _security_headers(resp):
        """Baseline headers (Phase 9). HTTPS/HSTS terminate at staging."""
        resp.headers.setdefault("X-Content-Type-Options", "nosniff")
        resp.headers.setdefault("X-Frame-Options", "DENY")
        resp.headers.setdefault("Referrer-Policy", "no-referrer")
        return resp

    @app.cli.command("init-db")
    def init_db():
        """Create all tables (dev shortcut; use flask db migrate/upgrade for changes)."""
        db.create_all()
        print("tables created")

    @app.cli.command("seed")
    def seed():
        """Insert fictional roles/users/document types for demo."""
        from seed import seed_all

        result = seed_all()
        print(f"seeded: {result}")

    @app.errorhandler(404)
    def not_found(_e):
        return jsonify({"success": False, "message": "Not found"}), 404

    @app.errorhandler(413)
    def too_large(_e):
        return jsonify({"success": False, "message": "Request is too large."}), 413

    @app.errorhandler(500)
    def server_error(_e):
        # Never leak sensitive details or PII in logs/responses.
        return jsonify({"success": False, "message": "Internal server error"}), 500

    return app


app = create_app()


@app.get("/")
def index():
    return jsonify({
        "success": True,
        "message": "BarangayFlow API (Phase 4). See /api/health.",
    })


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=(Config.FLASK_ENV == "development"))
