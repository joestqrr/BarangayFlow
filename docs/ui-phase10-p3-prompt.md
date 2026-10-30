# UI phase 10 — the P3 cleanup pass

Paste this whole file into a new session. It is self-contained.

---

You are continuing a UI/UX bug-fix campaign in a Flutter app. Phases 1–9 are done. This
phase is the last pass: the small, low-severity items that survived earlier phases.

## Project

- Root: `C:\Users\Asus\Desktop\RADJ SCHOOL\barangay_flow` (Windows, bash shell —
  Git Bash; use forward slashes).
- One Flutter codebase, two surfaces: a resident mobile app (`lib/screens/resident/`) and
  a staff web console (`lib/screens/staff/`), plus a FastAPI backend in `backend/`.
  Audience includes elderly residents, so legibility and touch targets matter.
- Flutter 3.47.7 stable. Design tokens live in `lib/theme/app_tokens.dart` and
  `lib/theme/app_colors.dart` (`AppColors.of(context)` → light/dark palette; `AppTokens`
  → type scale, radii, shadows, easing).
- Branch that must be the starting point: `feature/ui-9-navigation-safety`. Its tip has
  four commits of finished work: `4de899f`, `000cc51`, `cc6c125`, `b205f56`.
- State: `flutter test` = **190 passing**, `flutter analyze` = **10 info-level issues**,
  all pre-existing and deliberately untouched (deprecated `scale`, `use_key_in_widget_
  constructors` in `staff_app.dart` / `staff_chrome.dart` / `common.dart` /
  `phone_shell.dart`). Create a new branch off the current tip:
  `git checkout -b feature/ui-10-touch-and-copy`.

## Hard rules

1. **Gate before every commit**: `flutter analyze` must stay at 10 infos and add nothing
   new, and `flutter test` must pass in full. Commit only after both pass. "Verified but
   not committed is not complete."
2. **One commit per group of related fixes.** Message style:
   `UI phase 10 step N: <short title>` plus a body that explains what the user used to
   experience, not what the diff does.
3. **Stop after each step.** Report what changed, how to review it, and the exact numbers
   (test count before/after, analyze count). Then wait for the user to say "proceed".
4. **Every fix needs a regression test that fails without it.** Prove it: temporarily
   revert the fix, run the new test, confirm the failure, restore the fix. Say so in the
   report, quoting the failure.
5. **UI/UX only.** No backend behaviour changes, no API contract changes, no refactors
   that aren't needed for the fix.
6. **Verify before you fix.** Each item below was found by reading code, not by running
   the app. Some may turn out to be non-issues — two already did (see "Do not chase"
   below). If an item does not hold up, say so plainly, drop it, and move on instead of
   inventing a fix for it.

## Step 1 — Contact number is stored as whatever was typed

A resident can type `abc`, `0917`, or `+63 917 555 1234` and the value is saved verbatim,
so the barangay office has no usable number to text when a document is ready.

Verified references:

- `lib/screens/resident/auth_screens.dart:457-458` — `_field(contact, 'Contact number
  (optional)', '09xx xxx xxxx', keyboard: TextInputType.phone)`. The hint promises a
  format nothing enforces.
- `lib/screens/resident/auth_screens.dart:330` — `contactNumber: contact.text.trim()`
  goes straight to the API.
- `lib/screens/resident/resident_lists.dart:2200-2201` — the profile edit dialog's contact
  field (same `TextInputType.phone`, same absence of validation). Its display counterpart
  is `_infoRow(..., 'Contact number', ...)` at `:1997`.
- Backend does not help: `backend/models/__init__.py:223` is `String(50)`,
  `backend/routes/auth.py:115` and `:238-240` only `.strip()`. So this is a client-side
  fix; do not add server rules.

What to build: one shared validator/normalizer used by both entry points, so the two
screens cannot drift. Keep the field optional. Accept `09XXXXXXXXX`, `+639XXXXXXXXX`,
`639XXXXXXXXX` and the same values with spaces or dashes, normalize to `09XXXXXXXXX`
before sending, and show an inline field error for anything else ("Use 11 digits, e.g.
0917 555 1234"). The profile dialog already has an error banner convention — reuse it.

Test: registration rejects `abc` and `0917`, accepts and normalizes `+63 917 555 1234` →
`09175551234`, and the profile dialog behaves identically. Assert the value that reaches
the fake `ApiClient`, not just the absence of an error.

## Step 2 — Tap targets under 44px, plus an audit

One verified offender:

- `lib/screens/staff/staff_pages.dart:640-650` — the staff queue's clear-search ✕ is an
  18px icon with 10px padding: a 38×38 target. It already has
  `Semantics(button: true, label: 'Clear search')`, so only the size is wrong. (The
  resident list's clear button went through `FigmaSearchField` in phase 9 and is fine.)

There are likely more. Do this as an audit, not a one-liner: write a throwaway probe test
that mounts each screen, collects the rect of every tappable (`GestureDetector`,
`InkWell`, `IconButton`, `Pressable`), and prints the ones under 44×44. Delete the probe
when done. Fix the real offenders with `constraints: BoxConstraints(minHeight: 44)` /
`minWidth: 44` (or padding), and leave controls that are already compliant alone —
`_IconBtn` in `lib/widgets/phone_shell.dart:201` is 44px and screen-reader labelled.

Test: assert the specific rects you changed are ≥44 in both axes, on the same screen and
viewport size where you measured the failure.

## Step 3 — Empty-state vocabulary

The same three situations are worded differently on different screens:

- `lib/screens/resident/resident_lists.dart:324` — filtered miss: "No requests match
  this filter."
- `lib/screens/resident/resident_lists.dart:345` — empty page: "Nothing on this page."
- `lib/screens/staff/staff_pages.dart:729` — "No requests match this filter."
- `lib/screens/staff/staff_manage.dart:181` — "No residents match this search."
- `lib/screens/staff/staff_verifications.dart:119` — "Nothing here right now."

Pick one sentence per situation (filtered miss / genuinely empty / empty page) and apply
it everywhere, resident and staff. Keep the pattern phase 9 established: a filtered miss
always offers the way out of the filter ("Clear search and filters") and never a dead end;
a genuinely empty screen offers the action that starts the task. Do not change wording
that a test asserts without updating that test deliberately, and do not make copy changes
that alter layout-critical lengths — check the shortest and longest strings at 390px and
on the staff console.

Test: one test that walks the three situations and asserts the agreed sentences plus the
presence of the recovery action on the filtered miss.

## Step 4 — Raw colours and labels outside the token system

Two cheap audits, each of which may be a "document the decision" outcome rather than a
change:

- `grep -rn "Color(0xFF" lib/screens lib/widgets --include=*.dart` → 8 hits today:
  `lib/widgets/common.dart:464` and the illustration palette in
  `lib/widgets/service_illustration.dart:55-162`. Screens must not carry raw hex — the
  established rule is an `AppColors` role for every ink/fill (phase 9 step 3 added
  `purple` for exactly this reason). Illustration art may legitimately sit outside the
  palette; if so, say that explicitly in the commit body instead of churning it.
- Icon-only tappables without an accessible name. Most are already covered
  (`phone_shell.dart:71`, the staff `PopupMenuButton` has `tooltip: 'Account'`), so scan
  for `GestureDetector`/`InkWell` wrapping a bare `Icon` with no `Semantics` label or
  `tooltip`, and fix only those.

Test: a test asserting the accessibility names you added are present
(`find.bySemanticsLabel`), and nothing for the colour item beyond analyze staying clean.

## Useful things a new session would otherwise rediscover

- Test conventions: fakes extend `ApiClient` with
  `super(baseUrl: 'http://localhost:1', tokenReader: () => 't')` and override
  `get`/`post`/`patch`. `SharedPreferences.setMockInitialValues` plus
  `AuthSession().load()` for anything needing a session. `clearApiCache()` in `setUp`.
- `Eyebrow` (`lib/widgets/common.dart:31`) renders `text.toUpperCase()`, so
  `find.text('1 unread')` fails while `find.text('1 UNREAD')` passes.
- Screens mixing in `LiveRefresh` poll on a timer. Do not `pumpAndSettle()` them; pump in
  fixed steps (`pump()`, then `pump(400ms)` twice) or you will hang.
- `Scrollable.ensureVisible` / any implicit animation only starts its ticker on the frame
  *after* the post-frame callback that creates it. One `pump(400ms)` is not enough to see
  the result; either pump several times or `pumpAndSettle` on screens without live polling.
- Long-press / drag / date-picker interactions: assert `tester.takeException()` is null
  before asserting the dialog is present, or a thrown assertion is reported as a missing
  widget and hides the real cause.

## Do not chase (already checked, not bugs)

- Dark-mode `muted` text is `Color(0xFF9BA4B4)`, **7.4:1** on dark surface — fine.
- There is no "+63" prefix widget or fixed-prefix control in the codebase; the hint text is
  the only mention of the country code. The contact-number item above is about validation,
  not about a prefix.
- The phase 9 work is complete and green: navigation/back guards, discard dialog, the
  profile dialog's `scrollable`/controller disposal, pager healing, the search ✕, the
  dark-mode verification chip, the timeline connector, mark-all failure messages, the
  stale form banner, error auto-scroll, and the date-picker range clamp. Read those diffs
  before changing nearby code so you don't undo them.

## Report format

After each step: what the user used to experience (concrete, with the measured number),
what changed and where, the proof it was broken, and the gate numbers. End with
"Proceed?" and the next step's plan. Do not batch steps to save round trips.