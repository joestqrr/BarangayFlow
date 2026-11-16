"""IT 107 — Information Assurance and Security 1.

Seed values and shared validation for the secure registration and
authentication layer. Everything here is derived from the student number
``241-00032``: D1 = 3 (second-to-last digit) and D2 = 2 (last digit).

The handout is deliberately specific about the wording of error messages, so
the strings in this module are the single source of truth for both the API and
the Flutter client. Do not paraphrase them.
"""

from __future__ import annotations

import re
from datetime import date

# ---------------------------------------------------------------------------
# Seed table (section 2.2)
# ---------------------------------------------------------------------------

D1 = 3
D2 = 2

MIN_USERNAME_LEN = 6 + (D1 % 3)          # 6
MAX_USERNAME_LEN = 16 + (D2 % 5)         # 18
MIN_PASSWORD_LEN = 8 + (D2 % 4)          # 10
MAX_PASSWORD_LEN = 64
MAX_NAME_LEN = 20 + D2                   # 22
FORGOT_LINK_AFTER = 2 + (D1 % 2)         # 3

#: (consecutive failures, lockout seconds)
LOCKOUT_TIERS = (
    (3, 15 + D1),                        # 18 seconds
    (6, 30 + (2 * D1)),                  # 36 seconds
    (9, 60 + (4 * D1)),                  # 72 seconds
)

OTP_EXPIRY_MINUTES = 3 + (D2 % 3)        # 5 minutes
IDLE_TIMEOUT_MINUTES = 5 + (D1 % 5)      # 8 minutes
IP_BLOCK_THRESHOLD = 8 + D2              # 10 failures
IP_BLOCK_WINDOW_MINUTES = 10
IP_BLOCK_DURATION_MINUTES = 10
OTP_MAX_ATTEMPTS = 3
OTP_RESEND_COOLDOWN_SECONDS = 60
OTP_RESEND_LIMIT = 3
OTP_RESEND_WINDOW_MINUTES = 15

#: Question numbers from the handout's bank (section 5).
AUTH_QUESTION_KEYS = (
    (D2 % 8) + 1,                        # Q3
    ((D2 + 3) % 8) + 1,                  # Q6
    ((D2 + 5) % 8) + 1,                  # Q8
)

QUESTION_BANK = {
    1: "What was the name of your first pet?",
    2: "Who was your best friend in elementary school?",
    3: "Who was your favorite teacher in high school?",
    4: "What is your mother's maiden first name?",
    5: "What street did you live on in Grade 1?",
    6: "What was the first song you learned by heart?",
    7: "What was the name of your elementary school?",
    8: "What dish did you cook for the first time?",
}

AUTH_QUESTIONS = tuple(
    {"key": key, "text": QUESTION_BANK[key]} for key in AUTH_QUESTION_KEYS
)

# ---------------------------------------------------------------------------
# My system fields (BarangayFlow)
# ---------------------------------------------------------------------------

CIVIL_STATUS_OPTIONS = ("Single", "Married", "Widowed", "Separated")
PUROK_OPTIONS = tuple(f"Purok {n}" for n in range(1, 8))
NAME_EXTENSION_OPTIONS = ("Jr.", "Sr.", "I", "II", "III", "IV", "IX", "X")

# ---------------------------------------------------------------------------
# Patterns
# ---------------------------------------------------------------------------

ID_NUMBER_RE = re.compile(r"^\d{4}-\d{4}$")
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
USERNAME_RE = re.compile(r"^[A-Za-z][A-Za-z0-9]*$")
THREE_IDENTICAL_RE = re.compile(r"([A-Za-z])\1{2}")
DOUBLE_SPACE_RE = re.compile(r"  ")
LETTERS_SPACES_RE = re.compile(r"^[A-Za-z ]+$")
STREET_RE = re.compile(r"^[A-Za-z0-9 ]+$")
ZIP_RE = re.compile(r"^\d{4}$")
CONTACT_RE = re.compile(r"^09\d{9}$")
GOV_ID_RE = re.compile(r"^\d{2}-\d{9}-\d{1}$")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def _text(raw) -> str:
    return "" if raw is None else str(raw).strip()


def _title_case(value: str) -> str:
    return " ".join(word[:1].upper() + word[1:].lower() for word in value.split(" "))


def _is_title_case(value: str) -> bool:
    return value == _title_case(value)


# ---------------------------------------------------------------------------
# Core validators
# ---------------------------------------------------------------------------


def validate_id_number(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "ID Number is required."
    if not ID_NUMBER_RE.fullmatch(value):
        return None, "ID Number must follow the format xxxx-xxxx."
    return value, None


def validate_name(raw, field: str, required: bool = True) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        if required:
            return None, f"{field} is required."
        return None, None

    if len(value) < 2:
        return None, f"{field} must be at least 2 characters."
    if len(value) > MAX_NAME_LEN:
        return None, f"{field} must be at most {MAX_NAME_LEN} characters."
    if DOUBLE_SPACE_RE.search(value):
        return None, "Double space is not allowed."
    if any(ch.isdigit() for ch in value):
        return None, f"Numbers are not allowed in {field}."
    if not LETTERS_SPACES_RE.fullmatch(value):
        return None, f"Special characters are not allowed in {field}."
    if value.isupper():
        return None, "Do not use all capital letters."
    if THREE_IDENTICAL_RE.search(value):
        return None, "Three consecutive identical letters are not allowed."
    if not _is_title_case(value):
        return None, "First letter of your name must be capital."
    return value, None


def validate_name_extension(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, None
    if value not in NAME_EXTENSION_OPTIONS:
        return None, "Please select a valid name extension."
    return value, None


def calculate_age(birthdate: date, today: date | None = None) -> int:
    today = today or date.today()
    return today.year - birthdate.year - (
        (today.month, today.day) < (birthdate.month, birthdate.day)
    )


def validate_birthdate(raw) -> tuple[date | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Birthdate is required."
    try:
        parsed = date.fromisoformat(value)
    except ValueError:
        return None, "Birthdate must look like YYYY-MM-DD."
    if parsed > date.today():
        return None, "Birthdate cannot be in the future."
    if parsed.year < 1900:
        return None, "Birthdate is implausibly old."
    if calculate_age(parsed) < 18:
        return None, "You must be at least 18 years old to register."
    return parsed, None


def validate_street(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Purok / Street is required."
    if not 3 <= len(value) <= 50:
        return None, "Purok / Street must be 3 to 50 characters."
    if DOUBLE_SPACE_RE.search(value):
        return None, "Double space is not allowed."
    if not STREET_RE.fullmatch(value):
        return None, "Purok / Street may contain letters, digits and spaces only."
    return value, None


def validate_place(raw, field: str) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, f"{field} is required."
    if not 2 <= len(value) <= 50:
        return None, f"{field} must be 2 to 50 characters."
    if DOUBLE_SPACE_RE.search(value):
        return None, "Double space is not allowed."
    if not LETTERS_SPACES_RE.fullmatch(value):
        return None, f"{field} may contain letters and spaces only."
    if not _is_title_case(value):
        return None, f"{field} must be in Title Case."
    return value, None


def validate_zip(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "ZIP Code is required."
    if not ZIP_RE.fullmatch(value):
        return None, "ZIP Code must be exactly 4 digits."
    return value, None


def validate_email(raw) -> tuple[str | None, str | None]:
    value = _text(raw).lower()
    if not value:
        return None, "Email is required."
    if " " in value:
        return None, "Email must not contain spaces."
    if len(value) > 100:
        return None, "Email must be at most 100 characters."
    if not EMAIL_RE.fullmatch(value):
        return None, "Please enter a valid email address."
    return value, None


def validate_username(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Username is required."
    if not value[0].isalpha():
        return None, "Username must start with a letter."
    if not USERNAME_RE.fullmatch(value):
        return None, "Username may contain letters and digits only."
    if len(value) < MIN_USERNAME_LEN:
        return None, f"Username must be at least {MIN_USERNAME_LEN} characters."
    if len(value) > MAX_USERNAME_LEN:
        return None, f"Username must be at most {MAX_USERNAME_LEN} characters."
    return value, None


def password_strength(password: str) -> str:
    """Return ``Weak``, ``Medium`` or ``Strong``.

    Weak is never accepted by registration or Change Password.
    """
    if not password or len(password) < MIN_PASSWORD_LEN:
        return "Weak"
    classes = sum(
        (
            any(ch.islower() for ch in password),
            any(ch.isupper() for ch in password),
            any(ch.isdigit() for ch in password),
            any(not ch.isalnum() for ch in password),
        )
    )
    if len(password) >= 12 and classes == 4:
        return "Strong"
    if classes >= 3:
        return "Medium"
    return "Weak"


def validate_password(raw, field: str = "Password") -> tuple[str | None, str | None]:
    value = "" if raw is None else str(raw)
    if not value:
        return None, f"{field} is required."
    if len(value) < MIN_PASSWORD_LEN:
        return None, f"{field} must be at least {MIN_PASSWORD_LEN} characters."
    if len(value) > MAX_PASSWORD_LEN:
        return None, f"{field} must be at most {MAX_PASSWORD_LEN} characters."
    if password_strength(value) == "Weak":
        return (
            None,
            f"{field} is too weak. Add uppercase, lowercase, a number and a symbol.",
        )
    return value, None


def validate_password_pair(password, re_entered) -> str | None:
    if (password or "") != (re_entered or ""):
        return "Passwords do not match."
    return None


def validate_auth_answer(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Answer is required."
    if len(value) < 2:
        return None, "Answer must be at least 2 characters."
    if len(value) > 50:
        return None, "Answer must be at most 50 characters."
    if DOUBLE_SPACE_RE.search(value):
        return None, "Double space is not allowed."
    if not LETTERS_SPACES_RE.fullmatch(value):
        return None, "Answer may contain letters and spaces only."
    return value.lower(), None


# ---------------------------------------------------------------------------
# System-field validators
# ---------------------------------------------------------------------------


def validate_civil_status(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Civil Status is required."
    if value not in CIVIL_STATUS_OPTIONS:
        return None, "Please select a valid civil status."
    return value, None


def validate_purok(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Purok / Zone is required."
    if value not in PUROK_OPTIONS:
        return None, "Please select a valid purok or zone."
    return value, None


def validate_years_of_residency(raw) -> tuple[int | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Years of Residency is required."
    try:
        number = int(value)
    except (TypeError, ValueError):
        return None, "Years of residency must be a whole number from 0 to 99."
    if not 0 <= number <= 99:
        return None, "Years of residency must be a whole number from 0 to 99."
    return number, None


def validate_government_id(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Government ID Number is required."
    if not GOV_ID_RE.fullmatch(value):
        return None, "Government ID Number must follow the format xx-xxxxxxxxx-x."
    return value, None


def validate_contact_number(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Contact number is required."
    if not CONTACT_RE.fullmatch(value):
        return None, "Contact number must be 11 digits and start with 09."
    return value, None


def validate_household_size(raw) -> tuple[int | None, str | None]:
    value = _text(raw)
    if not value:
        return None, None
    try:
        number = int(value)
    except (TypeError, ValueError):
        return None, "Household size must be a whole number from 1 to 20."
    if not 1 <= number <= 20:
        return None, "Household size must be a whole number from 1 to 20."
    return number, None


# ---------------------------------------------------------------------------
# Composite registration validation
# ---------------------------------------------------------------------------


def validate_registration(data: dict) -> tuple[dict, list[dict]]:
    """Validate every registration field.

    Returns ``(cleaned, errors)``. ``errors`` is a list of
    ``{"field", "message"}`` so the Flutter form can place each message under
    its own input instead of a single list at the top.
    """
    cleaned: dict = {}
    errors: list[dict] = []

    def check(field: str, result: tuple, target: str | None = None):
        value, error = result
        if error:
            errors.append({"field": field, "message": error})
        else:
            cleaned[target or field] = value

    check("id_number", validate_id_number(data.get("id_number")))
    check("first_name", validate_name(data.get("first_name"), "First Name"))
    check(
        "middle_name",
        validate_name(data.get("middle_name"), "Middle Name", required=False),
    )
    check("family_name", validate_name(data.get("family_name"), "Family Name"))
    check("name_extension", validate_name_extension(data.get("name_extension")))

    birthdate, birthdate_error = validate_birthdate(data.get("birthdate"))
    if birthdate_error:
        errors.append({"field": "birthdate", "message": birthdate_error})
    else:
        cleaned["birthdate"] = birthdate
        cleaned["age"] = calculate_age(birthdate)
        if cleaned["age"] < 18:
            errors.append(
                {
                    "field": "birthdate",
                    "message": "You must be at least 18 years old to register.",
                }
            )

    check("street", validate_street(data.get("street")))
    check("barangay_name", validate_place(data.get("barangay_name"), "Barangay"))
    check(
        "municipality",
        validate_place(data.get("municipality"), "Municipality / City"),
    )
    check("province", validate_place(data.get("province"), "Province"))
    check("country", validate_place(data.get("country"), "Country"))
    check("zip_code", validate_zip(data.get("zip_code")))

    check("email", validate_email(data.get("email")))
    check("username", validate_username(data.get("username")))

    password, password_error = validate_password(data.get("password"))
    if password_error:
        errors.append({"field": "password", "message": password_error})
    else:
        cleaned["password"] = password
        mismatch = validate_password_pair(
            password, data.get("re_enter_password")
        )
        if mismatch:
            errors.append({"field": "re_enter_password", "message": mismatch})

    check("civil_status", validate_civil_status(data.get("civil_status")))
    check("purok", validate_purok(data.get("purok")))
    check(
        "years_of_residency",
        validate_years_of_residency(data.get("years_of_residency")),
    )
    check("government_id", validate_government_id(data.get("government_id")))
    check("contact_number", validate_contact_number(data.get("contact_number")))
    check("household_size", validate_household_size(data.get("household_size")))

    answers = data.get("answers")
    if not isinstance(answers, dict):
        answers = {}
    cleaned_answers = {}
    for question in AUTH_QUESTIONS:
        key = str(question["key"])
        answer, answer_error = validate_auth_answer(answers.get(key))
        if answer_error:
            errors.append(
                {
                    "field": f"answers.{key}",
                    "message": f"Question {key}: {answer_error}",
                }
            )
        else:
            cleaned_answers[key] = answer
    cleaned["answers"] = cleaned_answers

    if data.get("consent") is not True:
        errors.append(
            {
                "field": "consent",
                "message": "You must agree to the Privacy Notice to register.",
            }
        )

    # Honeypot: a field real people never see. Bots fill it.
    if _text(data.get("website")):
        cleaned["honeypot"] = True

    return cleaned, errors
