"""Detection logic behind ``scripts/monitor.py`` (IT 107 section 14).

The script scans the last 24 hours of the append-only activity log, finds four
patterns, and writes one flag per pattern/target/day. It is deliberately a
plain function so the test suite can call it without spawning a process.
"""

from __future__ import annotations

from collections import defaultdict
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from sqlalchemy.orm import Session

from models import ActivityLog, SecurityFlag
from services.activity import now_ph, ph_string
from services.it107 import IP_BLOCK_THRESHOLD

PHT = ZoneInfo("Asia/Manila")


def _as_pht(value: datetime | None) -> datetime | None:
    if value is None:
        return None
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(PHT)


def _flag(
    db: Session,
    *,
    pattern: str,
    severity: str,
    target: str,
    details: str,
    flag_date,
    findings: list[dict],
) -> None:
    existing = (
        db.query(SecurityFlag)
        .filter_by(pattern=pattern, target=target, flag_date=flag_date)
        .first()
    )
    if existing is not None:
        findings.append(
            {
                "pattern": pattern,
                "severity": severity,
                "target": target,
                "details": details,
                "new": False,
            }
        )
        return
    db.add(
        SecurityFlag(
            pattern=pattern,
            severity=severity,
            target=target[:255],
            details=details,
            flag_date=flag_date,
        )
    )
    findings.append(
        {
            "pattern": pattern,
            "severity": severity,
            "target": target,
            "details": details,
            "new": True,
        }
    )


def scan(db: Session, now: datetime | None = None) -> dict:
    """Return ``{"scanned", "findings", "new", "existing", "timestamp"}``."""
    now_pht = (now or now_ph()).astimezone(PHT)
    since = now_pht.astimezone(timezone.utc) - timedelta(hours=24)
    rows = (
        db.query(ActivityLog)
        .filter(ActivityLog.created_at >= since)
        .order_by(ActivityLog.created_at.asc())
        .all()
    )
    findings: list[dict] = []
    flag_date = now_pht.date()

    failures = [row for row in rows if row.event_type == "LOGIN_FAILED"]
    otp_failures = [row for row in rows if row.event_type == "OTP_FAILED"]
    logins = [row for row in rows if row.event_type == "LOGIN_SUCCESS"]

    # 1. One IP at or above the seeded threshold, across any usernames.
    by_ip: dict[str, list[ActivityLog]] = defaultdict(list)
    for row in failures:
        if row.ip_address:
            by_ip[row.ip_address].append(row)
    for ip_address, attempts in by_ip.items():
        if len(attempts) < IP_BLOCK_THRESHOLD:
            continue
        usernames = {row.username_typed or "" for row in attempts}
        usernames.discard("")
        _flag(
            db,
            pattern="IP over threshold",
            severity="HIGH",
            target=ip_address,
            details=f"{len(attempts)} failures, {len(usernames)} usernames",
            flag_date=flag_date,
            findings=findings,
        )

    # 2. One username attacked from three or more different IPs.
    by_username: dict[str, set[str]] = defaultdict(set)
    for row in failures:
        if row.username_typed and row.ip_address:
            by_username[row.username_typed].add(row.ip_address)
    for username, ips in by_username.items():
        if len(ips) < 3:
            continue
        _flag(
            db,
            pattern="Account targeted",
            severity="MED",
            target=username,
            details=f"failures from {len(ips)} IPs",
            flag_date=flag_date,
            findings=findings,
        )

    # 3. Five or more wrong OTPs for one account inside a 10-minute window.
    by_account: dict[str, list[datetime]] = defaultdict(list)
    for row in otp_failures:
        key = row.username_typed or f"user:{row.user_id}"
        moment = _as_pht(row.created_at)
        if moment is not None:
            by_account[key].append(moment)
    for account, moments in by_account.items():
        moments.sort()
        hit = None
        for index, start in enumerate(moments):
            window = [m for m in moments[index:] if m <= start + timedelta(minutes=10)]
            if len(window) >= 5:
                hit = window
                break
        if hit is None:
            continue
        _flag(
            db,
            pattern="OTP guessing",
            severity="MED",
            target=account,
            details=f"{len(hit)} wrong OTPs in 10 min",
            flag_date=flag_date,
            findings=findings,
        )

    # 4. A successful log-in between 12:00 AM and 5:00 AM Philippine time.
    for row in logins:
        moment = _as_pht(row.created_at)
        if moment is None or not (0 <= moment.hour < 5):
            continue
        account = row.username_typed or f"user:{row.user_id}"
        _flag(
            db,
            pattern="Off-hours log-in",
            severity="LOW",
            target=account,
            details=f"successful log-in at {moment.strftime('%I:%M %p')} PHT",
            flag_date=flag_date,
            findings=findings,
        )

    db.commit()
    new_count = sum(1 for finding in findings if finding["new"])
    return {
        "scanned": len(rows),
        "findings": findings,
        "new": new_count,
        "existing": len(findings) - new_count,
        "timestamp": ph_string(now_pht),
        "window": "last 24 hours",
    }


def format_report(result: dict) -> str:
    lines = [
        f"IT 107 Monitoring Report  -  {result['timestamp']}",
        f"Scanned: {result['scanned']:,} events ({result['window']})",
    ]
    for finding in result["findings"]:
        severity = finding["severity"].ljust(4)[:4]
        lines.append(
            f"[{severity}] {finding['pattern']:<20} "
            f"{finding['target']:<24} {finding['details']}"
        )
    if not result["findings"]:
        lines.append("No attack patterns found.")
    lines.append(
        f"New flags written: {result['new']}      "
        f"Already flagged today: {result['existing']}"
    )
    return "\n".join(lines)
