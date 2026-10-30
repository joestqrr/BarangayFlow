# BarangayFlow — Multi-Barangay, Dynamic Requirements, and Identity Verification Plan

**Status:** Phase A implemented in the working tree (uncommitted); Phases B–E
**not implemented**
**Target version:** BarangayFlow v0.2
**Last revised:** 2026-10-29
**Phase A audit:** re-verified 2026-10-29 — backend 68 tests pass, Flutter 128
tests pass; PostgreSQL migration run still pending (§20.4)
**Pilot geography:** Cabadbaran City, Agusan del Norte — **3–5 barangays**
**Supersedes:** `docs/requirements.md` §3 and §8, and the "multi-barangay deployment"
line in `docs/v02-backlog.md`, **only after owner/adviser sign-off**
**Related:** `docs/requirements.md`, `docs/development-phases.md`, `docs/v02-backlog.md`

> Sections 1–19 describe proposed work, with Phase A now implemented (see §20
> for the actual state and deviations). Phases B–E are still proposals: do not
> claim their features, schema, or endpoints exist. Before implementing them,
> inspect the current repository, migrations, and tests, and adapt the plan to
> the actual codebase. Do not run migrations against important data without a
> backup and a tested restore path.

---

## 1. Summary

BarangayFlow's v0.1 is a single-barangay MVP. Document types and checklist
notes are already admin-editable, but:

- there is no `barangays` record, so every document type, request, staff queue,
  report, and audit log is global;
- a "requirement" is display text, not a rule the server enforces;
- registration has no barangay selection and no identity check;
- one hardcoded status map applies to every deployment;
- there is no draft/published versioning for service configuration.

This plan adds:

1. **Per-barangay operation** — one deployment, isolated by `barangay_id`.
2. **Versioned, dynamic requirements** — draft/published form schemas and
   attachment slots, validated server-side and snapshotted per request.
3. **Identity verification** — a policy-driven capability. The Cabadbaran pilot
   proposes requiring it before the first request, with manual staff review.
4. **A defined geographic rollout** — Cabadbaran City first, 3–5 barangays,
   not the whole province.

### 1.1 Launch decisions

| Decision | Recommendation | Why |
|---|---|---|
| Deployment | One app, one PostgreSQL database, row-level `barangay_id` | One codebase; subdomains later |
| Tenant | Barangay. City/province are grouping fields | The barangay owns the service and data |
| Account creation | Create immediately; verification starts as `not_submitted` when required | Avoid dead-ends; user can check status and resubmit |
| Verification gate | Policy-driven; Cabadbaran pilot = required before first request | Same control without blocking signup |
| Verification method | Manual staff review; optional match pre-check | OCR alone cannot prove identity or authenticity |
| Auto-approve / auto-reject | **No** for the pilot | Human decision is authoritative; avoid false rejections |
| Workflow | One canonical lifecycle; configurable labels/limited options | No generic workflow engine |
| Service configuration | Draft → validate → publish → immutable version | Protects historical requests |
| Pilot geography | Cabadbaran City, 3–5 barangays | Dense support, one city government, real variation |
| Province | Phase 3, after city references | A province has many buyers and no shared process |

### 1.2 What changed from the earlier draft

This revision incorporates the revised architecture and policy plan:

- `users.barangay_id` is **nullable only for `super_admin`**, with backend and
  test enforcement for everyone else.
- Explicit staff **permissions** replace "all staff can do everything."
- Document services use **draft/published immutable versions**, not a mutable
  JSON column on the live type.
- Request snapshots include **all published terms**, not only the schema and name.
- Identity verification is **policy-driven per barangay**, with states for
  `not_required`, `not_submitted`, `pending_review`, `needs_resubmission`,
  `verified`, `rejected`, and optional `expired`.
- No automatic approval or rejection based on OCR or a score during the pilot.
- Evidence is minimized: selfie and ID back are optional, and ID numbers are
  optional. Duplicate detection, if used, requires a keyed HMAC.
- Workflow configuration may not strand active requests; publication is
  validated and audited.
- Retention is agreed per barangay, not invented as a universal period.
- **Cabadbaran City** and its 3–5 barangay pilot are now explicit.

### 1.3 Stack note

The planning documents name Flask, but the current backend is **FastAPI +
SQLAlchemy + Alembic** (`backend/app.py`, `backend/models/`, `backend/routes/`).
This plan targets the actual codebase. Do **not** rewrite to Flask. Keep the
REST/JSON contract and PostgreSQL as the authoritative database.

Housekeeping: update the stack line in `docs/development-phases.md` from Flask
to FastAPI so future plans do not inherit the mismatch.

---

## 2. Geographic Scope: Cabadbaran City Pilot

### 2.1 City profile

| Item | Value |
|---|---|
| City | Cabadbaran City |
| Province | Agusan del Norte |
| Region | Caraga (Region XIII) |
| PSGC | `160203000` |
| Barangays | **31** |
| Population | 82,343 (2024 census) |
| Income class | 3rd city income class |
| Distance to Butuan | ~29 km |
| Languages | Cebuano, Surigaonon, English, Filipino |

Cabadbaran is a manageable first market: 31 barangays is large enough to prove
repeatability but small enough to onboard by hand. It is also the de jure
capital of Agusan del Norte, although provincial offices still operate in
Butuan. Treat a provincial partnership as an opportunity, not the plan.

*Figures: PSA 2024 census and PSGC (city code `160203000`); verify before
publishing public-facing copy.*

### 2.2 Scope ladder

| Stage | Geography | Barangays | Goal | Rough timing |
|---|---|---|---|---|
| 0 | 1 barangay | 1 | Validate workflow and gain a design partner | 4–8 weeks |
| 1 | **Cabadbaran City** | **3–5** | Prove repeatable onboarding and configuration | 90 days |
| 2 | Cabadbaran City | up to 31 | City-wide MOU, shared templates, paid | 6–12 months |
| 3 | Agusan del Norte | 2–3 LGUs | Reference selling, provincial partnership | 12–24 months |
| 4 | Caraga / national | — | Scale | Later |

**Do not start province-wide.** Agusan del Norte has 10 municipalities,
Cabadbaran as its component city, and Butuan as a separate highly urbanized
city. That is at least 12 independent LGU buyers, each with its own procurement,
politics, and process. A province-first launch multiplies sales and support
before the product is repeatable.

### 2.3 Recommended 3–5 barangay mix

Final selection depends on willingness, not population. Use a mix that tests
real variation:

| Role in pilot | Candidate barangays | Why |
|---|---|---|
| Urban design partner | Poblacion 9 (3,797), Poblacion 4 (1,745), Poblacion 3 (2,306) | City-center density; easy weekly feedback |
| High-volume | La Union (7,400), Del Pilar (6,181), Mabini (6,661), Tolosa (5,998) | Tests queue volume and staff load |
| Peri-urban | Sanghan (3,258) | New provincial capitol area; mixed demand |
| Rural / connectivity | Puting Bato (3,362), Bay-ang (1,580), Bayabas (1,573) | Tests offline use and low-signal conditions |

**Default slate to validate, not a final decision:**

1. Poblacion 9 — urban design partner, 3,797
2. Poblacion 4 — urban, lower volume, 1,745
3. La Union — high volume, 7,400
4. Sanghan — peri-urban, 3,258
5. Bay-ang — rural/connectivity, 1,580

Selection criteria for each barangay:

1. A captain or secretary who will act as a weekly design partner.
2. Enough request volume to measure activation, not just a demo.
3. Staff capacity to review requests and identities.
4. Reliable smartphone/data coverage in the barangay hall (or a real offline need).
5. Willingness to sign an MOU and a data-processing agreement.
6. Proximity to the team for support and observation.
7. A mix of urban and rural so configuration and connectivity are tested.

### 2.4 Seed and directory behavior

- Seed **all 31 Cabadbaran barangays** for an accurate public directory.
- Mark only the 3–5 pilot barangays as `accepting_registrations = true`.
- Show the rest as "not yet available" with a waitlist form. This measures demand
  and gives the city a reason to expand.
- Add `psgc_code` for each barangay so names never collide across LGUs.
- City/province are grouping fields, not separate tenancy levels.
- Do **not** build a city dashboard until the city pays for it. A read-only
  aggregate report is a later city-wide feature.

### 2.5 What "1 city" means for the product

- Tenant = barangay. A city is a grouping of tenants.
- The schema supports many cities, but the pilot operates one.
- Shared city templates: a new Cabadbaran barangay can clone the city's standard
  document types and workflow settings.
- No inter-LGU routing, provincial dashboards, or regional analytics in v0.2.
- Resident copy should be plain English/Filipino. Cebuano support is a plus for
  Cabadbaran but not a launch blocker.

---

## 3. Current State Audit

| Area | Today | Gap |
|---|---|---|
| Tenancy | No `barangays` table | Cannot isolate data |
| `DocumentType.name` | Globally unique | Two barangays cannot both offer "Barangay Clearance" |
| `DocumentRequirement` | `label`, `detail`, `is_required` only | Not linked to form fields or files; not enforced |
| Service config | Mutable row with `requirements` | No draft, publish, or immutable version |
| Resident signup | Email, password, full name, address | No barangay, birthdate, consent, or ID |
| Request form | `purpose`, `request_type`, one optional file | No dynamic fields or requirement slots |
| Attachments | Flat metadata, no requirement key | Staff cannot tell which file satisfies which requirement |
| Staff queue | All requests | No tenant filter |
| Permissions | Role-only | All staff are equivalent |
| Statuses | `VALID_TRANSITIONS` hardcoded in `models/__init__.py` | Same process for every barangay |
| Reference number | `BF-YYYY-NNNNNN` | No per-barangay prefix |
| Roles | `resident`, `staff`, `admin` | No platform-level `super_admin` |
| Public catalog | Every route requires auth | Signup cannot list barangays before login |
| Upload storage | `backend/uploads/` flat | No tenant path, no private verification area |
| History | Detail shows the current document type name | Renaming/editing a type rewrites history retroactively |

Key files: `backend/models/__init__.py`,
`backend/routes/{auth,document_types,requests,staff,reports,admin}.py`,
`backend/services/{auth,requests}.py`, `backend/seed.py`,
`lib/screens/resident/{auth_screens,resident_flow,resident_home,resident_lists}.dart`,
`lib/screens/staff/{staff_manage,staff_pages}.dart`, `lib/offline/`.

---

## 4. Target Architecture

### 4.1 Tenant model

```
barangays (Cabadbaran City)
   ├── users (residents, staff, barangay admin, super_admin)
   ├── document_types
   │      └── document_type_versions (draft → published → retired)
   ├── document_requests
   │      ├── request_status_history
   │      └── request_attachments
   ├── identity_verifications
   ├── notifications
   └── audit_logs
```

Rules:

- A resident belongs to exactly **one** barangay for the MVP.
- Staff and barangay admins belong to one barangay and see only that tenant.
- `super_admin` is platform-level and may have **no** barangay membership.
- A resident's barangay is fixed after registration; transfer is an admin action.
- Email remains globally unique (one login per person). Multi-barangay membership
  is deferred until a real need is demonstrated.
- City and province are grouping fields on `barangays`, not tenancy levels.

### 4.2 Roles and permissions

Roles set a default permission set. The backend checks permissions, not just
role names.

| Role | Scope | Default permissions |
|---|---|---|
| `resident` | One barangay | Own profile, own requests, own verification |
| `staff` | One barangay | `requests.review`, `requests.decide` |
| `admin` | One barangay | Staff defaults + `catalog.edit`, `catalog.publish`, `verifications.review`, `staff.manage`, `settings.edit`, `audit.view` |
| `super_admin` | Platform | Barangay onboarding/support; no automatic resident data access |

Permission keys for the MVP:

- `requests.review`
- `requests.decide`
- `catalog.edit`
- `catalog.publish`
- `verifications.review`
- `staff.manage`
- `settings.edit`
- `audit.view`

Implement with `users.permissions` (JSON) for the pilot or a small role-permission
table if the team prefers. Add a `require_permission("...")` dependency. Do not
assume every staff member can verify IDs or publish configuration.

### 4.3 `super_admin` membership

A non-nullable `users.barangay_id` conflicts with a platform administrator.
Resolution for the MVP:

- `users.barangay_id` is **nullable at the database level**.
- Backend validation rejects any non-`super_admin` user without a barangay,
  including at registration and staff provisioning.
- With the current `role_id` foreign key, a portable `CHECK` is awkward; enforce
  the invariant in a service guard plus tests, or add a PostgreSQL trigger/
  constraint if the team can maintain it.
- Add tests that a resident or staff account cannot be created without a
  barangay, and that a `super_admin` cannot use barangay-scoped routes as a
  shortcut.
- A later multi-membership design should use a membership table, not overload
  this field.

Do not "solve" the conflict by letting ordinary users omit their barangay.

### 4.4 Tenant resolution and isolation

- Derive role and barangay from the **database user row** after authentication.
  A JWT claim is a hint, never authority.
- Scope every tenant-owned query: requests, attachments, profiles,
  notifications, document types, versions, reports, audit records, and
  verification queues.
- Validate parent-child relationships: an attachment or status event must belong
  to a request the actor can access; a verification record must belong to the
  actor's barangay.
- Cross-tenant reads return **404**, not 403, so existence is not disclosed.
- `super_admin` cross-tenant actions use explicit platform endpoints and are
  audited. They are not a bypass on ordinary routes.
- Add a negative test matrix that tries Barangay B data while authenticated as
  Barangay A.
- PostgreSQL row-level security is optional. It is not a substitute for correct
  application authorization and should not be added for appearance.

---

## 5. Data Model

Use `sqlalchemy.JSON` rather than raw `JSONB` so the SQLite dev fallback still
works. PostgreSQL can use a JSONB dialect variant later.

### 5.1 Barangay

```python
class Barangay(Base):
    __tablename__ = "barangays"

    id = Column(Integer, primary_key=True)
    name = Column(String(150), nullable=False)
    slug = Column(String(80), unique=True, nullable=False, index=True)
    psgc_code = Column(String(12), unique=True, nullable=True, index=True)
    city_municipality = Column(String(120), nullable=False)
    province = Column(String(120), nullable=False)
    region = Column(String(120), nullable=True)
    address = Column(Text, nullable=True)
    public_contact = Column(String(255), nullable=True)
    logo_url = Column(String(500), nullable=True)
    office_hours = Column(Text, nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    accepting_registrations = Column(Boolean, nullable=False, default=True)
    reference_prefix = Column(String(12), nullable=False, default="BF")
    verification_policy = Column(JSON, nullable=True)
    workflow_config = Column(JSON, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)
```

Cabadbaran seed example:

```
name=Barangay Poblacion 9
slug=poblacion-9-cabadbaran
psgc_code=160203032
city_municipality=Cabadbaran City
province=Agusan del Norte
region=Caraga (Region XIII)
reference_prefix=POB9
```

### 5.2 User and profile

```python
class User(Base):
    # existing columns...
    barangay_id = Column(Integer, ForeignKey("barangays.id"), nullable=True, index=True)
    verification_status = Column(String(30), nullable=False, default="not_required")
    permissions = Column(JSON, nullable=True)
    consent_version = Column(String(20), nullable=True)
    consent_at = Column(DateTime(timezone=True), nullable=True)

class ResidentProfile(Base):
    # existing columns...
    birthdate = Column(Date, nullable=True)
    purok = Column(String(120), nullable=True)
```

`barangay_id` is nullable for `super_admin` only; enforce the invariant in the
service layer and tests. At registration, set `verification_status` to
`not_submitted` when the barangay policy requires verification; otherwise use
`not_required`.

### 5.3 Document types and versions

A `DocumentType` is the logical service. Its published content lives in an
immutable version row.

```python
class DocumentType(Base):
    __tablename__ = "document_types"

    id = Column(Integer, primary_key=True)
    barangay_id = Column(Integer, ForeignKey("barangays.id"), nullable=False, index=True)
    name = Column(String(150), nullable=False)  # admin-facing stable label
    is_active = Column(Boolean, nullable=False, default=True)
    published_version_id = Column(Integer, ForeignKey("document_type_versions.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    __table_args__ = (
        UniqueConstraint("barangay_id", "name", name="uq_document_types_barangay_name"),
    )

class DocumentTypeVersion(Base):
    __tablename__ = "document_type_versions"

    id = Column(Integer, primary_key=True)
    document_type_id = Column(Integer, ForeignKey("document_types.id", ondelete="CASCADE"), nullable=False)
    version_number = Column(Integer, nullable=False)
    status = Column(String(20), nullable=False, default="draft")  # draft | published | retired
    name = Column(String(150), nullable=False)          # what residents see
    description = Column(Text, nullable=True)
    schema = Column(JSON, nullable=False)
    fee_note = Column(String(255), nullable=True)
    processing_time_note = Column(String(255), nullable=True)
    eligibility_note = Column(Text, nullable=True)
    pickup_note = Column(Text, nullable=True)
    instructions = Column(Text, nullable=True)
    created_by_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    published_by_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    published_at = Column(DateTime(timezone=True), nullable=True)

    __table_args__ = (
        UniqueConstraint("document_type_id", "version_number",
                         name="uq_document_type_versions_number"),
    )
```

Rules:

- One draft at a time per document type.
- The published version's `name` and `description` are what residents see.
  `DocumentType.name` is the admin-facing stable label used for uniqueness.
- Publishing validates the draft, retires the previous published version, and
  sets `published_version_id` in one transaction.
- Only the published version is served to residents and used for new requests.
- Published versions are immutable. Editing means creating a new draft.
- Unsupported field types, duplicate keys, malformed constraints, or invalid
  attachment references block publication.
- Never execute arbitrary code or expressions supplied by staff.

**Implementation note:** `document_types.published_version_id` and
`document_type_versions.document_type_id` form a circular foreign key. Use
`use_alter=True` on one side or omit the FK constraint and validate the
relationship in the service. Alembic must create the two tables in the right
order.

### 5.4 Request

```python
class DocumentRequest(Base):
    # existing columns...
    barangay_id = Column(Integer, ForeignKey("barangays.id"), nullable=False, index=True)
    document_type_version_id = Column(
        Integer, ForeignKey("document_type_versions.id"), nullable=False
    )
    form_data = Column(JSON, nullable=True)
    terms_snapshot = Column(JSON, nullable=False)
    document_type_name_snapshot = Column(String(150), nullable=True)
    requirements_complete = Column(Boolean, nullable=False, default=False)
    verification_policy_version = Column(Integer, nullable=True)
```

`terms_snapshot` preserves what the resident saw:

- document type name and description;
- schema version and exact schema;
- attachment requirement keys and labels;
- fee note and amount, if applicable;
- processing-time estimate;
- eligibility, submission, and pickup instructions;
- published version number and publication timestamp;
- submission timestamp.

Validate that the request's resident and document type both belong to the
request's barangay; reject mismatches. Do not copy unrelated profile data into
the snapshot.

### 5.5 Attachments

```python
class RequestAttachment(Base):
    # existing columns...
    requirement_key = Column(String(80), nullable=True, index=True)
```

- A file is linked to exactly one request and, when applicable, one requirement
  slot.
- Validate slot existence, accepted type, and size against the request's
  `terms_snapshot`, not the current live schema.
- Files live in private storage; metadata lives in PostgreSQL.

Also add `barangay_id` to `notifications` and `audit_logs` (or scope them through
the owning user/request with the relationship checked on every access). Keep the
denormalized tenant key on both so a forgotten join cannot leak cross-tenant
rows.

### 5.6 Identity verification

```python
class IdentityVerification(Base):
    __tablename__ = "identity_verifications"

    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    barangay_id = Column(Integer, ForeignKey("barangays.id"), nullable=False, index=True)
    policy_version = Column(Integer, nullable=True)
    status = Column(String(30), nullable=False, default="pending_review")
    id_type = Column(String(80), nullable=True)
    id_front_path = Column(String(500), nullable=True)
    id_back_path = Column(String(500), nullable=True)
    selfie_path = Column(String(500), nullable=True)
    proof_of_residency_path = Column(String(500), nullable=True)
    id_number_hmac = Column(String(128), nullable=True, index=True)
    id_number_last4 = Column(String(4), nullable=True)
    extracted_fields = Column(JSON, nullable=True)  # OCR/prefill, untrusted
    match_score = Column(Integer, nullable=True)
    match_details = Column(JSON, nullable=True)
    reviewer_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    reviewed_at = Column(DateTime(timezone=True), nullable=True)
    decision_reason = Column(Text, nullable=True)
    submitted_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    __table_args__ = (
        Index("ix_verifications_barangay_status", "barangay_id", "status"),
    )
```

- `users.verification_status` is the fast gate; `identity_verifications` is the
  audit record.
- Store only the last four digits for staff confirmation. Do not store the full
  ID number in plain text.
- If duplicate detection is justified, use a **keyed HMAC** with a secret stored
  outside the database. Do not treat a plain SHA-256 of a predictable ID number
  as anonymization.
- Keep identity evidence in private storage, never a public static directory.

### 5.7 Reference numbers

Keep the global request id as the collision-free component and add the
barangay prefix:

```
POB9-2026-000123
```

`make_reference(barangay.reference_prefix, year, request_id)` remains unique
because `request_id` is unique. A per-tenant counter is unnecessary for v1.

---

## 6. Dynamic Document Services

### 6.1 Schema format

```json
{
  "version": 1,
  "fields": [
    {"key": "full_name", "type": "text", "label": "Full name",
     "required": true, "max_length": 120},
    {"key": "purpose", "type": "select", "label": "Purpose",
     "required": true, "options": ["Employment", "Scholarship", "Other"]},
    {"key": "purpose_other", "type": "text", "label": "Please specify",
     "required": false, "show_if": {"key": "purpose", "equals": "Other"}},
    {"key": "birthdate", "type": "date", "label": "Birthdate", "required": true}
  ],
  "attachments": [
    {"key": "valid_id", "label": "Valid government ID",
     "required": true, "max_mb": 5, "accept": ["jpg", "png", "pdf"]},
    {"key": "proof_of_residency", "label": "Proof of residency",
     "required": false, "max_mb": 5, "accept": ["jpg", "png", "pdf"]}
  ]
}
```

Supported field types: `text`, `textarea`, `number`, `date`, `select`,
`checkbox`. Attachment slots are separate structured entries.

Rules:

- `key` is unique, snake_case, and immutable after publication.
- Unknown keys in `form_data` are rejected.
- Select values must be in `options`.
- Dates normalize to ISO `YYYY-MM-DD`.
- Conditional `show_if` is optional; validate it server-side if shipped.
- No arbitrary expressions, JavaScript, or server-side code in schemas.

### 6.2 Validation

- Validate the schema on create, update, and publish.
- Published name and description are required.
- Validate submissions against the **published** schema on the server.
- Return field-level errors:

```json
{"success": false, "message": "Please complete the required fields.",
 "errors": {"purpose": "Required", "valid_id": "Attachment required"}}
```

Client-side validation is UX only. The backend is authoritative.

### 6.3 Attachments and completeness

Required files are uploaded after the request exists (current API and offline
outbox design). Do not switch to one giant multipart submission yet.

- `POST /api/requests` validates form fields and creates the request.
- Compute `requirements_complete` from the request's `terms_snapshot` and
  uploaded `requirement_key`s.
- `POST /:id/attachments` accepts `requirement_key`, validates type/size against
  the snapshot, and links the file.
- Staff cannot move `Submitted → Under Review` while required slots are missing:
  `422 requirements_incomplete`.
- `GET /api/requests/:id` returns a `requirements` array with
  `{key, label, required, fulfilled, attachment_id}`.
- Show the checklist **before submission** in the form UI, even though files
  attach after the request is created. The resident should never be surprised.

### 6.4 Admin workflow

- Edit a draft version, preview it, validate, then publish.
- Warn that edits apply to **new** requests only.
- Show version history and who published.
- Clone a document type from another barangay in the same city.
- Only `catalog.edit` may edit; only `catalog.publish` may publish.
- Audit every publication.

---

## 7. Shared Request Workflow

Keep one canonical lifecycle. Barangays may change labels and limited policy
options, not invent arbitrary statuses.

Canonical statuses:

1. `Submitted`
2. `Under Review`
3. `Needs Correction`
4. `Processing`
5. `Ready for Pickup`
6. `Completed`
7. `Rejected`
8. `Cancelled` (only if supported)

Keep the internal status key stable even when its display label changes.

### 7.1 Per-barangay configuration

`barangays.workflow_config`:

```json
{
  "status_labels": {
    "Under Review": "For Review",
    "Ready for Pickup": "Ready for Claim"
  },
  "cancellation_enabled": true,
  "disabled_transitions": [["Processing", "Ready for Pickup"]],
  "required_remarks": {
    "Needs Correction": true,
    "Rejected": true
  }
}
```

Validation before publishing configuration:

- A status cannot be disabled if any active request currently uses it.
- A transition cannot be disabled if it would strand an active request.
- Every non-terminal active status must still have a path to a valid end state
  (`Completed`, `Rejected`, or `Cancelled`).
- Existing requests are never rewritten by a config change.
- Invalid configuration returns 422 and is not saved.

Do not build a general workflow engine. A barangay that needs a genuinely new
step waits for a later `workflow_steps` design.

### 7.2 Transition authorization and audit

For every transition, validate:

- actor identity, role, permission, and barangay scope;
- current status;
- allowed transition;
- required remarks or reason;
- correction/completion conditions.

Write append-only `request_status_history` with previous status, new status,
actor, timestamp, and remarks. Reject arbitrary status values. Rejections and
correction requests require a clear reason. Completion must follow the
barangay's defined procedure, not approval alone. Ordinary users cannot edit
history; any corrective action must be admin-only and audited.

---

## 8. Identity Verification

### 8.1 Policy-driven, not universal

Identity verification is a capability, not a default. Each barangay chooses:

- `none` — no ID collection;
- `selected` — required only for specified document types;
- `all` — required before any request.

Policy fields:

```json
{
  "mode": "all",
  "required_document_type_ids": [],
  "accepted_id_types": ["PhilID", "Driver's License", "Postal ID", "Barangay ID"],
  "address_match_level": "municipality",
  "require_id_back": false,
  "require_selfie": false,
  "require_proof_of_residency": true,
  "precheck_enabled": true,
  "retention_days": 90,
  "review_permissions": ["verifications.review"],
  "policy_version": 1
}
```

**Cabadbaran pilot proposal:** `mode = all`, manual review, ID + proof of
residency, selfie off by default, address matched at municipality level unless
the ID shows a barangay. This is subject to the barangay's approved procedure
and privacy assessment. The verification screen must explain what is collected,
why it is needed, who reviews it, how long it is retained, and how to ask for
help or challenge a decision. If the barangay does not want ID collection, set
`mode = none` and defer the feature rather than collecting data "just because."

### 8.2 Account and verification states

Account creation is not blocked. A resident can sign in while verification is
pending. Verification status is separate from account status and from request
status.

| State | Meaning |
|---|---|
| `not_required` | Barangay policy does not require verification |
| `not_submitted` | Required, but no evidence submitted |
| `pending_review` | Submitted, awaiting staff review |
| `needs_resubmission` | Fixable issue (blurry, missing side, mismatch) |
| `verified` | Approved for the relevant services |
| `rejected` | Not accepted; reason recorded; appeal/resubmit allowed |
| `expired` | Only if the barangay defines an expiry policy |

Permitted transitions:

```
not_submitted -> pending_review
pending_review -> verified | needs_resubmission | rejected
needs_resubmission -> pending_review
rejected -> pending_review        (appeal / new submission)
verified -> rejected              (revocation for cause, audited)
verified -> expired               (only if policy defines expiry)
```

Do not lock or delete the entire account because an upload is unclear. Use
`needs_resubmission` unless there is a documented reason for rejection.

### 8.3 Flow

```
1. Pick an available Cabadbaran barangay (only accepting_registrations = true)
2. Enter name, birthdate, address, purok, email, password
3. Read the privacy notice; tick consent
4. Account created; verification starts as `not_submitted` (can sign in)
5. Upload evidence: ID type, front, optional back, optional selfie,
   optional proof of residency (per policy)
6. Optional pre-check computes a match score for the reviewer
7. Authorized staff review the evidence
8. Approve -> verified | Needs resubmission | Reject with reason
9. Verified resident can submit requests
```

If the barangay is not available, offer a waitlist. That is useful demand data
for the city expansion decision.

### 8.4 Matching rules

Normalize before comparing:

- uppercase, trim, collapse whitespace, strip punctuation;
- treat `DELA CRUZ` / `DE LA CRUZ` as equivalent;
- allow a missing middle name or middle initial;
- compare token sets, not raw strings.

| Check | Rule | Weight | Hard fail? |
|---|---|---|---|
| Name | Jaro-Winkler ≥ 0.90 or token-set equality | High | No |
| Birthdate | Exact | High | No |
| Address | Province + city/municipality always; barangay if present on ID | Medium | No |
| ID expiry | Not expired, if expiry is visible | High | Yes |
| Duplicate ID | HMAC not used by another account, if duplicate detection is enabled | Medium | Yes |
| Image quality | Readable, required sides present | Low | Yes if unreadable |

Decision policy for the pilot:

- **No automatic approval or rejection.** The score is shown to the reviewer.
- **Reject** only for documented hard fails: expired ID, unreadable evidence,
  duplicate ID (if enabled), or clear contradiction of name and birthdate.
- **Needs resubmission** for blurry, incomplete, or fixable mismatches.
- **Never reject on address alone.** Many IDs show only the municipality.
  Accept municipality-level match and use proof of residency for barangay-level
  confirmation.
- Record the reviewer, timestamp, reason, and policy version.

### 8.5 Evidence minimization

Collect only what the approved procedure requires:

- ID front is the default. ID back only if the selected ID type has relevant
  information on the back.
- Selfie is optional and off by default. Enable only if the barangay justifies
  the need and approves the privacy implications.
- Proof of residency is optional but recommended when the ID lacks a barangay
  address.
- ID number is optional. Collect only if needed for duplicate detection or the
  barangay's procedure.
- Do not retain evidence indefinitely because storage is available.

### 8.6 Optional OCR

OCR is a later assistive feature, not a launch dependency.

- Use it only to prefill or flag information for a human reviewer.
- Treat output as untrusted and potentially wrong.
- Show uncertainty; allow manual correction.
- Do not treat OCR or image similarity as proof that an ID is genuine.
- Do not auto-approve or auto-reject on a score during the pilot.
- Assess provider cost, data location, retention, security, and privacy before
  using an external service.
- Do not send identity documents to a third party without notice, purpose, and
  safeguards.

Implement as a provider seam like `services/notifications.py`. Default:
`manual`. Optional local Tesseract for a demo. No paid provider by default.

### 8.7 Gating

- `POST /api/requests` checks the barangay policy and the resident's status.
- If verification is required and not `verified`:
  `403 {"code": "verification_required"}`.
- If `mode = selected`, only the configured document types are gated.
- If `mode = none`, allow submission and do not collect ID evidence.
- A `not_required` status is valid only while the current policy is `none`.
  If the policy changes to `selected` or `all`, affected residents become
  `not_submitted` and are blocked from new gated submissions until verified.
- Policy changes apply to new submissions only; existing requests are not
  retroactively blocked.
- Residents can still sign in, browse the catalog, edit their profile, read
  notifications, and check verification status.
- Do not queue offline request drafts while a required verification is missing.
- `resubmit` and `cancel` on existing requests remain allowed.

---

## 9. API Changes

Exact route names should follow existing conventions. All private endpoints
authenticate and authorize on the server.

### Public

| Method | Path | Notes |
|---|---|---|
| `GET` | `/api/barangays` | Active, `accepting_registrations`; id, name, city, slug |
| `GET` | `/api/barangays/:id` | Public contact/office hours only |
| `GET` | `/api/barangays/:id/document-types` | Published catalog for that barangay |
| `POST` | `/api/barangays/:id/waitlist` | Optional; name + contact + consent |
| `POST` | `/api/auth/register` | Adds `barangay_id`, `birthdate`, `consent_version` |

### Resident

| Method | Path | Notes |
|---|---|---|
| `GET` | `/api/document-types` | Own barangay, published versions only |
| `GET` | `/api/document-types/:id` | Published schema + terms |
| `POST` | `/api/requests` | Adds `form_data`; policy-gated |
| `GET` | `/api/requests/:id` | Adds `requirements[]`, `form_data`, snapshot terms |
| `POST` | `/api/requests/:id/attachments` | Adds `requirement_key` |
| `GET` | `/api/verification/me` | Status, reason, next action, policy summary |
| `POST` | `/api/verification/submissions` | Multipart evidence |
| `POST` | `/api/verification/resubmissions` | After `needs_resubmission` or `rejected` |

### Staff / admin

| Method | Path | Notes |
|---|---|---|
| `GET` | `/api/staff/verifications?status=` | Own barangay; requires `verifications.review` |
| `PATCH` | `/api/staff/verifications/:id` | `{decision, reason}`; audited |
| `GET` | `/api/staff/verifications/:id/evidence/:slot` | Auth-only, audited |
| `GET` | `/api/admin/document-types/:id/draft` | Current draft |
| `PUT` | `/api/admin/document-types/:id/draft` | Create/update draft |
| `POST` | `/api/admin/document-types/:id/publish` | Validate, publish, retire previous |
| `GET` | `/api/admin/document-types/:id/versions` | Version history |
| `GET/PATCH` | `/api/admin/barangay` | Branding, policy, workflow |
| `GET/PATCH` | `/api/admin/staff/:id/permissions` | Grant/revoke permissions |

### Platform (`super_admin`)

| Method | Path | Notes |
|---|---|---|
| `POST` | `/api/platform/barangays` | Create barangay |
| `PATCH` | `/api/platform/barangays/:id` | Activate/disable, set prefix |
| `POST` | `/api/platform/barangays/:id/admin` | Provision first admin |

Error codes: `verification_required`, `requirements_incomplete`,
`invalid_transition`, `schema_invalid`, `permission_denied`. Cross-tenant
access returns 404. Add pagination, filtering, consistent JSON errors, and rate
limiting where appropriate.

---

## 10. UI Changes

### Resident

- Signup: barangay dropdown lists accepting barangays. A secondary directory
  shows the other Cabadbaran barangays as "not yet available" with a waitlist.
  Collect birthdate, purok, and consent with a readable privacy notice.
- Verification screen: state, evidence upload, policy summary, rejection or
  resubmission reason, appeal/resubmit action.
- Home: banner when verification is required and not complete.
- Request form: render fields from the published schema, show field-level
  errors, then required attachment slots and a "what is missing" checklist.
- Request detail: submitted data, requirement checklist, snapshot terms.
- Offline: cache verification status; block "New request" until required
  verification is complete.

### Staff

- Identity verification queue: entered details, evidence, optional match
  score, expiry, approve / needs resubmission / reject with reason.
- Only staff with `verifications.review` can open it; every evidence view is
  audited.
- Request detail: submitted form data and which file satisfies each requirement.
- Document type editor: draft, preview, validate, publish, version history.
- Barangay settings: branding, office hours, reference prefix, verification
  policy, workflow labels/options, with warnings for unsafe changes.
- Audit log: verification views/decisions, config publication, staff changes.

### Super admin

- Barangay list, create/disable, onboarding checklist, first-admin provisioning.
- No resident ID access by default. Cross-tenant support access must be explicit
  and audited.

### Cabadbaran-specific UI

- The public directory lists all 31 barangays, with only the pilot 3–5 open for
  registration.
- Non-pilot barangays show "Not yet available" and a waitlist.
- City/province labels use the official names: Cabadbaran City, Agusan del Norte,
  Caraga (Region XIII).
- Resident copy is plain English/Filipino; Cebuano can follow.

---

## 11. Privacy, Security, and Records

BarangayFlow may process personal and potentially sensitive personal
information. Confirm obligations with the participating barangay and a qualified
privacy adviser. This plan is not legal advice.

### 11.1 Governance before real data

- Document the purpose and lawful basis for each data category.
- Provide a privacy notice at the point of collection.
- Identify who is the personal information controller and processor in the
  actual arrangement; document responsibilities.
- Agree on access, support, incident handling, retention, deletion, and return
  of data with each barangay.
- Assess whether a data-sharing or data-processing agreement is needed.
- Collect only what is necessary.
- Provide a contact and process for privacy questions, access/correction
  requests, complaints, and verification appeals.
- Review whether identity verification is necessary and proportionate before
  enabling it for Cabadbaran.
- Consider NPC registration and a Data Protection Officer as scale justifies it.

### 11.2 Storage and access

- Store identity evidence in
  `backend/uploads/private/{barangay_id}/verifications/`, outside any static
  root.
- Serve files only through authenticated, permission-checked, audited endpoints.
- Do not rely on unguessable URLs alone.
- Enforce HTTPS and protect tokens.
- Validate file bytes, not only the declared MIME type; cap size.
- Strip EXIF metadata.
- Apply least privilege to database credentials, services, and staff accounts.
- Do not put sensitive data in logs, errors, analytics, or notifications.
- Encrypt at rest and in transit; document backup and restore.

### 11.3 Audit

Audit:

- identity evidence views and downloads;
- verification decisions and reasons;
- request decisions and status changes;
- service schema/workflow publication;
- staff/role/permission changes;
- platform-level cross-tenant actions.

Record actor, action, target, timestamp, outcome, and context. Never duplicate
ID images, full ID numbers, passwords, or tokens into audit logs. Protect logs
from alteration and restrict access.

### 11.4 Retention and deletion

Do not hardcode one universal retention period. Agree a documented schedule per
barangay for:

- verification evidence;
- request attachments and form data;
- completed/rejected/cancelled requests;
- audit records;
- backups and copies;
- deactivated accounts.

**Pilot starting proposal to confirm:** delete rejected/unused identity evidence
after 90 days; retain verification decision metadata according to the barangay's
records policy. Document how deletion propagates to backups. Do not hand-delete
rows that history or audit depend on.

### 11.5 Duplicate ID hashes

If duplicate detection is justified, use a keyed HMAC with a secret outside the
database. Do not store a plain SHA-256 of a predictable ID number. Store the
minimum data needed, and question whether duplicate detection is necessary at
all.

---

## 12. Migration and Rollout

Do not run migrations against a live or important database without reviewing
the schema, making a backup, and testing on a copy.

1. Inspect the current repository, migration history, auth model, and tests.
2. Create `barangays`; seed Cabadbaran City and all 31 barangays.
3. Add nullable `barangay_id` columns and `users.verification_status`,
   `users.permissions`, `users.consent_*`.
4. Backfill existing rows into a default barangay (for example, the first pilot
   barangay).
5. Verify every record maps correctly before adding non-null constraints.
6. Resolve the `super_admin` nullable-membership rule and add validation tests.
7. Create `document_type_versions`; backfill each existing document type and its
   `document_requirements` rows as published version 1. Move `description` into
   that version.
8. Add `document_requests.document_type_version_id`, `terms_snapshot`,
   `document_type_name_snapshot`, `requirements_complete`,
   `verification_policy_version`.
9. Add `request_attachments.requirement_key`.
10. Create `identity_verifications`; no backfill.
11. Add per-barangay unique constraints and indexes after backfill validation.
12. Add a second fictional barangay to prove tenant isolation.
13. Test rollback/recovery and document irreversible steps.
14. Only use real resident data after approvals, safeguards, and a DPA.

Compatibility: keep the existing `document_requirements` read path working
during cutover, translating it into the version schema. Do not delete the old
table until the new catalog, request form, and tests are live.

SQLite dev fallback may need batch-mode constraint changes; PostgreSQL remains
authoritative for production.

---

## 13. Implementation Phases

Use short increments with a testable outcome. Estimates are rough; re-estimate
after inspecting the repo. The Cabadbaran pilot may run Phase D in parallel with
B/C if verification is required at launch.

### Phase A — Multi-barangay foundation

- `barangays`, `barangay_id` columns, Cabadbaran 31-barangay seed.
- `super_admin` nullable membership rule.
- Permissions and `require_permission`.
- Scope every route, report, and audit query by tenant.
- Backfill migration and rollback test.
- Cross-tenant negative tests.

**Exit:** Barangay A cannot access Barangay B data through any tested route;
existing records survive migration; only 3–5 Cabadbaran barangays accept
registrations.

### Phase B — Dynamic document services

- Schema format and validation.
- Draft/published/retired versions.
- Server-side form and attachment validation.
- Terms snapshot at submission.
- Resident dynamic form and requirements checklist.
- Admin draft/preview/publish UI.
- Two barangays with different requirements.

**Exit:** Each barangay publishes different requirements without code changes;
invalid schemas cannot be published; old requests keep their original terms.

### Phase C — Workflow and staff configuration

- Canonical statuses and transitions.
- Per-barangay labels, cancellation flag, required remarks.
- Validation that no active request is stranded.
- Permission checks for review, decision, catalog, audit.
- Audit configuration publication.

**Exit:** Invalid or unauthorized transitions fail; config changes cannot strand
active requests; every decision is traceable.

### Phase D — Identity verification

- Confirm Cabadbaran policy and privacy notice.
- Implement states, evidence upload, restricted review, reasons, resubmission,
  appeal, and access auditing.
- Gate requests according to policy (`none`, `selected`, `all`).
- No OCR and no automatic decisions in the initial pilot.
- Define retention/deletion before collecting real evidence.

**Exit:** Verification can be required or not per policy; only authorized
reviewers access evidence; every decision is traceable and appealable.

### Phase E — Pilot validation and optional OCR

- Test two materially different barangay configurations with fictional data.
- Run tenant-isolation, permission, schema, snapshot, workflow, and privacy tests.
- Review retention, deletion, backup, and incident procedures.
- Gather resident/staff feedback.
- Consider OCR only after manual review works and a privacy/security/cost review.

**Exit:** Pilot passes documented functional, isolation, privacy, and workflow
tests; unresolved risks are recorded before expansion.

### Schedule

Roughly 4–6 weeks for Phases A–D with one developer, including tests. This is a
planning assumption, not a commitment. The Cabadbaran pilot's verification
policy, migration complexity, and team availability will change it.

---

## 14. Repository Touch Points

| Area | Files |
|---|---|
| Schema | `backend/models/__init__.py`, new `backend/migrations/versions/*` |
| Auth/tenant | `backend/routes/auth.py`, `backend/services/auth.py` |
| Barangays | new `backend/routes/barangays.py` |
| Verification | new `backend/routes/verification.py`, `backend/services/verification.py`, `backend/services/identity_match.py` |
| Catalog | `backend/routes/document_types.py`, new versioning service |
| Requests | `backend/routes/requests.py`, `backend/services/requests.py` |
| Staff/reports/admin | `backend/routes/{staff,reports,admin}.py`, new `backend/routes/platform.py` |
| Seeds/tests | `backend/seed.py`, `backend/tests/*` |
| Resident UI | `lib/screens/resident/{auth_screens,resident_home,resident_flow,resident_lists}.dart` |
| Staff UI | `lib/screens/staff/{staff_app,staff_chrome,staff_manage,staff_pages}.dart` |
| API/offline | `lib/api/{api_client,auth_session,offline_cache}.dart`, `lib/offline/*` |

---

## 15. Test Plan

### Tenant and permissions

- Resident A cannot list, view, edit, or download Resident B's records.
- Staff A cannot see Staff B's requests, residents, attachments, audit records,
  configuration, or verification queue.
- Changing an ID or `barangay_id` in a request does not bypass authorization.
- `super_admin` platform actions require the role and are audited.
- Resident/staff accounts cannot be created without a valid barangay.
- Staff without `verifications.review` cannot see identity evidence.

### Dynamic configuration

- Two barangays can publish different fields and attachments.
- Invalid/unsupported schemas cannot be published.
- Duplicate keys, bad options, and invalid attachment slots are rejected.
- Server rejects missing required fields, invalid values, unknown keys, and
  disallowed attachments.
- Updating configuration does not change existing request snapshots.
- Fees and processing estimates appear only when configured and are preserved
  as historical terms.

### Workflow

- Only allowed transitions succeed.
- Every transition has an actor and timestamp.
- Rejections/corrections have reasons.
- Resubmission returns to a valid review state.
- Configuration cannot strand active requests.
- Completion follows the documented procedure, not approval alone.

### Verification and privacy

- Policy `none`, `selected`, and `all` behave correctly.
- Unverified residents are blocked only where policy requires it.
- Only authorized staff access evidence; every view/download is audited.
- Ambiguous evidence can go to `needs_resubmission`.
- No automatic approval/rejection; OCR cannot decide.
- Rejected residents can appeal/resubmit; accounts are not deleted for unclear
  uploads.
- Retention/deletion is documented and tested before real evidence.
- Logs and notifications do not expose ID images or sensitive data.
- Duplicate detection, if enabled, uses a keyed HMAC.

### Cabadbaran seed and migration

- All 31 barangays seed with correct PSGC codes and city/province.
- Only the pilot 3–5 accept registrations.
- Existing rows backfill to the intended barangay.
- Migration up/down works on a fresh database and a populated copy.
- A second demo barangay proves isolation.

---

## 16. Risks and Mitigations

| Risk | Mitigation |
|---|---|
| Scope creep into full eKYC | Manual-first; OCR optional and off by default |
| False rejections (stale address, name variants) | Never auto-reject on address; normalized matching; appeal path |
| Fraud / stolen ID | Optional selfie, staff review, duplicate HMAC only if justified |
| Cross-tenant leak | Central tenant helper, 404 on mismatch, negative test matrix |
| ID image exposure | Private storage, permission-checked downloads, audit views |
| DPA non-compliance | Consent, notice, retention, DPA with barangay, legal review |
| Bad config strands requests | Validate reachability and active requests before publishing |
| Stale JWT barangay claim | Read tenant from the database user row |
| Requirements edited after submission | Immutable version + terms snapshot per request |
| Over-engineered workflow engine | Canonical statuses + labels/options only |
| Offline queue bypasses verification | Cache status; block drafting; server gate authoritative |
| City politics / election cycle | Written MOU early; avoid dependence on one official |
| Too many pilot barangays | Start with 3–5; expand after 90 days |
| Province-first temptation | Decline until 2–3 city references exist |

---

## 17. Open Decisions

> Status note (added with Phase D): items 2–6 are still unanswered. Phase D was
> therefore built against **mock data** with provisional seeded policies, and no
> real evidence may be collected until these are decided (§23.5).

Resolve with the project owner, adviser, and participating barangay before
implementing the relevant feature.

1. **Which 3–5 Cabadbaran barangays** are the pilot? Confirm captain/secretary
   willingness and an MOU.
2. **Cabadbaran verification policy:** `all`, `selected`, or `none`? Which
   document types are gated?
3. **Evidence set:** ID only, proof of residency, selfie? Does the barangay
   require ID back?
4. **Who reviews identity evidence:** staff, admin, or a named verification
   team? Which permissions?
5. **Address strictness:** municipality-level plus proof of residency, or
   barangay-level when the ID shows it?
6. **Retention:** how long for rejected evidence, request attachments, and
   audit records?
7. **Contracting:** city MOU, per-barangay MOA, or both? Who signs the DPA?
8. **Document services, fields, fees, and pickup rules** for each pilot barangay.
9. **Workflow options:** is cancellation supported? Which transitions are
   disabled, if any?
10. **City dashboard:** is it required for the pilot, or only after city-wide
    adoption?
11. **Language:** English/Filipino only, or Cebuano resident copy at launch?
12. **OCR:** defer until after manual review works and a privacy/cost review.

---

## 18. Out of Scope (v0.2)

- Full eKYC, liveness detection, facial recognition, ID forensics.
- PhilSys eVerify or paid KYC integration.
- Arbitrary per-barangay status machines or a BPMN engine.
- Database-per-tenant or separate deployments per barangay.
- Province-wide or region-wide rollout during the pilot.
- City/provincial dashboards, inter-LGU routing, advanced analytics.
- Billing/subscriptions, SMS/email, appointment scheduling, online payments.
- Cross-barangay resident membership.
- Real resident data before DPA sign-off and a pilot agreement.

---

## 19. Recommendation

Approve the direction in principle:

- One deployment, one database, strict server-side tenant isolation.
- Cabadbaran City as the pilot city; 3–5 barangays; 31-barangay directory with
  only the pilot open for registration.
- Versioned, configurable document services with immutable published versions
  and request snapshots.
- One canonical request lifecycle with safe, limited per-barangay configuration.
- Identity verification as a policy-driven capability; Cabadbaran proposes
  manual review before the first request.
- Explicit staff permissions and audited access to identity evidence.
- Privacy, retention, and appeal procedures before real resident data.
- Validate with at least two materially different barangay configurations before
  city-wide expansion.

Treat this as a proposal. The next engineering step is to inspect the current
repository and migration history, then implement Phase A in a small, reviewed
increment. Do not apply migrations or claim functionality exists until the
implementation and tests are complete.

---

## 20. Phase A Implementation Record

Status: implemented on branch `feature/ui-8-empty-cta`. This section records
what was actually built so Phases B–E can rely on it. It supersedes earlier
draft wording where the two disagree.

### 20.1 What exists now

- `barangays` table with `slug` / `psgc_code` uniqueness, JSON policy blobs
  (`verification_policy`, `workflow_config`), `reference_prefix`,
  `accepting_registrations`, `is_active`.
- `barangay_id` on `users` (nullable), `document_types`, `document_requests`,
  `notifications` (all NOT NULL after backfill) and `audit_logs` (nullable).
- `users.permissions` (JSON list) as an explicit override of role defaults.
- Roles `resident`, `staff`, `admin`, `super_admin`; permission keys checked by
  `require_permission(...)`.
- `services/tenancy.py`: `is_super_admin`, `user_barangay_id`, `tenant_of`,
  `tenant_query`, `tenant_visible`, `require_barangay`, `assert_user_barangay`,
  `require_permission`.
- Public `GET /api/barangays` (no auth, public fields only).
- Barangay-aware registration (`barangay_id` required) and a Flutter signup
  picker; a `super_admin` lands on an explicit platform placeholder screen.
- Seed: 31 Cabadbaran barangays, 5 accepting registrations (Poblacion 9,
  Poblacion 4, La Union, Sanghan, Bay-ang), per-barangay starter catalog.

### 20.2 Deviations from the draft plan (and why)

1. **Stack.** The backend is FastAPI throughout; the Flask references in §1.3
   are stale.
2. **Denormalized `barangay_id` on every tenant-owned row** instead of joining
   up to a parent. A forgotten join cannot leak another barangay's rows, and
   `tenant_query()` centralizes the filter.
3. **Role and barangay come from the database row, never the JWT.** A stale or
   forged `role` claim cannot widen access. `GET /api/auth/me` reports the DB
   values.
4. **Cross-tenant access is always 404, never 403**, so ids cannot be probed
   for existence. `super_admin` on a barangay route is 403 (it is a role
   mismatch, not a missing resource).
5. **`super_admin` has no barangay** and is rejected by `tenant_of`. Phase A
   ships no platform endpoints, so its server-side role is effectively "no
   barangay access yet"; the Flutter client shows a placeholder screen.
6. **Backfill tenant is `Poblacion 9`** (PSGC `160203032`, prefix `POB9`): the
   first pilot barangay, and the slug the seed uses, so seeding a migrated
   database does not create a duplicate.
7. **Reference numbers became `{PREFIX}-{YYYY}-{id:06d}`** (§5.7 allows this).
   `make_reference` derives the prefix from the request's barangay; existing
   reference numbers are never rewritten.
8. **`document_types.name` is unique per barangay**, not globally.
9. **`notifications` carries `barangay_id`** and every read filters by both
   `user_id` and tenant. Notifications stay reachable for `super_admin` because
   the route is user-scoped, not barangay-scoped; such an account owns no rows,
   so the list is empty.
10. **Permissions may be granted only if held.** `PATCH /api/admin/staff/{id}`
    rejects unknown keys (422) and any permission the actor does not itself
    hold (422). Self-editing permissions is rejected (422) to avoid lockout.
    Provisioning accepts `staff` and `admin` only — `super_admin` is not a
    barangay-provisionable role.
11. **`requests.review` vs `requests.decide`.** Seeing the queue, a resident
    record, and reports needs `requests.review`; changing a status needs
    `requests.decide`.
12. **PostgreSQL migration verified** on a disposable local cluster
    (PostgreSQL 18.6, port 55432). Run it with
    `tools/check_phase_a_postgres.py`; see §20.3 and §20.4.

### 20.3 Verification performed

- `python -m compileall -q .`
- `python -m pytest tests/ -q` — 69 tests, all passing, including
  `tests/test_tenancy.py` (cross-tenant matrix, id/body/JWT tampering, admin
  staff provisioning), `tests/test_permissions.py`,
  `tests/test_registration.py`, `tests/test_seed.py`, and
  `tests/test_migration.py` (fresh upgrade, downgrade, legacy backfill,
  re-upgrade).
- `alembic upgrade head` → `alembic downgrade -1` → `alembic upgrade head` on a
  scratch SQLite database; `python -m seed` twice with identical results
  (4 roles, 31 barangays, 5 accepting, 6 users, 15 document types).
- The same round-trip on a real PostgreSQL 18.6 scratch cluster via
  `tools/check_phase_a_postgres.py`: fresh upgrade, downgrade, legacy-row
  backfill (users, document types, requests, notifications, audit logs),
  downgrade with data, and re-upgrade. All 33 checks passed, and
  `python -m seed` was idempotent on PostgreSQL too.
  This run found two migration bugs that SQLite had hidden, now fixed:
  1. `_verify_backfill` compared tenant keys with `IS NOT`, which PostgreSQL
     rejects outside `IS [NOT] NULL/TRUE/FALSE`; replaced with a null-safe
     `COALESCE(...) <> COALESCE(...)`.
  2. `document_types.barangay_id` already had its index on PostgreSQL, so the
     unconditional `CREATE INDEX` aborted the migration; creation now checks
     `sa.inspect(conn).get_indexes(...)` first.
- `flutter analyze` (8 pre-existing info-level lints, none new) and
  `flutter test` (128 tests, all passing).

### 20.4 Known gaps at the end of Phase A

- The PostgreSQL run used a disposable local cluster, not staging. Repeat it in
  staging with a copy of real data before production.
- No platform (`super_admin`) endpoints: no city dashboard, no barangay
  onboarding, no cross-tenant reporting. That is Phase B+ / out of scope here.
- The Flutter client does not yet surface `permissions` beyond the role, does
  not let an admin edit staff permissions, and does not show the barangay name
  in the dashboards.
- The dev JWT secret is 18 bytes, which raises `InsecureKeyLengthWarning`.
  Production must set a 32+ byte secret.
- No platform (`super_admin`) endpoints: no city dashboard, no barangay
  onboarding, no cross-tenant reporting. That is Phase B+ / out of scope here.
- The Flutter client does not yet surface `permissions` beyond the role, does
  not let an admin edit staff permissions, and does not show the barangay name
  in the dashboards.
- The dev JWT secret is 18 bytes, which raises `InsecureKeyLengthWarning`.
  Production must set a 32+ byte secret.

---

## 21. Phase B Implementation Record

Status: implemented on top of Phase A. This section records what was actually
built so Phases C–E can rely on it. It supersedes earlier draft wording where
the two disagree.

### 21.1 What exists now

- `document_type_versions` table: `version_number` (unique per type), `status`
  (`draft` | `published` | `retired`), resident-facing content (`name`,
  `description`, `fee_note`, `processing_time_note`, `eligibility_note`,
  `pickup_note`, `instructions`), non-null `schema` JSON, `created_by_user_id`,
  `published_by_user_id`, `created_at`, `published_at`.
- `document_types` is now the stable, admin-facing shell: `id`, `barangay_id`,
  `name` (unique per barangay), `is_active`, `published_version_id`,
  timestamps. The content columns moved to the version rows.
- `document_requests` gained `document_type_version_id` (NOT NULL, RESTRICT),
  `document_type_name_snapshot`, `form_data` JSON, `terms_snapshot` JSON
  (NOT NULL), `requirements_complete` (NOT NULL, default false).
- `request_attachments.requirement_key` (nullable, indexed) binds a file to a
  schema slot.
- `services/catalog.py` owns the whole feature: `validate_schema`,
  `validate_form_data`, `draft_of` / `published_of`, `save_draft`,
  `publish_draft`, `build_snapshot`, `request_requirements`,
  `requirements_complete`, `refresh_requirements`, `slot_for`, `version_json`.
- Admin API (`routes/catalog_admin.py`, prefix `/api/admin/document-types`):
  `GET` list, `GET /{id}/draft`, `PUT /{id}/draft` (`catalog.edit`),
  `POST /{id}/publish` (`catalog.publish`), `GET /{id}/versions`.
- Resident API: `GET /api/document-types` and `/{id}` are published-only and
  include `schema` on the detail route; public
  `GET /api/barangays/{id}/document-types` serves the minimal published catalog
  with no auth and no draft/config leakage.
- Submission: `POST /api/requests` accepts `form_data`, validates it against the
  **published** schema, writes `form_data` + version + `terms_snapshot`, and
  returns `requirements`, `requirements_complete`, and `terms`.
  `POST /api/requests/{id}/attachments` accepts `requirement_key` and validates
  extension and size against the request's **snapshot**.
- Gate: `Submitted → Under Review` returns 422 with code
  `requirements_incomplete` while a required slot is empty. This is the only
  workflow rule Phase B adds.
- Seed: Poblacion 9 and La Union publish materially different catalogs for the
  same three service names (15 types, 15 published versions, 1 draft), so the
  "two barangays, zero code changes" criterion is demonstrated by data alone.
- Flutter: `lib/api/document_schema.dart` mirrors the schema; the resident form
  and checklist render from it; the request detail shows snapshot-labelled
  answers plus a fulfilled/missing slot list; `lib/screens/staff/staff_catalog.dart`
  and `staff_catalog_editor.dart` replace the old name/fee dialog with a
  draft → preview → publish editor gated by `catalog.edit` / `catalog.publish`.

### 21.2 Deviations from the draft plan (and why)

1. **`show_if` is rejected, not implemented.** A schema containing it fails
   validation with a clear message. Shipping a conditional that looks active but
   is ignored is worse than not shipping it; deferring keeps the format honest.
2. **`document_requests.purpose` stays required.** It is an existing NOT NULL
   column used by lists, search, and staff screens. When the published schema
   has a field keyed `purpose`, the answer fills it, so residents are asked
   once; when it does not, the v0.1 free-text field is still shown. Dropping the
   column is a later migration, not a Phase B side effect.
3. **`document_requirement` (the flat Phase A checklist) is kept but unused.**
   Nothing reads it; dropping it would have widened the migration's blast
   radius for no benefit. It should be removed once no deployed database can
   still be running Phase A code.
4. **Attachment slots inherit the global 5 MB cap.** A slot's `max_mb` can only
   tighten it (`min(slot, global)`), so a schema cannot raise the upload
   ceiling above what the server already enforces.
5. **Legacy uploads without `requirement_key` still work.** Phase A clients post
   a bare file; it is stored with a NULL slot and appears under "Other files".
   Slot validation only applies when a key is supplied, so old app builds do not
   break.
6. **`catalog.published` audit detail carries the version number** as a string
   in `details`, matching the existing free-text audit column rather than adding
   structured audit columns in this phase.
7. **Draft-only types are invisible to residents.** `GET /api/document-types`
   skips a type with no published version, so "create" is safe: an admin can
   build a catalog entry without exposing a half-finished service.
8. **The catalog screen is permission-gated, not role-gated.** The old
   `DocumentsPage` keyed off `isAdmin`; the Flutter app now asks
   `session.can('catalog.edit')` / `can('catalog.publish')`, which matches what
   the API enforces. A staff member holding `catalog.edit` sees the editor even
   though the role is not `admin`.
9. **`ApiException` now carries `errors` and `code`.** The client maps the
   envelope's field-level `errors` onto inputs (resident form) and rows (catalog
   editor) instead of showing one flat string.

### 21.3 Verification performed

- `python -m compileall -q .`
- `python -m pytest tests/ -q` — **89 tests, all passing**. New files:
  `tests/test_catalog.py` (8 tests) and `tests/test_dynamic_requests.py`
  (6 tests); `tests/test_migration.py`, `tests/test_seed.py`,
  `tests/test_models.py`, `tests/test_tenancy.py`, `tests/test_staff.py` and
  `tests/factories.py` were updated for versioned catalogs.
- `alembic upgrade head` → `alembic downgrade -1` → `alembic upgrade head` on a
  scratch SQLite database, then `python -m seed` twice with identical results
  (`roles 4, barangays 31, accepting 5, users 6, document_types 15,
  document_type_versions 16`).
- `tools/check_phase_b_postgres.py` against a disposable PostgreSQL 18.6 cluster
  (port 55433): **40 checks passed** — fresh upgrade to Phase A with legacy
  rows, upgrade to Phase B, schema/constraint/index assertions, backfill
  correctness (version 1 published, content copied, snapshot frozen, name
  snapshot set, `requirements_complete` true, snapshot tenant matches),
  downgrade with data (content restored to `document_types`), re-upgrade, and an
  idempotent seed.
- `flutter analyze` — 8 info-level lints, all pre-existing, none new.
- `flutter test` — **145 tests, all passing** (128 baseline + 17 new in
  `test/dynamic_form_test.dart`, `test/request_requirements_test.dart`,
  `test/catalog_admin_test.dart`).

### 21.4 Known gaps at the end of Phase B

- Version history is read-only in the UI: there is no "revert to v1" action. The
  data model supports it (retired rows keep their content); only a route and a
  button are missing. That belongs with the Phase C workflow work.
- A schema can be edited by one admin while another publishes. There is no
  optimistic-concurrency token, so last-write-wins inside a single draft. Adding
  a `draft_version` check is cheap but was out of scope.
- Requirement slots are checked for presence, not quality: a 1 px photo
  fulfils "Valid ID". Phase D's verification work is where that belongs.
- `requests.{purpose,request_type}` and `form_data` now overlap. A future
  migration should drop the legacy columns and derive both from `form_data`.
- The snapshot stores the full schema, so a resident's answers are interpretable
  forever — but there is no endpoint that renders a request's form as HTML/PDF
  for printing. Staff read `form_data` only through the API today.
- Slot `accept` lists are limited to `jpg/jpeg/png/pdf` because the upload
  service only understands those MIME types. Broadening either means extending
  both together.

---

## 22. Phase C Implementation Record

Status: implemented on top of Phase B. This section records what was actually
built so Phases D–E can rely on it. It supersedes earlier draft wording where
the two disagree.

### 22.1 What exists now

- `services/workflow.py` is the single authority for the lifecycle:
  `DEFAULT_CONFIG`, `load_config`, `merge_config`, `validate_config`,
  `effective_transitions`, `label_for` / `label_fallback`,
  `remarks_required`, `allowed_for`, `refusal_message`, `stranding_errors`,
  `settings_json`, `diff_summary`.
- Canonical status **keys** are unchanged (`models.STATUSES`,
  `models.VALID_TRANSITIONS`). Only display labels are configurable. Terminal
  statuses are `Completed`, `Rejected`, `Cancelled`; remarks can never be made
  optional for `Needs Correction` or `Rejected`.
- `services/requests.transition` decides every status change: `PATCH
  /api/requests/{id}/status`, `POST /{id}/resubmit`, and `POST /{id}/cancel`
  all end up there, so a disabled pair cannot be reached through a side door.
  Refusals carry `invalid_transition` (unknown or disallowed move) or
  `remarks_required`; the Phase B `requirements_incomplete` gate is preserved
  and `verification_required` stays reserved for Phase D.
- `request_json` gained `status_label` and `allowed_transitions`
  (`{status, label, requires_remarks}`); list routes resolve the tenant's
  config once per response instead of once per row. Notifications are titled
  from the configured label (`Request for review`).
- Admin API: `GET /api/admin/barangay` and `PATCH /api/admin/barangay`
  (`settings.edit`). The tenant always comes from `tenant_of(user)`; a body
  naming another barangay is 404; `super_admin` and residents are 403;
  unsupported fields are 422 rather than ignored. A successful save writes one
  append-only `workflow.published` audit row whose `details` carry a compact
  before/after diff. `verification_policy` is neither read nor returned.
- `barangays.workflow_config` stores the normalized config (all four keys).
  **No migration was added** — the JSON column already existed from Phase A.
- Seed: Poblacion 9 relabels `Under Review` → "For Review" and
  `Ready for Pickup` → "Ready for Claim" with cancellation on; La Union keeps
  canonical labels, turns cancellation **off**, and requires a remark on
  `Processing`. Both are validated with `validate_config` and
  `stranding_errors` at seed time and never overwrite an existing config.
- Flutter: `lib/api/workflow.dart` (`WorkflowConfig`, `WorkflowTransition`,
  `StatusLabels`, `statusLabelOf`, `allowsTransition`); the timeline keeps
  canonical keys for ordering/icons/states and renders configured labels;
  chips, resident filters, staff queue filters, snackbars, and the resident
  cancel/resubmit buttons all follow the payload; the staff review header
  builds its buttons from `allowed_transitions` and takes `requires_remarks`
  from the server; `StaffSettings` gained a `WorkflowSettingsSection`
  (labels, cancellation, transition grid, locked remark floors, warnings
  before saving, field errors on the offending row, read-only without
  `settings.edit`); audit rows print friendly action names.

### 22.2 Deviations from the draft plan (and why)

1. **`PATCH /api/admin/barangay` merges, it does not replace.**
   `status_labels` and `required_remarks` merge per key; the transition list
   and the cancellation flag replace wholesale. A partial PATCH that renamed
   one status would otherwise silently reset the other seven to canonical
   labels. The settings screen always sends the complete object, so both
   readings coincide there.
2. **Cancellation is not a workflow path.** A config whose only way out of
   `Submitted` is `Cancelled` is refused: the queue could never be processed,
   only withdrawn. `Cancelled` still counts as an end state for *downstream*
   reachability checks, so a barangay may legitimately keep it as an escape.
3. **Duplicate labels are checked against the effective map**, not only the
   entries in the request. Renaming `Under Review` to "Processing" collides
   with a status the caller never mentioned; the error is attributed to the
   row the admin edited.
4. **`required_remarks` may not target `Submitted`.** No transition moves into
   it, so requiring a remark there is meaningless; sending `false` is accepted
   and ignored, which keeps a normalized config round-tripping through
   `validate_config`.
5. **Notification titles are label-driven.** `NOTIFICATION_COPY` now holds the
   explanatory sentence only; the title is built as `Request <label>` so a
   resident reading "For Review" in the timeline reads the same words in the
   alert.
6. **`SwitchListTile` is avoided inside `Panel`.** The tile paints on the
   nearest Material and Panel's decorated box hides it (the framework asserts
   on exactly that in debug), so the settings form uses plain switch rows.
7. **`ReviewHeader` is public.** It was `_ReviewHeader`; the widget test drives
   it directly instead of re-implementing the page.
8. **The reports page still prints canonical status names.** `by_status` is a
   canonical aggregate with no label map on the payload; adding one belongs
   with a reporting change, not here. See 22.4.
9. **The stale local dev database was left untouched by the implementation.**
   `backend/barangayflow_dev.db` (gitignored) sat at revision `c3f1a7b90d24`
   with Phase B tables created by `create_all` but zero version rows, so
   `python -m seed` could not run against it. That predates Phase C, so the
   upgrade/seed proofs ran on scratch databases. Rebuilt afterwards; see 22.5.

### 22.3 Verification performed

- `python -m compileall -q .`
- `python -m pytest tests/ -q` — **123 tests, all passing** (89 Phase B + 34
  new in `tests/test_workflow.py`).
- `alembic upgrade head` → `alembic downgrade -1` → `alembic upgrade head` on a
  scratch SQLite database from empty. **No Phase C migration exists**: the head
  stays `b4e7c1a90f26` (Phase B), and the cycle reverses to `c3f1a7b90d24` and
  forward again cleanly, which is the Phase B migration reversing, not a new
  one.
- `DATABASE_URL` cannot point the suite at PostgreSQL: `tests/conftest.py`
  builds a per-test SQLite database unconditionally, so the run would silently
  stay on SQLite. PostgreSQL coverage therefore comes from the dedicated check
  script below, which drives the real app against a real server.
- `python -m seed` twice on that scratch database, identical both times:
  `{roles 4, barangays 31, accepting 5, users 6, workflow_configs 2,
  document_types 15, document_type_versions 16}`.
- `tools/check_phase_c_postgres.py` against a disposable PostgreSQL 18.6
  cluster (port 55434): **21 checks passed** — migrations from empty, idempotent
  seed, both pilot configs read back from the JSON column (typed `json`), the
  stranding gate querying live rows, a published config rewriting no request,
  the transition authority honouring the stored config (`remarks_required`),
  append-only history, a label-driven notification, and La Union refusing a
  resident cancellation.
- `flutter analyze` — **12** info-level lints, not 8 as first recorded: the
  Phase B count of 8 still stood, and Phase C added two
  `use_null_aware_elements` notes in `test/workflow_config_test.dart`. No errors
  or warnings at either point. Cleared afterwards; see 22.5.
- `flutter test` — **157 tests, all passing** (145 baseline + 12 in
  `test/workflow_config_test.dart`).

### 22.4 Known gaps at the end of Phase C

- ~~**`verification_required` is reserved, not implemented.**~~ Implemented in
  Phase D; see §23.1. It sits in `create_request` and in `transition` beside
  `requirements_incomplete`, and no workflow configuration can disable it.
- The automated suite runs on SQLite only; PostgreSQL is covered by
  `tools/check_phase_c_postgres.py` rather than by the 123 tests. A regression
  that is PostgreSQL-specific (JSON operator behaviour, constraint ordering)
  would not fail `pytest`.
- The reports page prints canonical status names; a relabelled barangay sees
  its own wording in the queue and the timeline but not in the report rows.
- No configuration history beyond `workflow.published` audit rows, and no
  `workflow_config_updated_at`: "who changed what, when" is answerable from the
  audit log, "what did it look like last Tuesday" is not.
- A `super_admin` cannot see or compare two barangays' workflows; that needs
  the platform endpoints Phase A deferred.
- The two optional §21.4 items (revert to a previous document-type version,
  draft concurrency token) were **not** taken. They are independent of the
  workflow work and still open.
- ~~`backend/barangayflow_dev.db` is half-migrated~~ (see 22.2 item 9) —
  resolved after this record; see 22.5.

### 22.5 Post-record corrections

Two follow-up commits closed inaccuracies in 22.2–22.4. Everything else in
those sections was re-verified against the working tree and still holds: 123
backend tests, 157 Flutter tests, and 21 PostgreSQL checks
(`tools/check_phase_c_postgres.py`, re-run on a disposable PG 18 cluster at
port 55434) all pass.

1. **Lint count corrected — commit `3e79954`.** 22.3 claimed "8 info-level
   lints, all pre-existing, none new"; the real figure was 12, two of them from
   the new `test/workflow_config_test.dart` fixture. The fixture now uses
   null-aware map entries (`'status_label': ?label`), which keeps the semantics
   the pre-Phase-C payload case needs — both keys stay omitted when the value is
   `null`. `flutter analyze` now reports **10**, all pre-existing. `flutter test`
   re-run in full: 157 passing.
2. **Dev database rebuilt.** `backend/barangayflow_dev.db` was deleted and
   rebuilt on the Phase B head `b4e7c1a90f26` (`python -m alembic upgrade head`,
   then `python -m seed` twice). Both seed runs were identical:
   `{roles 4, barangays 31, accepting_barangays 5, users 6, workflow_configs 2,
   document_types 15, document_type_versions 16}`, matching 22.3. The file stays
   gitignored (`.gitignore:60`), so this is local demo state, not a repo change.

Combined with commit `33b2a11` (Phases B and C), the tree is clean and Phase C
is checkpointed. Phases B and C share hunks in `seed.py`,
`services/requests.py`, `routes/admin.py`, `routes/requests.py` and
`staff_manage.dart`, so they were committed together rather than as a split
whose first half would not import or pass its own tests. Phase A remains
`c838c80`.

## 23. Phase D Implementation Record

Status: implemented on SQLite and proved on PostgreSQL. Built against **mock
data** — see 23.5, which is the most important paragraph in this section.

### 23.1 What exists now

- **Schema** (migration `d7b4e2c91a38`, revises `b4e7c1a90f26`):
  `users.verification_status` / `consent_version` / `consent_at`,
  `resident_profiles.birthdate` / `purok`,
  `document_requests.verification_policy_version`, and the
  `identity_verifications` table with
  `ix_verifications_barangay_status`. The migration **refuses to guess**: it
  raises if any pre-existing account is not `not_required`, instead of
  backfilling a state nobody observed.
- `services/verification.py` is the single authority. Policy is data:
  `DEFAULT_POLICY` (mode `none`, version 1), `load_policy` (never raises;
  corrupt JSON degrades to defaults **with warnings** — failing closed would
  lock out a whole barangay), `merge_policy`, `validate_policy` (unknown keys
  are errors, foreign document-type ids are errors, `none` forces evidence
  flags off, `selected` requires at least one type), `policy_version_of`.
  The seven states and their transitions live in `ALLOWED_TRANSITIONS`; there
  is **no automatic path to `verified`** — only a human decision writes it.
- Gating: `required_for` + `gate_allows`, called from
  `services/requests.create_request` (403 `verification_required`) and from
  `transition` on `Submitted → Under Review`, beside the Phase B
  `requirements_incomplete` check. The gate is **not configurable**: a workflow
  blob containing `verification_required` is rejected as an unknown key, and a
  test proves no workflow value can disable it.
- `services/evidence.py`: private root (`Config.VERIFICATION_UPLOAD_DIR`,
  default `backend/uploads/private`), magic-byte sniffing (a PNG renamed
  `.pdf` is refused; the declared MIME type is never trusted), JPEG `APP1` and
  PNG `eXIf` metadata stripped, server-derived filenames, path-traversal guard,
  `purge()`.
- Routes: `GET /api/verification/me` (no paths, no HMAC, no evidence),
  `POST /api/verification/submissions`, `POST /api/verification/resubmissions`
  (multipart, one request per submission), and the staff side
  `GET /api/staff/verifications`, `GET /{id}`,
  `GET /{id}/evidence/{slot}` (writes `verification.evidence_viewed` **before**
  bytes leave; 404 across tenants; 410 when the file is gone), and
  `PATCH /{id}` (`approve` / `needs_resubmission` / `reject`, reason required
  for the last two, one `verification.decided` audit row, notification).
- `PATCH /api/admin/barangay` now accepts `workflow_config` and/or
  `verification_policy`. Everything is validated before anything is written;
  the server owns `policy_version` (bumps by one); each section writes its own
  audit row (`workflow.published`, `verification.policy.published`).
- **Policy changes reconcile, they do not rewrite** (§8.7):
  `reconciled_status` moves only `not_required ↔ not_submitted`;
  `apply_policy_reconciliation` runs on publish and reports the affected count
  in the audit detail. Existing requests, snapshots and already-`verified`
  accounts are untouched.
- Seed: Poblacion 9 `mode: all` (+ proof of residency, 90-day retention);
  La Union `mode: none`. Both validated at seed time with the same rules the
  API enforces and never overwritten, and seeding reconciles that barangay's
  residents so the demo app has no dead end.
- Registration and profile: optional `purok` and `birthdate` (range-checked;
  a birthdate is a matching hint, never an identifier), `consent_version`
  recorded with `consent_at`, and the starting verification state derived from
  the barangay's policy rather than a constant.
- Flutter: `lib/api/verification.dart` (parses policy, slots, status, queue),
  `VerificationScreen` (status, reason, per-slot uploads, server field errors
  under the offending slot, retention note), `VerificationBanner` on Home with
  the service-tile gate mirroring the server, a Profile entry and optional
  purok/birthdate editing, a consent checkbox plus `consent_version` at
  signup, `StaffVerificationQueuePage` (filters, detail sheet, evidence opening
  through the audited endpoint, decisions with a mandatory reason dialog), and
  `VerificationPolicySection` in Staff Settings (read-only without
  `settings.edit`, save errors on the offending field).

### 23.2 Deviations and decisions

1. **No new dependency for image handling.** Requirements has no Pillow, so
   EXIF stripping is a small hand-written JPEG `APP1` / PNG `eXIf` segment
   filter. It is deliberately conservative: anything it does not recognise is
   kept, and it never re-encodes pixels. **PDF metadata is not rewritten** —
   doing that correctly needs a parser — and this is stated in the module rather
   than silently skipped.
2. **`verifications.review` is granted to `admin` only** by the role defaults.
   Staff accounts must be granted it explicitly; the tests assert staff receive
   403 without it. This matches the plan's "who reviews" question (§17 item 4)
   being unanswered, so the safe default shipped.
3. **Precheck is stored but inert.** `precheck_enabled`, `match_score` and
   `match_details` exist so an optional matcher can land later without a
   migration, but nothing computes a score today and no decision depends on one.
4. **A resident who was `not_required` when a policy turns on is reconciled on
   first submission too**, not only at publish time. Otherwise the app shows
   "we need your ID" while the submit endpoint answers "you cannot submit yet" —
   a genuine dead end caught by the tests.
5. **`policy_version` is a monotonically increasing integer owned by the
   server**, not a client-supplied value and not a hash. Requests stamp the
   version in force at submission so a later policy change cannot rewrite
   history.

### 23.3 Verification performed

- `python -m pytest tests/ -q` → **157 passed** (32 in
  `tests/test_verification.py`, 1 new seed test, 4 new registration tests).
- `flutter test` → **168 passed** (11 in `test/verification_test.dart`);
  `flutter analyze` → 10 info-level lints, all pre-existing, none new.
- `tools/check_phase_d_postgres.py` on a disposable PostgreSQL 18 cluster
  (port 55435, `/tmp/bf_pd_pg`): **29 checks passed, 0 failed** — head, column
  types (`json`, `date`, `integer`), queue index, seed idempotency, policy
  round-trip, no guessed state, the gate refusing then opening, reconciliation
  changing accounts but not requests, private storage, mislabelled-file
  refusal, keyed hash with last-four only, and no plaintext ID-number column.
  The cluster was stopped and removed afterwards.
- Migration upgrade → downgrade → upgrade on a scratch SQLite database; dev
  database rebuilt on `d7b4e2c91a38` and seeded twice with identical output
  (`verification_policies: 2`).

### 23.4 Known gaps at the end of Phase D

- ~~**Nothing runs `purge()`.**~~ Closed by
  `tools/purge_verification_evidence.py` (see 23.6): dry run by default, one
  audit row per barangay per run, rows never deleted. It still has to be
  *scheduled* by whoever operates the deployment — the repo does not ship a
  cron entry, and no operator has been told to add one yet.
- Consent is recorded per account, but the consent text itself is not versioned
  in the repo beyond the client constant `privacy-2026-01`.
- No cross-tenant or `super_admin` view of identity submissions, consistent with
  the Phase C gap.
- The automated suite still runs on SQLite only; PostgreSQL is covered by the
  script above rather than by `pytest`.
- Evidence is served as an authenticated download; there is no in-app image
  viewer, so a reviewer opens a file to inspect it.

### 23.5 Decision log: mock data, and what that does not authorize

**Phase D is built against mock data.** The owner has not yet answered §17
items 2–6 (mode, evidence set, who reviews, address strictness, retention), so:

- the two seeded policies are **provisional demo values**, not barangay policy;
- no real identity document may be collected, uploaded or stored until those
  answers are confirmed in writing, and the retention clock starts only when a
  real policy version is published;
- the seed still fails loudly on an invalid policy and never overwrites a policy
  an admin published — building the capability changed nothing about who owns
  the decision.

Collecting real evidence requires: answered §17 items 2–6, a published policy
version, a named reviewer role, and a scheduled retention job (23.6).

### 23.6 Retention tool and the decision sheet

Two follow-ups after the main Phase D commits.

**`tools/purge_verification_evidence.py`.** The only code that deletes evidence.
Dry run by default (`--apply` to delete), retention read from each barangay's
policy, files removed and paths cleared but the row, decision, reason, reviewer
and dates kept, one `verification.evidence_purged` audit row per barangay per
run with `actor_user_id` NULL (a job, not a person). A row with no stored file is
skipped rather than counted, so a second run is a genuine no-op. It changes
directory to `backend/` before importing anything from there, because both the
default SQLite URL and the evidence folder are relative paths — otherwise the
tool would read an empty database and look for files in the wrong tree.

Tested in `backend/tests/test_evidence_retention.py` (6 tests: dry run deletes
nothing, apply keeps the decision, fresh evidence untouched, retention comes
from the policy, second run is a no-op, unreviewed evidence ages from
submission). Also run end-to-end against a throwaway copy of the dev database:
dry run reported 2 files, `--apply` deleted them, the row and its
`needs_resubmission` decision survived, and one audit row was written.

**`docs/verification-decisions-sheet.md`.** A one-page sheet for plan §17
items 2–6 (mode, evidence set, who reviews, address strictness, retention,
consent wording), each written as a question with the trade-off stated and a
blank decision line, plus a seven-step "before going live" checklist. It exists
so the provisional seeded policies can be replaced by an actual decision rather
than by a developer's guess.

## 24. Phase E Implementation Record

Phase E was validation, not features. No route, model, migration, or Flutter
screen changed. Two configured barangays were driven end to end, the §15
isolation matrix was executed, the backend suite ran on PostgreSQL, and
backup/restore plus the retention tool were rehearsed. The evidence, findings,
and verdicts are in `docs/pilot-validation-report.md`; operating procedures are
in `docs/pilot-operations.md`. This section is the short record.

### 24.1 What exists now

**`tools/pilot_walkthrough.py`.** Creates a throwaway seeded SQLite database
and drives the shipped FastAPI app through the two pilot configurations:
Poblacion 9 (`all`, proof of residency, renamed statuses, cancellation on) and
La Union (`none`, different fields/slots, cancellation off, remarks required on
Processing). 88 checks, transcript in `docs/pilot-walkthrough-transcript.txt`.
It re-implements no business rule; every answer comes from a route.

**`backend/tests/test_pilot_validation.py`.** Eight tests over the real seeded
configuration: data-only divergence, both lifecycles, mandatory remarks,
snapshot immutability across publish, evidence permission/tenant/audit/
minimisation, a PII/token/path scan of notifications, audit, errors and logs,
the public catalog's field set, and a guard that the per-phase PostgreSQL
scripts stay pinned to their own revision.

**`backend/tests/conftest.py`.** `TEST_DATABASE_URL` (deliberately not
`DATABASE_URL`) selects PostgreSQL; a throwaway schema is rebuilt per run and
truncated between tests. Unset means the unchanged SQLite path.

**`docs/pilot-operations.md`.** Retention schedule, purge scheduling and
verification, backup/restore, deletion propagation to backups, incident
runbook, and the seven-step go-live checklist.

**`docs/pilot-feedback-templates.md`.** Resident, staff, and document-type
scripts. Templates only: no feedback session has been run and no answer is
claimed.

### 24.2 Deviations and decisions

- **The suite's PostgreSQL switch is a separate variable.** Reusing
  `DATABASE_URL` would let a test run truncate a developer's database; the gap
  was real (§22.4) but the obvious fix was unsafe.
- **The walkthroughs are scripted.** Repeatable, real-app, and leaves a
  transcript. Judging whether a label confuses a person is left to the feedback
  scripts, which have not been run.
- **No Flutter test was added**, because no client code changed and the
  behaviours in scope already have tests.
- **Phase A and B PostgreSQL checks pinned their revisions.** They asserted
  their own phase while upgrading to `head`; valid when written, wrong once
  head moved to Phase D. The Phase C script marks its fixture resident
  `verified` so the Phase D identity gate does not mask what it tests. Both are
  tooling fixes with a regression test; the gate itself is untouched.
- **The purge tool stays at `tools/`** and is run from the repository root; the
  phase prompt's `cd backend` is wrong for this layout.
- **The seeded policies remain provisional.** No real policy was published and
  no real evidence was collected.

### 24.3 Verification performed

| Check | Result |
|---|---|
| Backend suite, SQLite | **171 passed** (163 before Phase E) |
| Backend suite, PostgreSQL 18.6 | **171 passed**, 0 skipped |
| Flutter suite / analyze | **168 passed** / **10 info lints, 0 errors** |
| Walkthrough | **88 checks, 0 failed** |
| PostgreSQL phase checks | **123 checks, 0 failed** (A 33, B 40, C 21, D 29) |
| Alembic round trip + seed twice | clean; identical counts |
| `alembic check` (PostgreSQL) | no new upgrade operations |
| Backup → restore | seed counts, request `POB9-2026-000001`, form data, 17-key terms snapshot, verification record, `d7b4e2c91a38` all intact |
| Purge: dry run → apply → rerun | 1 submission due; row kept with decision; one `evidence_purged` audit row; rerun 0 |

The record's 157 backend tests became 163 before Phase E (six retention-tool
tests from §23.6), then 171 with the eight new tests. No test was removed or
skipped. Head remains `d7b4e2c91a38`; no migration was edited.

### 24.4 Known gaps at the end of Phase E

Ranked, with closers, in `docs/pilot-validation-report.md` §7. The blocking
ones, all governance or operations rather than application code: unsigned §17
decisions; no scheduled/observed purge job; `VERIFICATION_HMAC_SECRET` unset;
no named reviewer holding `verifications.review`; no staging restore and an
open evidence-backup decision; weak dev JWT secret. Deferred findings include
the client-side consent constant, manual-only address matching, no evidence
viewer, no per-permission editor (granting `verifications.review` needs an API
call, not a checkbox), PostgreSQL coverage not in CI, no platform view, no
email/SMS, and a manual DSAR process. OCR is assessed and recommended against
for this pilot (report §6); no OCR code or dependency was added.

### 24.5 Go/no-go

- **Mock-data pilot: go.** Two configurations, isolation, audit, permissions,
  privacy, and PostgreSQL all passed. Fictional documents only; no real policy
  published.
- **Real identity verification: no-go today.** The application path is
  exercised; the seven go-live steps are not done. All seven, plus an agreed
  access/correction process, flip this verdict. No code change is needed for
  most of them; a consent-wording change may need a release.
- **City-wide expansion: no-go.** No 90-day pilot evidence, no measured
  metrics, two configurations rather than thirty-one, no platform oversight,
  and unsigned retention/backup numbers. Expansion follows the pilot, not this
  phase.
