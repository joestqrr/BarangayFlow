# BarangayFlow — Requirements (Phase 1)

**Status:** Draft for validation — do not treat as verified policy for any specific barangay.
**Scope:** Single-barangay MVP, fictional sample data only.
**Method:** Agile — validate with 2–3 residents + 1–2 staff before building; revise this file when interviews contradict it.

## 1. Problem statement

Barangay document requests may involve manual forms, physical visits, repeated follow-ups, paper records, and limited visibility into processing status.

- Residents may not know if a request was received, is under review, needs correction, or is ready for pickup.
- Staff may struggle to organize incoming requests and keep consistent records with manual tracking.

BarangayFlow provides one system to submit, review, track, and manage requests. Treat this as the intended problem statement, not a claim about every barangay.

## 2. Users and permissions

Roles are configurable — do not assume every barangay has the same staffing.

| Capability | Resident | Staff | Admin |
|---|---|---|---|
| Register / log in | self-register | login only (provisioned) | login |
| Manage own profile | yes | own account | own account |
| View document types + requirements | yes | yes | yes + configure |
| Submit request + attachments | own only | no (cannot submit as resident) | no |
| View own requests + timeline + staff remarks | own only | — | — |
| View request queue, search/filter | no | yes (per permission) | yes |
| Review: approve for processing / reject with reason / request correction | no | yes | yes |
| Update status + pickup instructions | no | yes | yes |
| Resident lookup | own profile only | permitted fields only | permitted fields only |
| Manage document types | no | no (unless authorized) | yes |
| Manage staff accounts + roles | no | no | yes |
| View reports / audit logs | no | reports (own scope) | reports + audit logs |
| System settings | own settings | no | yes |

Backend enforces all of this. Hiding a button in Flutter is not a security control. Residents must never reach staff screens by URL change, and Resident A must never read Resident B's requests.

## 3. Document types (configurable examples)

Starter set — all details confirmed per participating barangay, never hardcoded as universal policy:

1. Barangay Clearance
2. Certificate of Residency
3. Certificate of Indigency
4. Other (admin-defined)

Per document type, admins configure:
- Required fields (e.g., full name, address, purpose — exact list per barangay)
- Required attachments (type, max size, optional vs required)
- Fee amount (or "confirm with barangay" if none / varies)
- Eligibility notes
- Estimated processing time (or "to be confirmed")
- Pickup procedure + what to bring

No real resident PII in seeds or demos.

## 4. Request workflow (MVP)

1. Resident signs in.
2. Resident selects document type and reads requirements.
3. Resident enters required info + purpose.
4. Resident attaches supporting files if required.
5. System validates, creates request, generates unique reference number (shown immediately).
6. Staff triages queue and opens request.
7. Staff actions: start review, request correction (with instructions), approve for processing, or reject (with reason). Every action is recorded with actor + timestamp.
8. Staff updates status as work progresses + adds remarks / pickup instructions.
9. Resident gets in-app notification + sees timeline update.
10. Staff marks Ready for Pickup when applicable.
11. Staff marks Completed only after the barangay's completion procedure is satisfied (not on approval alone).

The system tracks requests. It does not auto-issue legally valid certificates and does not replace signatures, fees, or in-person verification.

### Submission limits (anti-spam)

Enforced on the server in `services/request_limits.py`, so the offline outbox
and any other client obey them too:

- **One open request per document type.** Cancelling, a rejection or completion
  frees the slot. A `Needs Correction` request keeps it, because that request
  should be resubmitted rather than duplicated.
- **Three open requests per resident** in total.
- **Five submissions per resident in any rolling 24 hours**, counting cancelled
  and rejected rows, so cancel-and-refile cannot loop past the open cap.

The first two answer `409` (`request_already_open`, `too_many_open_requests`);
the daily cap answers `429` (`daily_request_limit`). Each message names the
request already in flight and its reference number. A replayed `client_token`
returns the original request and is never counted as a new submission.

## 5. Statuses and transition map

Canonical statuses: `Submitted`, `Under Review`, `Needs Correction`, `Processing`, `Ready for Pickup`, `Completed`, `Rejected`, `Cancelled`.

Terminal: `Completed`, `Rejected`. (`Cancelled` is terminal once set.)

| From → To | Actor | Notes |
|---|---|---|
| Submitted → Under Review | Staff | Start of review |
| Submitted → Cancelled | Resident (own, before review) / Staff | Resident cancels own; staff may cancel duplicates with remark |
| Under Review → Needs Correction | Staff | Must include correction instructions |
| Under Review → Processing | Staff | Approval for processing, not completion |
| Under Review → Rejected | Staff | Must include reason |
| Needs Correction → Under Review | Resident | Resubmit returns to review |
| Needs Correction → Cancelled | Resident (own) | — |
| Processing → Ready for Pickup | Staff | Must include pickup instructions |
| Processing → Needs Correction | Staff | Deficiency found mid-processing, with instructions |
| Ready for Pickup → Completed | Staff | Only after completion procedure satisfied |
| Ready for Pickup → Needs Correction | Staff | Rare; e.g., pickup check finds issue — prefer new review note |

Rules:
- No transition out of `Completed` / `Rejected`. A rejected resident files a new request.
- Every transition writes `request_status_history`: actor, timestamp, previous status, new status, remarks.
- Invalid or unauthorized transitions are rejected by the API with 422/403, even if the UI allowed the tap.
- Reference number is assigned once at submission and never changes.

## 6. Functional requirements (MVP must)

- Auth: resident register/login, staff/admin login, secure session/token, password hashing.
- Profile: resident views/updates own profile.
- Catalog: list document types + requirements.
- Submission: validated form + purpose + attachments (type/size checked server-side), reference number returned.
- Tracking: My Requests list + detail timeline (status history + staff remarks).
- Staff queue: dashboard counts, searchable/filterable/paginated request list.
- Review: open request + attachments, approve / reject / request correction with mandatory remarks where noted above.
- Status updates with remarks + pickup instructions.
- In-app notifications + history for status changes. Push/email designed as pluggable later, not required now.
- Admin: manage document types, staff accounts/roles, settings, audit logs, reports.
- Reports: received per period, by status/type, completed/rejected/outstanding, avg processing time when timestamps are reliable.
- Attachments: metadata in PostgreSQL, file bytes in secured storage (not large DB columns), no public URLs for private files.

### 6.1 Offline submission (hybrid online/offline)

A resident with no connection can still file a request. The device keeps it in
a local outbox and sends it automatically once the API is reachable.

- The queued state (`Waiting for internet` / `Not sent`) exists **only on the
  device**. The server never stores it: staff cannot act on a request they
  have not received, so a draft is not in the queue and has no `BF-` reference.
- Drafts show a local `DRAFT-XXXXXX` label. That label is not a reference
  number and must never be presented as one.
- Every attempt carries a per-draft `client_token`. `POST /api/requests`
  returns the existing request (200) when it has already seen that token for
  the same resident, so retrying after a lost response cannot duplicate a
  request or reference number.
- Sync triggers: queuing a draft, a 15-second retry while one is waiting, app
  resume, and an explicit "Send now".
- On success the draft is replaced by the real server request in My Requests
  and Home.
- A server rejection (inactive document type, validation) marks the draft
  `Not sent` with the server's message; it is retried only when the resident
  taps "Try again". A `401` pauses the queue and keeps every draft until the
  resident signs in again.
- Attachments are **not** queued in v1: the attachment endpoint needs the
  server-side request id. The resident attaches the file from the request
  detail screen after it syncs (allowed while `Submitted`).
- Read-only catalog data (document types) is snapshotted to disk so the
  request flow can start offline. Request statuses are never served from disk
  — a stale status would be worse than an honest offline message.

## 7. Non-functional / security

- PostgreSQL authoritative; Flutter talks only via Flask REST JSON.
- Backend RBAC on every sensitive route; pagination/filter/search on lists.
- Validate all input server-side; check file type/size/permissions.
- Audit-log staff decisions and admin changes; logs exclude passwords/tokens/PII beyond need.
- Rate limits + common web protections; HTTPS in deployment.
- Retention/backup/recovery procedures defined before pilot.
- Follow Data Privacy Act of 2012; confirm obligations with adviser/participating barangay.

## 8. Non-goals for v0.1

Appointment scheduling, online payments, SMS notifications, multi-barangay deployment, advanced analytics. Log as v0.2 backlog — do not build now.

> Proposed v0.2 scope for multi-barangay configuration and resident ID
> verification is in `docs/multi-barangay-and-verification-plan.md`. It is not
> approved and does not change this section until owner/adviser sign-off.
> Proposed pilot: Cabadbaran City, Agusan del Norte — 3–5 barangays.

## 9. Open questions (ask in interviews)

1. Exact required fields + IDs per document type?
2. Fees: amount, exemptions, where/how paid?
3. Processing time + pickup hours + what resident brings?
4. Who on staff reviews/approves? One or two levels?
5. When is a request legally "completed" (signature, logbook, ID check)?
6. Cancellation policy: until what point can a resident cancel?
7. Retention: how long to keep requests/attachments?

## 10. Phase 1 exit criteria

- [ ] This file reviewed against at least one resident + one staff conversation (or marked "unvalidated draft" if not yet done).
- [ ] Transition table §5 agreed; no other transitions allowed in Phase 5 without updating this file.
- [ ] Document-type fields §3 confirmed as "configurable, TBD per barangay" — no hardcoded fees/policies in code.
- [ ] Non-goals §8 acknowledged; no v0.2 scope in MVP build.
