# Phase 2 — Flutter secure auth UI (complete)

The resident app now uses the IT 107 `/api/secure/*` flow instead of the
legacy email + password endpoints. The original `auth_screens.dart` is kept
only because the product's older widget tests import `RegisterScreen`; it is
no longer reachable from `ResidentRoot`.

## What was added

| File | Purpose |
|---|---|
| `lib/api/secure_auth.dart` | `SecureConfig`, `AuthQuestion`, `OtpChallenge`, `ResetGrant` |
| `lib/api/api_client.dart` | `X-CSRF-Token` header, field-error list parsing, `retry_after` |
| `lib/api/auth_session.dart` | secure register/login/OTP/reset methods, persisted CSRF token, server logout |
| `lib/screens/resident/secure_auth.dart` | secure gate, login, registration, OTP, forgot/change password, privacy notice |
| `lib/screens/resident/secure_auth_widgets.dart` | label-above-field, required/optional markers, dropdowns, password meter, CAPTCHA section |
| `lib/widgets/recaptcha.dart` / `recaptcha_web.dart` / `recaptcha_stub.dart` | reCAPTCHA v2 checkbox on web; a clear non-web fallback |
| `lib/widgets/idle_guard.dart` | seeded idle timeout, 1-minute warning, stay-signed-in refresh |
| `lib/main.dart` | wraps the signed-in shell in the idle guard |
| `lib/screens/resident/resident_app.dart` | signed-out residents get `SecureAuthGate` |
| `test/secure_auth_test.dart` | login and registration screen smoke tests |

## Handout requirements covered

- **G1/G2:** every label is above its input; required fields show a red `*`;
  optional fields show red `optional`; the ID Number hint is `xxxx-xxxx`;
  each server error is under its own field.
- **F1/S3:** the full core field set plus Civil Status, Purok / Zone, Years of
  Residency, Government ID Number, Contact Number and Household Size. The
  server is still the authority; the client checks only what it can check
  locally.
- **F2:** required, unchecked-by-default privacy consent with the exact RA
  10173 sentence and a Privacy Notice screen.
- **F3:** OTP screen for registration and log-in; resend countdown; masked
  destination; 6-digit field.
- **F4:** log-in lockout countdown, disabled Sign-in and Create-one links,
  Forgot Password link after 3 local failures. The server enforces the tiers.
- **F5:** Forgot Password wizard: username + CAPTCHA → question + re-enter →
  OTP → Change Password. The Change Password step only opens with the
  single-use reset grant returned by the OTP step.
- **F6/S7:** reCAPTCHA v2 checkbox on login and on the Forgot Password start
  step. The server verifies every token. Registration does **not** use a
  CAPTCHA: it has the honeypot plus the e-mail OTP, and requiring a CAPTCHA
  there adds friction without stopping anything the OTP does not already stop
  (see `design-decisions.md`).
- **F7:** alert emails are backend behaviour; the UI never says an alert was
  sent.
- **S8:** 8-minute idle guard with a 1-minute warning; "Stay signed in"
  refreshes the server session; sign-out revokes it.
- **S9:** the login screen shows only "Invalid username or password." from the
  server; the Forgot flow always shows the same three seeded questions.

## Password strength (client definition)

- **Weak:** shorter than 10 characters, or fewer than three character classes.
- **Medium:** at least 10 characters and three of upper/lower/digit/symbol.
- **Strong:** at least 12 characters and all four classes.

The same rule is enforced on the server, so editing the client cannot submit
a Weak password.

## Verification

```
flutter analyze          10 info-level issues (all pre-existing), 0 errors
flutter test             209 passed (207 original + 2 new)
flutter build web        succeeded
```

## Known limitation at the end of Phase 2

The **staff sign-in screen** still uses the legacy `session.signIn` call.
With `IT107_ENFORCE=1` that endpoint returns 404, so staff/admin cannot sign
in until Phase 3 wires the staff screen to the secure flow and adds the
admin security dashboard. The resident flow is complete.

The reCAPTCHA checkbox is real on the Flutter **web** build. The phone build
shows a clear fallback instead of sending a fake token; the demo runs on
Chrome.
