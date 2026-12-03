"""Reset the demo lockout state so a presentation starts from zero.

Clears every account's failure counter, the recorded login attempts, and any
IP block left over from rehearsal. Stop the API first, then run from backend/:

    python scripts/reset_lockout.py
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
from models import IpBlock, LoginAttempt, User  # noqa: E402

db = SessionLocal()
try:
    users = db.query(User).all()
    for user in users:
        user.failed_login_count = 0
        user.lockout_tier = 0
        user.locked_until = None

    attempts = db.query(LoginAttempt).delete()
    blocks = db.query(IpBlock).delete()
    db.commit()

    print(f"reset {len(users)} accounts")
    print(f"cleared {attempts} login attempts")
    print(f"cleared {blocks} ip blocks")
finally:
    db.close()
