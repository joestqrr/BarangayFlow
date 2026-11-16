"""IT 107 monitoring script.

Run from the backend folder:

    python scripts/monitor.py

It prints the report and writes one `security_flags` row per finding. The file
is a Python module, not a web page, and the backend never serves it, so a
browser request for it cannot execute anything. The dashboard reads the flags
that this script writes.
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))
os.chdir(BACKEND)

from dotenv import load_dotenv  # noqa: E402

load_dotenv()

from database import SessionLocal  # noqa: E402
from services.monitoring import format_report, scan  # noqa: E402


def main() -> int:
    db = SessionLocal()
    try:
        result = scan(db)
        print(format_report(result))
    finally:
        db.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
