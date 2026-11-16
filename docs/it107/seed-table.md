# Seed Table — BarangayFlow

**Student number:** 241-00032
**D1 (second-to-last digit):** 3
**D2 (last digit):** 2

| Parameter | Formula | Mine |
|---|---|---|
| Min username length | `6 + (D1 mod 3)` | **6** |
| Max username length | `16 + (D2 mod 5)` | **18** |
| Min password length | `8 + (D2 mod 4)` | **10** |
| Max length of each name field | `20 + D2` | **22** |
| Failed log-ins before “Forgot Password?” appears | `2 + (D1 mod 2)` | **3** |
| Lockout tier 1 | `15 + D1` | **18 seconds** |
| Lockout tier 2 | `30 + (2 × D1)` | **36 seconds** |
| Lockout tier 3 | `60 + (4 × D1)` | **72 seconds** |
| OTP expiry | `3 + (D2 mod 3)` | **5 minutes** |
| Idle session timeout | `5 + (D1 mod 5)` | **8 minutes** |
| IP block threshold (10 minutes, any account) | `8 + D2` | **10 failures** |
| Auth question A | `Q[(D2 mod 8) + 1]` | **Q3** — Who was your favorite teacher in high school? |
| Auth question B | `Q[((D2 + 3) mod 8) + 1]` | **Q6** — What was the first song you learned by heart? |
| Auth question C | `Q[((D2 + 5) mod 8) + 1]` | **Q8** — What dish did you cook for the first time? |

These values live in `backend/services/it107.py` and are served to the app by
`GET /api/secure/config`, so the client and the server can never disagree.
