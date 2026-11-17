# Privacy Note (RA 10173)

BarangayFlow collects personal information so a barangay can verify a
resident's identity and process document requests. This note explains what is
collected, why, how it is protected, how long it is kept, and how to contact
the barangay.

## What is collected and why

| Field | RA 10173 class | Why it is needed |
|---|---|---|
| First, middle, family name, extension | Personal information | Identifies the resident on the request and the released document. |
| Birthdate and age | Personal information | Confirms the resident is at least 18; identifies the correct person. |
| Street, Barangay, Municipality/City, Province, Country, ZIP | Personal information | Confirms residency and routes the request to the right barangay. |
| Email address | Personal information | Sends OTPs and security alerts. |
| Username | Personal information | Signs the resident in without exposing the email address. |
| Password | Sensitive personal information (credential) | Protects the account. Stored only as a salted hash. |
| Three security answers | Sensitive personal information (credential) | Recovers the account. Stored only as salted hashes, lowercased first. |
| Civil status | Personal information | Required by some barangay services and for the resident record. |
| Purok / Zone | Personal information | Locates the resident inside the barangay. |
| Years of residency | Personal information | Establishes residency eligibility. |
| Government ID type | Personal information | Says which card the number belongs to, so identity can be checked at the desk. |
| Government ID Number | **Sensitive personal information** | Verifies identity. Encrypted with AES-256-GCM; only the owner sees it. |
| Contact number | Personal information | Lets the office text the resident when a document is ready. |
| Household size | Personal information | Supports indigency and household-based services. |
| Document requests and attachments | Personal information | The service the resident asked for. |
| Login attempts, IP address, browser | Personal information | Detects and investigates attacks; keeps the account safe. |

## How it is protected

- Passwords, security answers and OTPs are stored as salted hashes, never as
  text.
- The Government ID Number is encrypted at rest with AES-256-GCM and a random
  IV. The key lives in `FIELD_ENCRYPTION_KEY` outside Git.
- Every database query uses prepared statements.
- The activity log is append-only; on PostgreSQL a trigger refuses UPDATE and
  DELETE.
- Access to the security dashboard is limited to administrators and every view
  is logged.
- Transport must be HTTPS in staging and production.

## How long it is kept

Account and request records follow the barangay's retention period. Security
logs are kept for the monitoring window and the barangay's incident-review
period. When the retention period ends, records are deleted and backups age
out on their own schedule. The seeded demo data is fictional and is deleted
after the demonstration.

## Consent

Registration is refused unless the resident ticks the unchecked consent box.
The consent version and the exact date and time are stored with the account.

## Contact

For access, correction or deletion requests, contact the barangay office where
the account was registered. The barangay is the personal information
controller for its residents' records.
