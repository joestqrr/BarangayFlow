"""Live IT 107 rehearsal against a running backend.

Start the API with the rehearsal environment (see the phase 4 notes), then:

    python scripts/rehearse_it107.py

The script uses the dev mail log for OTPs. It is intentionally a client: it
talks to the API over HTTP, so it catches wiring problems that unit tests with
an in-process TestClient cannot.
"""

from __future__ import annotations

import os
import re
import secrets
import sys
import time
from datetime import timedelta
from pathlib import Path

import httpx

BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))
os.chdir(BACKEND)

from dotenv import load_dotenv

load_dotenv()

BASE = os.getenv("REHEARSAL_BASE_URL", "http://127.0.0.1:5055")
# The seed reads these from .env, so the rehearsal must follow the same
# addresses; hardcoding example.com breaks as soon as a real demo inbox is set.
RESIDENT_EMAIL = os.getenv("DEMO_RESIDENT1_EMAIL", "maria.santos@example.com")
ADMIN_EMAIL = os.getenv("DEMO_ADMIN_EMAIL", "p9.admin@example.com")
MAIL_LOG = BACKEND / "logs" / "mail.log"
failures: list[str] = []


def check(name: str, ok: bool, detail: str = "") -> None:
    print(f"{'PASS' if ok else 'FAIL'}  {name}" + (f"  [{detail}]" if detail else ""))
    if not ok:
        failures.append(name)


def last_code(email: str) -> str:
    text = MAIL_LOG.read_text(encoding="utf-8") if MAIL_LOG.exists() else ""
    for block in reversed(text.split("=" * 72)):
        if f"To: {email}" not in block:
            continue
        match = re.search(r"Your BarangayFlow code is: (\d{6})", block)
        if match:
            return match.group(1)
    raise RuntimeError(f"No OTP found for {email}")


def auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def body(response: httpx.Response) -> dict:
    try:
        return response.json()
    except Exception:
        return {}


def main() -> int:
    suffix = f"{secrets.randbelow(1000):03d}"
    stamp = int(time.time())
    username = f"reh{stamp % 100000000}"
    email = f"rehearsal.{stamp}.{suffix}@example.com"
    password = "Rehearsal1!"
    new_password = "Rehearsal2!"

    with httpx.Client(base_url=BASE, timeout=30) as client:
        health = client.get("/api/health")
        check("API is up", health.status_code == 200, health.text[:80])
        if health.status_code != 200:
            return 1

        # reCAPTCHA v2 is a picture challenge a human has to solve, so this
        # script cannot produce a valid token. Without this check the run
        # failed later at registration with "Please complete the CAPTCHA",
        # which reads like a product bug instead of the environment problem it
        # is. Stop here and say what to do.
        reachable = client.get("/api/secure/config")
        enabled = bool(
            body(reachable).get("data", {}).get("recaptcha_enabled")
        )
        if enabled:
            print(
                "FAIL  reCAPTCHA is enabled on this server, so the rehearsal "
                "cannot register a test account.\n"
                "      A token has to come from a browser, and no script can "
                "solve the picture challenge.\n"
                "      Start the API with RECAPTCHA_ENABLED=0 for the rehearsal:\n"
                "        set RECAPTCHA_ENABLED=0 && python -m uvicorn app:app "
                "--port 5055\n"
                "      The product still enforces it when the flag is on; only "
                "this script needs it off."
            )
            return 2

        config = client.get("/api/secure/config")
        check("secure config is served", config.status_code == 200)
        questions = config.json()["data"]["auth_questions"]
        check("three seeded questions", len(questions) == 3)

        directory = client.get("/api/barangays")
        open_rows = [
            row
            for row in directory.json()["data"]
            if row.get("accepting_registrations")
        ]
        check("an open barangay exists", bool(open_rows))
        barangay_id = open_rows[0]["id"]

        payload = {
            "first_name": "Rehearsal",
            "middle_name": "Quin",
            "family_name": "Tester",
            "name_extension": "",
            "birthdate": "1990-05-10",
            "street": "12 Mabini St",
            "barangay_name": "Poblacion",
            "municipality": "Cabadbaran City",
            "province": "Agusan Del Norte",
            "country": "Philippines",
            "zip_code": "8600",
            "email": email,
            "username": username,
            "password": password,
            "re_enter_password": password,
            "civil_status": "Single",
            "purok": "Purok 1",
            "years_of_residency": 5,
            "government_id_type": "philhealth",
            "government_id": "12-123456789-1",
            "contact_number": "09171234567",
            "household_size": 4,
            "answers": {"3": "Bantay", "6": "Bantay", "8": "Bantay"},
            "consent": True,
            "consent_version": "privacy-2026-11",
            "barangay_id": barangay_id,
            "website": "",
        }
        created = client.post("/api/secure/register", json=payload)
        check("registration accepted", created.status_code == 200, created.text[:160])
        if created.status_code != 200:
            return 1
        challenge = created.json()["data"]["challenge"]

        bad = client.post(
            "/api/secure/register",
            json={**payload, "email": "other@example.com"},
        )
        check("duplicate username is refused", bad.status_code == 409, bad.text[:80])

        code = last_code(email)
        verified = client.post(
            "/api/secure/verify-otp", json={"challenge": challenge, "code": code}
        )
        check("registration OTP verifies", verified.status_code == 200, verified.text[:120])
        token = verified.json()["data"]["token"]
        csrf = verified.json()["data"]["csrf_token"]
        me = client.get("/api/auth/me", headers=auth(token))
        check("session reads /me", me.status_code == 200)
        check("CSRF token is returned", bool(csrf))

        no_csrf = client.post("/api/secure/logout", headers=auth(token))
        check("logout without CSRF is refused", no_csrf.status_code == 403)
        logout = client.post(
            "/api/secure/logout",
            headers={**auth(token), "X-CSRF-Token": csrf},
        )
        check("logout with CSRF works", logout.status_code == 200)

        login = client.post(
            "/api/secure/login", json={"username": username, "password": password}
        )
        check(
            "login asks for OTP before a session",
            login.status_code == 200 and "token" not in login.json()["data"],
        )
        login_challenge = login.json()["data"]["challenge"]
        login_code = last_code(email)
        login_done = client.post(
            "/api/secure/login/verify-otp",
            json={"challenge": login_challenge, "code": login_code},
        )
        check("login OTP creates a session", login_done.status_code == 200)

        # Account lockout: use the seeded staff account so this run can keep
        # using the freshly registered resident. Section 8.3 trips tier 1 on
        # the third consecutive failure.
        for _ in range(3):
            client.post(
                "/api/secure/login",
                json={"username": "alexrivera", "password": "WrongPass1!"},
            )
        locked = client.post(
            "/api/secure/login",
            json={"username": "alexrivera", "password": "Staff123!"},
        )
        check("tier 1 lockout is enforced", locked.status_code == 423, locked.text[:100])
        check("lockout returns retry_after", locked.json().get("retry_after", 0) >= 1)

        # Forgot Password for a seeded resident.
        started = client.post(
            "/api/secure/forgot/start", json={"username": "mariasantos"}
        )
        check("forgot returns three questions", len(started.json()["data"]["questions"]) == 3)
        answered = client.post(
            "/api/secure/forgot/answer",
            json={
                "username": "mariasantos",
                "question_key": 3,
                "answer": "Bantay",
                "re_enter_answer": "Bantay",
            },
        )
        check("security answer accepted", answered.status_code == 200, answered.text[:120])
        reset_challenge = answered.json()["data"]["challenge"]
        reset_code = last_code(RESIDENT_EMAIL)
        reset_verified = client.post(
            "/api/secure/forgot/verify-otp",
            json={"challenge": reset_challenge, "code": reset_code},
        )
        check("reset OTP returns a grant", reset_verified.status_code == 200)
        reset_token = reset_verified.json()["data"]["reset_token"]

        direct = client.post(
            "/api/secure/change-password",
            json={"password": "NoGrant1!", "re_enter_password": "NoGrant1!"},
        )
        check("change password without a grant is refused", direct.status_code == 403)
        changed = client.post(
            "/api/secure/change-password",
            json={
                "reset_token": reset_token,
                "password": new_password,
                "re_enter_password": new_password,
            },
        )
        check("change password succeeds", changed.status_code == 200, changed.text[:100])
        replay = client.post(
            "/api/secure/change-password",
            json={
                "reset_token": reset_token,
                "password": "NoGrant1!",
                "re_enter_password": "NoGrant1!",
            },
        )
        check("reset grant is single use", replay.status_code == 403)

        old_login = client.post(
            "/api/secure/login",
            json={"username": "mariasantos", "password": "Resident123!"},
        )
        check("old password is refused", old_login.status_code == 401)
        new_login = client.post(
            "/api/secure/login",
            json={"username": "mariasantos", "password": new_password},
        )
        check("new password is accepted", new_login.status_code == 200, new_login.text[:100])
        new_code = last_code(RESIDENT_EMAIL)
        new_done = client.post(
            "/api/secure/login/verify-otp",
            json={
                "challenge": new_login.json()["data"]["challenge"],
                "code": new_code,
            },
        )
        check("new password reaches a session", new_done.status_code == 200)
        resident_token = new_done.json()["data"]["token"]
        denied = client.get(
            "/api/admin/security/dashboard", headers=auth(resident_token)
        )
        check("resident cannot open the dashboard", denied.status_code == 403)

        # Admin path.
        admin_login = client.post(
            "/api/secure/login", json={"username": "p9admin", "password": "Admin123!"}
        )
        check("admin password accepted", admin_login.status_code == 200, admin_login.text[:100])
        admin_code = last_code(ADMIN_EMAIL)
        admin_done = client.post(
            "/api/secure/login/verify-otp",
            json={
                "challenge": admin_login.json()["data"]["challenge"],
                "code": admin_code,
            },
        )
        check("admin OTP creates a session", admin_done.status_code == 200)
        admin_token = admin_done.json()["data"]["token"]
        admin_csrf = admin_done.json()["data"]["csrf_token"]

        # Signature attacks.
        squatted = client.post(
            "/api/secure/login",
            json={"username": "' OR '1'='1", "password": "whatever"},
        )
        check("SQL injection is refused", squatted.status_code == 401)
        xss = client.post(
            "/api/secure/login",
            json={"username": "<script>alert(1)</script>", "password": "whatever"},
        )
        check("XSS username is refused", xss.status_code == 401)

        # Three IPs for one username → account-targeted flag.
        for ip in ("10.10.10.1", "10.10.10.2", "10.10.10.3"):
            client.post(
                "/api/secure/login",
                headers={"X-Forwarded-For": ip},
                json={"username": "targetuser", "password": "WrongPass1!"},
            )
        # Ten failures from one forwarded IP → IP flag and block.
        for index in range(10):
            client.post(
                "/api/secure/login",
                headers={"X-Forwarded-For": "203.0.113.9"},
                json={"username": f"ghost{index}", "password": "WrongPass1!"},
            )
        blocked = client.post(
            "/api/secure/login",
            headers={"X-Forwarded-For": "203.0.113.9"},
            json={"username": "ghost11", "password": "WrongPass1!"},
        )
        check("IP block is enforced", blocked.status_code == 429, blocked.text[:100])

        # Run the monitoring script against the same database.
        from database import SessionLocal
        from services.monitoring import format_report, scan

        db = SessionLocal()
        try:
            report = scan(db)
        finally:
            db.close()
        print()
        print(format_report(report))
        print()
        check("monitor wrote flags", report["new"] >= 2, str(report["new"]))
        patterns = {finding["pattern"] for finding in report["findings"]}
        check("IP flag detected", "IP over threshold" in patterns)
        check("targeted-account flag detected", "Account targeted" in patterns)

        dashboard = client.get(
            "/api/admin/security/dashboard", headers=auth(admin_token)
        )
        check("admin opens the dashboard", dashboard.status_code == 200)
        data = dashboard.json()["data"]
        for key in ("summary", "hourly_failures", "top_ips", "flags", "events"):
            check(f"dashboard has {key}", key in data)
        check("flags are visible", len(data["flags"]) >= 2)
        xss_rows = [
            row
            for row in data["events"]
            if "<script>alert(1)</script>" in str(row.get("username_typed", ""))
        ]
        check("attacker username is stored as text", bool(xss_rows))

        no_csrf_admin = client.post(
            "/api/secure/logout", headers=auth(admin_token)
        )
        check("admin logout without CSRF is refused", no_csrf_admin.status_code == 403)
        admin_logout = client.post(
            "/api/secure/logout",
            headers={**auth(admin_token), "X-CSRF-Token": admin_csrf},
        )
        check("admin logout works", admin_logout.status_code == 200)

    print()
    if failures:
        print(f"REHEARSAL FAILED: {len(failures)} check(s): {', '.join(failures)}")
        return 1
    print("REHEARSAL PASSED: every live check succeeded.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
