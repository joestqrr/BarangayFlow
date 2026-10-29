# Continuation: BarangayFlow UI/UX improvement phases (ALL 8 PHASES COMPLETE)

Project: `C:\Users\Asus\Desktop\RADJ SCHOOL\barangay_flow` — Flutter (resident mobile + staff web, one codebase) + FastAPI backend. Civic app used by barangay residents of all ages, including elderly.

This file is intentionally UNTRACKED (never committed). Update it as phases complete so any fresh session can pick up exactly where the last one stopped.

## Workflow rules (follow strictly)
- One branch per phase, branched from the previous phase branch: `feature/ui-N-<slug>`.
- STOP at the end of each phase: report what changed + how to review, and wait for the user to say "proceed".
- Verify before every commit: `flutter analyze` (must add no new issues; 7 pre-existing infos are OK) and `flutter test` (must be 90/90 pass — 89 original + the 320px long-chip regression test added with the recent-card alignment fix).
- Commit message style: `UI phase N: <title>` + bullet body.
- Commit ONLY after both checks pass. (Phase 7 lesson: "verified but not committed" is not complete.)

## Completed phases (review `git log` for full detail)
Current branch tip: `4b26f48` on `feature/ui-8-empty-cta`. Chain: main → ui-1 → ui-2 → ui-3 → ui-4 → ui-5 → ui-6 → ui-7 → ui-8.
- `1f97448` checkpoint commit of pre-existing uncommitted work (on main).
- `b8a2df5` **Phase 1 — type scale** (`feature/ui-1-typography`): AppTokens type scale — `fsEyebrow 10 / fsMeta 11 / fsSmall 12 / fsBody 13`. All 8–10px literals swept to tokens across 15 files. Home compact hero 118→126/98→108, deepest hero drops tagline, empty-state budget 104→118, recent-card status chip wrapped in Flexible (320px overflow fix).
- `1dfbcd7` **Phase 2 — weight hierarchy** (`feature/ui-2-weight-hierarchy`): small (≤13px) w800 demoted to w700 (~40 sites). w800 kept ONLY for: display titles ≥14px, reference-number values, button labels, FlowLogo wordmark, active nav states, ApiStatusChip badges.
- `8ffe98d` **Phase 3 — contrast** (`feature/ui-3-contrast`): muted → #475569, thFg → #5A6678, sidebar eyebrow + search hint + nav-inactive raw hexes fixed. All text passes WCAG AA.
- `c1330cd` **Phase 4 — touch targets** (`feature/ui-4-touch-targets`): theme button min height 42→48; `_IconBtn` 40→44 (44 not 48 — header slot has only 46px content height); resident + staff pager buttons 32→44; staff header back/bell 40→44; filter chips minHeight 44; inline text links given opaque 44px hit areas; PersonaSwitch padding 9→12. `ctaH = 74.0` in resident_home left alone (CTA already a 74px target). FigmaSearchField left at 42px (text input, out of scope).
- `7a0e473` **Phase 5 — pull-to-refresh** (`feature/ui-5-pull-to-refresh`): RefreshIndicator on My Requests + staff queue; Home uses custom gesture `_PullRefresher` in resident_home.dart (~64px downward drag + haptic + floating positioned spinner) because home layout tests forbid any SingleChildScrollView. All three wired to the LOUD reload (`_reload()` / `setState(() { _future = _load(); })`), never the quiet `_refreshQuiet` poll.
- `3d0a293` **Phase 6 — screen-reader semantics** (`feature/ui-6-semantics`): `_IconBtn` gained a REQUIRED `semanticLabel` (compiler-enforced); staff header back/bell labeled (bell announces "unread"); staff sidebar + resident bottom-nav items announce as buttons with `selected`; staff pager labels (Previous/Next/Page N, disabled drops button trait); resident pager Semantics inside existing Tooltip; queue clear-search, toast dismiss, copy-reference all labeled; ApiStatusChip is one semantic unit `'Status: <name>'` via `excludeSemantics`. Both pre-existing Tooltips audited — OK.
- `9d366a0` **Phase 7 — colorblind-safe statuses** (`feature/ui-7-status-icons`): EVERY ApiStatusChip status has a distinct non-nullable icon (Submitted=send, Under Review=search, Processing=autorenew, Needs Correction=priority_high, Ready for Pickup=inventory_2, Completed=check_circle_outline, Waiting for internet=cloud_off, Not sent=error_outline, Rejected=block, Cancelled=cancel_outlined, unknown=close). `status_timeline.dart` `stageIcons` updated to match (Rejected=block, Cancelled=cancel_outlined) so chip and timeline share one vocabulary. Rejected/Cancelled were originally collapsed into `default:` sharing ✕ — caught on re-audit; they are real distinct statuses (staff transitions + queue filters). Timeline node states were already differentiated (done=check, current=stage icon+glow, blocked=stage icon, todo=circle outline) — unchanged.

## Key gotchas (re-read before editing)
- Tests locate widgets by TextStyle: `test/live_refresh_test.dart`, `test/resident_detail_test.dart`, `test/staff_parity_test.dart` use `fontSize == 12` (timeline nodes) and `fontSize == 11 + w800` (status chips). NEVER change chip (fsMeta + w800) or timeline label styles; if you must, update finders AND their doc comments.
- `test/resident_home_layout_test.dart` asserts Home never scrolls (`find.byType(SingleChildScrollView), findsNothing`) and never overflows at 390×844, 320×640, 1280×800. Fixed-height budgets live in `lib/screens/resident/resident_home.dart` `_content()` (recentMin/recentCap/heroH cascade).
- All font sizes must use AppTokens tokens, never raw numbers (headings ≥14px are the documented exception).
- Any NEW icon-only button: `_IconBtn` requires `semanticLabel`; elsewhere wrap in `Semantics(button: true, label: ...)`. Icon-only bare `GestureDetector`s are a regression.
- ApiStatusChip icon is non-nullable and every branch assigns one — keep `stageIcons` in `status_timeline.dart` in sync when adding a status.
- Loud vs quiet reload: data screens poll via `_refreshQuiet` (no spinner); user-triggered refresh must use `_reload()` / `setState(() { _future = _load(); })`.
- Home pull-to-refresh is the custom `_PullRefresher` widget — do not swap for RefreshIndicator (needs a scroll view; tests forbid it).
- PS 5.1: no `&&` chaining; `Select-String lib\**\*.dart` does NOT recurse — use `Get-ChildItem lib -Recurse -Filter *.dart | Select-String ...`.

## Remaining phases
NONE — all 8 phases complete (`4b26f48` on `feature/ui-8-empty-cta`). If a new phase is requested, branch `feature/ui-9-<slug>` from `feature/ui-8-empty-cta` and keep the same workflow rules.

### Phase 8 — Empty states + notification deep links — COMPLETE as `4b26f48`
- Shared `EmptyState` (async_widgets.dart) gained an optional `action` widget, added with the `?action` null-aware element (plain `if (x != null) x!` trips the `use_null_aware_elements` lint).
- Home "No requests yet." card: "Request your first document" FigmaTextButton opens the existing doc-picker bottom sheet (`_showDocPicker(data.types)`); `_recentList` takes an `onStartRequest` param.
- My Requests true-empty state: same CTA label, navigates Home (the doc picker lives on Home's big CTA). Filtered no-match state deliberately gets NO CTA.
- Home fixed-height budget: empty-state recentMin/recentCap 118→152 to absorb the ~44px text-button row; fit math re-checked by hand at 320×640 / 390×844 / 1280×800 (layout tests don't exercise the empty state — their fake API always returns 3 rows).
- Deep links VERIFIED, no fix needed: resident inbox `_open` (resident_lists.dart) marks read then `onNavigate('detail', requestId)`; staff inbox `_open` (staff_pages.dart) navigates `'review'` with `requestId`; both skip navigation when `request_id == null`.
- analyze: 7 pre-existing infos, none new; test: 89/89.

## Environment notes
- Windows / PowerShell. Use `[System.IO.File]::ReadAllText/WriteAllText` for sweeps (preserves encoding; Set-Content adds BOM/ANSI issues).
- `flutter test` ≈ 30s; `flutter analyze` ≈ 10s.
- README git workflow: stop at every phase, push for review.
