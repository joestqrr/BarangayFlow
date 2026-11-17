# System Proposal — Appendix A

## System name

**BarangayFlow** — Barangay Document Request and Tracking System

## Who uses it

Residents of a barangay register to file clearances, residency certificates
and indigency certificates, then track every status change. Barangay staff
review and process the requests. A barangay administrator manages the catalog,
staff accounts and the security dashboard.

## What it stores

- Account data: first/middle/family name, name extension,
  birthdate and age, six address fields, email, username, hashed password,
  hashed security answers.
- System data: civil status, purok/zone, years of residency, Government ID
  Number (encrypted), contact number, household size.
- Document requests: type, form answers, attachments, status history.
- Security data: login attempts, OTPs (hashed), password history, activity log,
  security flags and server-side sessions.

## Why the accounts need protecting

The system stores identity data and legal document requests. An attacker who
takes over an account could impersonate a resident, read another person's
request history, file or cancel requests, or receive a document that is not
theirs. An attacker who reaches the administrator account could change
workflow settings and read the audit trail. The Government ID Number is
sensitive personal information under RA 10173, so it is encrypted at rest and
shown only to its owner.

## Sensitive field to encrypt (protection 13)

**Government ID Number.** The kind is chosen first (PhilSys, UMID, PhilHealth,
TIN, driver's licence, passport, senior citizen, PWD, other) and the number is
then accepted in that issuer's printed shape — the 16-digit PhilSys card number
as `0000-0000-0000-0000`, the PhilHealth 12-digit PIN as `00-000000000-0`, and
so on. It is encrypted with AES-256-GCM and a random IV. The profile keeps only
the ciphertext, the last four digits for display, and the non-sensitive kind.

## System fields

| Field | Kind | Required? | Rule | Error message |
|---|---|---|---|---|
| Civil Status | dropdown | Required | One of Single, Married, Widowed, Separated. Server checks the list. | Please select a valid civil status. |
| Purok / Zone | dropdown | Required | One of Purok 1–7. Server checks the list. | Please select a valid purok or zone. |
| Years of Residency | number | Required | Whole number 0–99. | Years of residency must be a whole number from 0 to 99. |
| Government ID Type | dropdown | Required | One of the nine kinds the server publishes. | Choose the kind of government ID you will enter. |
| Government ID Number | formatted number | Required | The selected kind's printed shape; encrypted at rest. | *(kind)* Number must look like *(that kind's mask)*. |
| Contact Number | formatted number | Required | 11 digits, starts with 09. | Contact number must be 11 digits and start with 09. |
| Household Size | number | Optional | Whole number 1–20 if filled. | Household size must be a whole number from 1 to 20. |

The four required kinds are dropdown, number, formatted number and free text
(the optional household-size number and the core free-text address fields
complete the set).
