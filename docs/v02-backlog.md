# BarangayFlow v0.2 Backlog (deferred — do not build in v0.1)

Non-goals from `docs/requirements.md` §8 plus triaged Phase 10 items.
Rule: a v0.2 item starts only with owner approval + its own phase plan.

## Product non-goals (need barangay + adviser sign-off first)

- Appointment scheduling, online payments, SMS notifications, multi-barangay
  deployment, advanced analytics.
- Multi-barangay + per-barangay requirements + resident ID verification:
  proposed plan in `docs/multi-barangay-and-verification-plan.md`
  (awaiting approval; not part of v0.1). Pilot scope: Cabadbaran City,
  Agusan del Norte — 3–5 barangays.
- Push/email providers beyond the `register_provider` seam (requires
  cost/privacy review — no paid service without it).
- Per-account export + delete (retention purge procedure; history/audit must
  stay consistent — design before coding).

## Auth & accounts

- Refresh tokens / session management (currently fixed 12h JWT).
- Password reset flow (currently admin-provisioned passwords only).
- Resident-initiated account deletion.

## Files & sharing

- Mobile share-sheet / gallery save for downloads (currently browser
  download on web, temp-dir save on desktop/mobile).
- Multiple attachments per submit in one picker action (currently one file
  per pick, repeatable).

## Ops & staging

- Reverse-proxy rate limits + HSTS (app has in-memory auth limits,
  body caps, and baseline headers; proxy terminates the rest).
- Nightly `pg_dump` automation + restore drills (procedure documented in
  README §9, not yet scheduled anywhere).
- Report exports (CSV/PDF) beyond the on-screen summary.

## Triaged out (wont-fix with reason)

- Staff push notifications: staff are the actors, residents are notified;
  a staff inbox adds noise without a workflow need.
- Real-time (websocket) updates: polling-on-navigate is sufficient for
  barangay-scale queues; revisit with measured load data.
