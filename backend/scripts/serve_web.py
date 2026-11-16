"""Serve the built Flutter web app for local demos.

    cd backend
    python -m uvicorn scripts.serve_web:app --host 127.0.0.1 --port 8080

The API stays on port 5000; build the app with
``--dart-define=API_BASE_URL=http://localhost:5000``. This is a local demo
helper, not the production web server.
"""

from pathlib import Path

from fastapi import FastAPI
from fastapi.staticfiles import StaticFiles

ROOT = Path(__file__).resolve().parents[2] / "build" / "web"

app = FastAPI(title="BarangayFlow web demo")
app.mount("/", StaticFiles(directory=str(ROOT), html=True), name="web")
