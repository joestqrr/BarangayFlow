"""IT 107 monitoring-script tests (section 14)."""

from datetime import timedelta, timezone

from models import ActivityLog, SecurityFlag
from services.activity import now_ph
from services.monitoring import format_report, scan


def _event(db, event, moment, *, username="someone", ip="1.1.1.1", user_id=None):
    db.add(
        ActivityLog(
            event_type=event,
            username_typed=username,
            user_id=user_id,
            ip_address=ip,
            user_agent="pytest",
            created_at=moment.astimezone(timezone.utc),
        )
    )


def test_monitor_detects_all_four_patterns_and_does_not_duplicate(db):
    now = now_ph()

    # 1. One IP with 10 failures across four usernames.
    for index in range(10):
        _event(
            db,
            "LOGIN_FAILED",
            now - timedelta(minutes=index + 1),
            username=f"ghost{index % 4}",
            ip="1.1.1.1",
        )

    # 2. One account attacked from three different IPs.
    for ip in ("2.2.2.1", "2.2.2.2", "2.2.2.3"):
        _event(
            db,
            "LOGIN_FAILED",
            now - timedelta(minutes=5),
            username="targetuser",
            ip=ip,
        )

    # 3. Five wrong OTPs for one account inside ten minutes.
    for index in range(5):
        _event(
            db,
            "OTP_FAILED",
            now - timedelta(minutes=20 + index),
            username="otpuser",
            ip="3.3.3.3",
        )

    # 4. A successful log-in between midnight and 5 AM Philippine time.
    off_hours = now.replace(hour=2, minute=0, second=0, microsecond=0)
    if off_hours > now:
        off_hours -= timedelta(days=1)
    _event(db, "LOGIN_SUCCESS", off_hours, username="nightowl", ip="4.4.4.4")
    db.commit()

    result = scan(db, now)
    patterns = {finding["pattern"] for finding in result["findings"]}
    assert "IP over threshold" in patterns
    assert "Account targeted" in patterns
    assert "OTP guessing" in patterns
    assert "Off-hours log-in" in patterns
    assert result["new"] >= 4
    assert "IT 107 Monitoring Report" in format_report(result)

    # The same day's second run writes no duplicate flags.
    again = scan(db, now)
    assert again["new"] == 0
    assert db.query(SecurityFlag).count() == len(again["findings"])


def test_monitor_ignores_clean_logs(db):
    now = now_ph()
    # A successful log-in between 12:00 AM and 5:00 AM PHT is itself a flagged
    # pattern, so pick a daytime moment inside the 24-hour scan window. Using
    # "now - 10 minutes" made this test fail whenever the suite ran after
    # midnight.
    daytime = now.replace(hour=10, minute=0, second=0, microsecond=0)
    if daytime > now:
        daytime -= timedelta(days=1)
    _event(db, "LOGIN_SUCCESS", daytime, username="normal")
    db.commit()
    result = scan(db, now)
    assert result["findings"] == []
    assert result["new"] == 0
