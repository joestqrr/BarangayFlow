# Error Message Mapping

Every validation rule and the exact message the server returns. The same
strings are used by the Flutter form, so a field error appears directly under
its own input. `{Field}` is replaced by the actual field name (for example
`First Name`, `Middle Name`, `Family Name`).

## Core fields

There is no ID Number field: real residents have no barangay number.
See `design-decisions.md` §12. Uniqueness is enforced on Username and Email.

| Field | Rule | Exact message |
|---|---|---|
| First Name | Required | First Name is required. |
| First Name | At least 2 characters | First Name must be at least 2 characters. |
| First Name | At most 22 characters | First Name must be at most 22 characters. |
| First Name | No double spaces | Double space is not allowed. |
| First Name | No digits | Numbers are not allowed in First Name. |
| First Name | No special characters | Special characters are not allowed in First Name. |
| First Name | Not all capitals | Do not use all capital letters. |
| First Name | No three identical letters in a row | Three consecutive identical letters are not allowed. |
| First Name | First letter of each word capital | First letter of your name must be capital. |
| Middle Name | Optional, but every rule applies if filled | (same messages, with “Middle Name”) |
| Family Name | Required; all name rules | (same messages, with “Family Name”) |
| Name Extension | Optional; dropdown Jr. / Sr. / Other. "Other" takes a typed suffix (I, II, III, IV, IX, X, ...) and stores it exactly as typed; it is never added to the dropdown | Name Extension must be at most 10 characters. / Name Extension may contain letters, periods and spaces only. |
| Birthdate | Required | Birthdate is required. |
| Birthdate | `YYYY-MM-DD` | Birthdate must look like YYYY-MM-DD. |
| Birthdate | Not in the future | Birthdate cannot be in the future. |
| Birthdate | Not before 1900 | Birthdate is implausibly old. |
| Birthdate | At least 18 years old | You must be at least 18 years old to register. |
| Purok / Street | Required | Purok / Street is required. |
| Purok / Street | 3–50 characters | Purok / Street must be 3 to 50 characters. |
| Purok / Street | No double spaces | Double space is not allowed. |
| Purok / Street | Letters, digits and spaces only | Purok / Street may contain letters, digits and spaces only. |
| Barangay | Required | Barangay is required. |
| Barangay | 2–50 characters | Barangay must be 2 to 50 characters. |
| Barangay | No double spaces | Double space is not allowed. |
| Barangay | Letters and spaces only | Barangay may contain letters and spaces only. |
| Barangay | Title Case | Barangay must be in Title Case. |
| Municipality / City | Required | Municipality / City is required. |
| Municipality / City | 2–50, letters/spaces, Title Case | Municipality / City must be 2 to 50 characters. / may contain letters and spaces only. / must be in Title Case. |
| Province | Required | Province is required. |
| Province | 2–50, letters/spaces, Title Case | Province must be 2 to 50 characters. / may contain letters and spaces only. / must be in Title Case. |
| Country | Required | Country is required. |
| Country | 2–50, letters/spaces, Title Case | Country must be 2 to 50 characters. / may contain letters and spaces only. / must be in Title Case. |
| ZIP Code | Required | ZIP Code is required. |
| ZIP Code | Exactly 4 digits | ZIP Code must be exactly 4 digits. |
| Email | Required | Email is required. |
| Email | No spaces | Email must not contain spaces. |
| Email | At most 100 characters | Email must be at most 100 characters. |
| Email | Valid address | Please enter a valid email address. |
| Email | Already registered | This email is already registered. |
| Username | Required | Username is required. |
| Username | Starts with a letter | Username must start with a letter. |
| Username | Letters and digits only | Username may contain letters and digits only. |
| Username | At least 6 characters | Username must be at least 6 characters. |
| Username | At most 18 characters | Username must be at most 18 characters. |
| Username | Already taken | This username is already taken. |
| Password | Required | Password is required. |
| Password | At least 10 characters | Password must be at least 10 characters. |
| Password | At most 64 characters | Password must be at most 64 characters. |
| Password | Not Weak | Password is too weak. Add uppercase, lowercase, a number and a symbol. |
| Re-enter Password | Must match | Passwords do not match. |
| Security answers | Required | Answer is required. |
| Security answers | 2–50 characters | Answer must be at least 2 characters. / Answer must be at most 50 characters. |
| Security answers | No double spaces | Double space is not allowed. |
| Security answers | Letters and spaces only | Answer may contain letters and spaces only. |
| Privacy consent | Must be ticked | You must agree to the Privacy Notice to register. |

## BarangayFlow system fields

| Field | Rule | Exact message |
|---|---|---|
| Civil Status | Required | Civil Status is required. |
| Civil Status | One of the allowed values | Please select a valid civil status. |
| Purok / Zone | Required | Purok / Zone is required. |
| Purok / Zone | One of Purok 1–7 | Please select a valid purok or zone. |
| Years of Residency | Required | Years of Residency is required. |
| Years of Residency | Whole number 0–99 | Years of residency must be a whole number from 0 to 99. |
| Government ID Type | Required | Choose the kind of government ID you will enter. |
| Government ID Type | One of the published kinds | Choose a valid kind of government ID. |
| Government ID Number | Required | *(kind)* Number is required — e.g. PhilHealth Number is required. |
| Government ID Number | Must match the selected kind | *(kind)* Number must look like *(mask)* — e.g. PhilSys Card Number must look like 0000-0000-0000-0000. |
| Contact Number | Required | Contact number is required. |
| Contact Number | 11 digits, starts with 09 | Contact number must be 11 digits and start with 09. |
| Household Size | Optional; 1–20 if filled | Household size must be a whole number from 1 to 20. |

## Log-in, OTP and password recovery

| Situation | Exact message |
|---|---|
| Wrong username or wrong password | Invalid username or password. |
| Account locked | Too many failed attempts. Try again in N seconds. |
| IP blocked | Too many failed attempts from this network. Try again later. |
| Wrong OTP | That code is not valid. Request a new one. |
| Expired OTP | That code has expired. Request a new one. |
| Three wrong OTP entries | That code was cancelled. Request a new one. |
| Resend too soon | Please wait N seconds before requesting another code. |
| Too many resends | Too many codes requested. Try again in 15 minutes. |
| Forgot Password username not registered | No account was found with that username. |
| Forgot answer/re-enter mismatch | Answers do not match. |
| Wrong security answer | Incorrect answer. |
| Change Password without a valid grant | This password reset is no longer valid. Start again. |
| Password reused | You cannot reuse a recent password. |
| Password changed | Successfully Change Password. |
| Change Password re-enter does not match | Mismatch Password |
| CAPTCHA missing or wrong | Please complete the CAPTCHA. / CAPTCHA verification failed. Please try again. |
| CSRF token missing or stale | Invalid request token. Sign in again. |
