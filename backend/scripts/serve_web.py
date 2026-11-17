"""Serve the built Flutter web app for local demos.

    cd backend
    python -m uvicorn scripts.serve_web:app --host 127.0.0.1 --port 8080

The API stays on port 5000; build the app with
``--dart-define=API_BASE_URL=http://localhost:5000``. This is a local demo
helper, not the production web server.

Every response is sent with ``Cache-Control: no-store``. A Flutter release
build is a single 3 MB ``main.dart.js``; when a browser caches it, a rebuilt
app keeps showing yesterday's UI and the bug you just fixed appears to still
be there. For a demo on one machine, re-downloading the bundle is cheaper than
that confusion.
"""

from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.staticfiles import StaticFiles

ROOT = Path(__file__).resolve().parents[2] / "build" / "web"

app = FastAPI(title="BarangayFlow web demo")

app.mount("/", StaticFiles(directory=str(ROOT), html=True), name="web")


@app.middleware("http")
async def _no_store(request: Request, call_next):
    response = await call_next(request)
    response.headers["Cache-Control"] = "no-store, max-age=0"
    response.headers["Pragma"] = "no-cache"
    return response
