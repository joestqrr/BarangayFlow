# Identity verification: decisions the barangay must make

**Status:** this sheet is unanswered. Phase D is built and tested, but it runs
on **mock data** only until these six decisions are recorded. No real identity
document may be collected before then.

Why a sheet and not a default: the software already lets a barangay choose all
of this as *data* — no code change, no app release. What it cannot do is decide
on the barangay's behalf. Whoever signs this should be the person accountable
for the data (usually the barangay captain together with the barangay's privacy
point person or counsel).

Fill in the right-hand column, or strike the whole section if the answer is "we
do not collect identity documents". One copy per barangay.

---

## 1. Who has to be verified? (`mode`)

- `none` — nobody. Residents file requests as they do today. Nothing below
  applies, and the rest of this sheet can be ignored.
- `all` — everyone who registers.
- `selected` — only residents asking for the document types you name here:
  ______________________________

**Why it matters:** this is the setting residents feel most. `all` is the
simplest to explain and the hardest to staff; `selected` is common for documents
that carry weight (clearances, certificates used for employment or benefits).

Mock default today: Poblacion 9 = `all`; La Union = `none`. **Provisional.**

Decision: ______________________  (chosen document types, if `selected`: ______)

---

## 2. What must a resident send? (evidence set)

The base is always **one ID front**. Tick anything else that is required:

- [ ] ID back side — matters when the ID carries information on the reverse
      (some PhilIDs and driver's licences do)
- [ ] Selfie holding the ID — harder to fake with someone else's document,
      but residents without a front camera or with poor lighting will struggle
- [ ] Proof of residency — a bill, barangay certificate, or similar; the
      strongest signal that the person actually lives here, and also the one
      residents dispute most often

**Which IDs do you accept?** List them exactly as they should read in the app:
______________________________________________

Today the app offers: PhilID, Driver's License, Postal ID, Barangay ID.
Adding or removing one is a settings change, not a release.

**Why it matters:** every extra item lowers completion and raises support work.
Ask for the smallest set that still answers "is this the person they say they
are, and do they live here?"

Decision: ______________________

---

## 3. Who reviews it?

- [ ] **Barangay staff** (`verifications.review` granted to staff accounts)
- [ ] **Admin only** (the current default)
- [ ] Someone else / a named desk: ______________________

Say how many people and who covers absences: ______________________

**Why it matters:** today only `admin` accounts hold `verifications.review`, so
staff see nothing. Granting it means adding the permission to that account's
explicit list through the API — the app's **Staff & roles** screen can only
promote someone to admin, which grants everything (the exact call is in
`docs/pilot-operations.md` §5.0). The reviewer sees identity documents, and
every view is written to the audit log under their name. Choose deliberately,
not by accident.

Decision: ______________________

---

## 4. How strict is the address match? (`address_match_level`)

- `none` — do not compare the address at all
- `municipality` — the address must be in this city/municipality
- `barangay` — the address must be in this barangay
- `purok` — the address must match down to the purok

**Why it matters:** stricter matching rejects more impostors, and also rejects
more honest residents whose IDs carry an old address. That rejection becomes
work for the reviewer, and a reason the resident has to read.

Decision: ______________________

---

## 5. How long do you keep the files? (`retention_days`)

Number of days: ______

The clock starts when staff decide (or when the resident sent it, if nobody has
decided yet). After that the files are deleted; the decision, its reason, the
reviewer and the date stay in the record.

**Why it matters:** the app enforces whatever number you set, and it can only
enforce it if something runs the retention job. See "Before going live" below.
Your privacy officer or counsel should set this number, not the vendor.

Decision: ______________________

---

## 6. What does the resident agree to? (consent text)

The current app text (shown as a checkbox at signup, version
`privacy-2026-01`):

> I agree that this barangay may keep the details I send to process my
> requests, and that my identity may be checked. I can ask for my data to be
> deleted.

- [ ] Accept as is
- [ ] Replace with barangay-approved wording:

  ____________________________________________________________
  ____________________________________________________________

Changing the wording means a new version string, so the old agreement stays
attributable to the text people actually saw.

Decision: ______________________

---

## Before going live (checklist, in order)

1. [ ] Decisions 1–6 recorded above and signed.
2. [ ] Policy published in **Settings → Identity check** (this bumps the policy
       version; requests already filed keep the version they were filed under).
3. [ ] Reviewer accounts granted `verifications.review` (decision 3).
4. [ ] Retention job scheduled and observed running once, in dry-run mode
       first: `python tools/purge_verification_evidence.py`, then `--apply`.
5. [ ] `VERIFICATION_HMAC_SECRET` set to a real secret in the environment, so
       ID numbers are stored as a keyed hash rather than last-4 only. Losing
       that secret only breaks re-matching; it never exposes anything.
6. [ ] Evidence directory backed up or explicitly excluded — decide which, and
       write down why.
7. [ ] One rehearsal with fictional documents, end to end, by the people who
       will actually review.

Until steps 1–7 are done, the system stays on mock data.