# Test Accounts

The admin is created by `backend/seed.py`, never through the registration form.
The two resident accounts are also seeded. All three use the same demo
security answers (`Bantay`) so the Forgot Password flow can be demonstrated.

| Role | Username | Password | Seeded email | Inbox for demo |
|---|---|---|---|---|
| Administrator | `p9admin` | `Admin123!` | `p9.admin@example.com` | **replace with your real inbox** |
| Resident 1 | `mariasantos` | `Resident123!` | `maria.santos@example.com` | **replace with your real inbox** |
| Resident 2 | `litomanalo` | `Resident123!` | `launion.resident@example.com` | **replace with your real inbox** |

Security answers for all three seeded accounts: `Bantay` for Q3, Q6 and Q8.

## Before the demo

`example.com` cannot receive mail. Set these in `.env` (the seed reads them),
using inboxes you can open:

```dotenv
DEMO_ADMIN_EMAIL=your.admin.inbox@gmail.com
DEMO_RESIDENT1_EMAIL=your.resident1.inbox@gmail.com
DEMO_RESIDENT2_EMAIL=your.resident2.inbox@gmail.com
```

Then run:

```powershell
cd backend
python -m alembic upgrade head
python -m seed
```

The seed is idempotent; running it again updates the demo accounts without
creating duplicates. If you prefer not to use real inboxes, set
`MAIL_DEV_MODE=1` and read the OTP from `backend/logs/mail.log`, but the
handout expects a real inbox on demo day, so a real address is safer.

## Two more resident accounts

Register two fresh residents through the app during the demo so the instructor
sees the registration → OTP → signed-in path with new data, not only the seed.
