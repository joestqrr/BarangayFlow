# BarangayFlow — Interface Design Spec (Phase 2)

**Status:** Ready-for-Figma — no Flutter UI code until Figma prototype is approved.
**Inputs:** `docs/requirements.md` (roles, workflow, transition map). MVP = single barangay, fictional data.
**Tool:** Figma (locked stack). One file, two pages: `01-Resident-Mobile` + `02-Staff-Web`.

## 1. Design tokens (use everywhere)

**Colors — blue/white, restrained:**
- Primary blue `#1565C0`, dark `#0D47A1`, light bg `#E8F0FE`, surface `#FFFFFF`, ink `#1A1A1A`, muted `#5F6368`, border `#E0E0E0`
- Status chips:
  - Blue `#E8F0FE` / text `#1565C0` — Submitted, informational
  - Orange `#FFF3E0` / text `#E65100` — Under Review, Processing
  - Orange-outline variant — Needs Correction (requires attention) + `!` icon
  - Green `#E8F5E9` / text `#2E7D32` — Ready for Pickup, Completed
  - Red `#FCE4EC` / text `#C62828` — Rejected, Cancelled
- Never use gradient, oversized hero art, or extra accent colors in MVP.

**Type / spacing / shape:**
- Font: system default (Roboto on Android / SF on iOS, Inter on web fallback). Sizes: Title 20 bold, Body 14, Caption 12 muted.
- Spacing scale 4/8/12/16/24. Card radius 12, button radius 8, chip radius 16.
- Icons: Material Icons only. Contrast must pass 4.5:1 for body text.

## 2. Resident mobile (360×800 frame, one-hand use)

Bottom nav (3 tabs max for MVP): Home, My Requests, Profile. Notifications via bell in app bar. Help via Profile → Help.

| # | Screen | Key elements | States to draw |
|---|---|---|---|
| R1 | Welcome + Login | Logo, tagline, email + password, Sign in button, Register link, error text slot | empty, invalid-credentials error, loading |
| R2 | Registration | Full name, address, contact, email, password + confirm, Create account, validation messages | empty, field errors, success → Home |
| R3 | Home Dashboard | Greeting, 3 doc-type cards (Clearance / Residency / Indigency + requirements hint), outstanding request banner if any, New Request button | no-requests, 1 outstanding |
| R4 | Document Type + Requirements | Doc name, requirements checklist, fee/TBD note, processing-time/TBD note, pickup note, Start Request button | — |
| R5 | New Document Request | Purpose field, dynamic required fields, attachment picker (type/size hint), Submit, confirm dialog | empty, missing-field errors, oversized-file error, confirm, success with reference number (e.g., `BF-2026-000123`) |
| R6 | My Requests | Search field, status filter chips, request cards (ref_no, doc type, status chip, updated date) | empty ("No requests yet"), list, filtered-empty |
| R7 | Request Details + Timeline | Header (ref_no + status chip), doc type, purpose, staff remarks card (always visible when present), vertical timeline (Submitted → Under Review → … with timestamps), correction banner + Resubmit button when Needs Correction | Submitted, Needs Correction, Ready for Pickup (pickup instructions card) |
| R8 | Notifications | List (status change, correction, ready-for-pickup), unread dot, empty state | empty, unread + read |
| R9 | Profile + Settings | Name, address, contact, Edit, Change password, Log out, Help link | view, edit with errors, logout confirm |
| R10 | Help / Support | Office hours TBD, what to bring for pickup, FAQ (4 items max), contact placeholder | — |

Navigation: R3 → R4 → R5 → success → R7. R6 → R7. Correction banner in R7 → R5 prefilled (resubmit).

## 3. Staff web dashboard (1440×900 frame, tables first)

Sidebar: Overview, Requests, Residents, Doc Types (authorized), Staff/Roles (admin), Reports, Audit Logs (authorized), Settings. Top bar: search + staff name + logout.

| # | Screen | Key elements | States to draw |
|---|---|---|---|
| S1 | Staff Login | Email + password, Sign in, error slot. No self-register link. | empty, error, loading |
| S2 | Overview | 4 count cards (New Submitted, Under Review, Processing, Ready for Pickup), outstanding table (5 rows), by-type mini list | empty queue |
| S3 | Request Management | Search, status filter, doc-type filter, paginated table (Ref No / Resident / Doc Type / Status chip / Updated / Action), row click → S4 | empty, filtered-empty, loading skeleton |
| S4 | Request Details + Review | Resident summary (permitted fields), purpose, attachments list (view link), status history timeline, action bar: Start Review / Request Correction (requires instructions) / Approve for Processing / Reject (requires reason) / Mark Ready (requires pickup instructions) / Mark Completed (confirm), remarks box | Under Review actions, Needs-Correction form, Reject confirm, Ready confirm |
| S5 | Resident Lookup | Search by name/ref, result table (name, contact, request count), row → resident's requests only | empty, no-result |
| S6 | Document Type Mgmt | Table (name, requirements count, active), New/Edit dialog (name, requirements checklist editor, fee/TBD, processing/TBD, pickup note, active toggle) | empty, editor with errors |
| S7 | Staff + Role Mgmt (admin) | Table (name, email, role, active), Invite/Deactivate, role select (Staff/Admin) | confirm deactivate |
| S8 | Reports | Period picker, cards (received, completed, rejected, outstanding), bar by status, table by doc type, avg-time note "shown only when timestamps reliable" | no-data |
| S9 | Audit Logs | Filter by actor/action/date, table (time, actor, action, request ref, remarks) | empty |
| S10 | Settings | Barangay name, office hours TBD, pickup note template | saved toast |

RBAC note on every staff frame (small footer): "Resident accounts cannot open this page — enforced by API, not just hidden nav."

## 4. Shared components to build once in Figma

Buttons (primary/disabled/loading), text fields (default/error), status chips (7 statuses + Cancelled), request card, timeline node, empty-state block, error banner, success dialog, confirm dialog, attachment row, pagination bar.

## 5. Figma build guide (student steps)

1. Create file `BarangayFlow-MVP`, pages `01-Resident-Mobile`, `02-Staff-Web`, `03-Components`.
2. Define color + text styles from §1 first — no ad-hoc hex later.
3. Draw mobile frames R1–R10 at 360×800, web frames S1–S10 at 1440×900. Name frames exactly `R1-Welcome-Login`, …, `S4-Request-Review`.
4. Prototype links: R3→R4→R5→R7, R6→R7, S2→S3→S4. Add back links + dialog overlays.
5. Add one state variant per screen listed in tables above (use Figma variants, not duplicate files).
6. Share view-only link + paste it below. Mark approval with date + approver name.

**Figma link:** n/a — prototype delivered as local web export:
`C:\Users\Asus\Downloads\Build Prototype from File` (`src/App.tsx` + `src/index.css`),
copied exactly to Flutter on 2026-10-16.
**Approved by / date:** joestqrr / 2026-10-16 (exact-copy order; purple soft-minimalist
theme `#5146D8` overrides §1 blue/white by explicit owner decision).

## 6. Phase 2 exit criteria

- [ ] Tokens §1 applied consistently; no extra colors/gradients.
- [ ] All R1–R10 + S1–S10 frames exist with states from tables.
- [ ] Clickable flow runs end-to-end in Figma (resident submit → staff review) with fictional data only.
- [ ] No Flutter/Flask UI code added in this phase.
- [ ] Link + approval filled in §5, then proceed to Phase 3.
