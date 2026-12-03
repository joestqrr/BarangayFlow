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
#: (consecutive failures, lockout seconds), section 8.3.
#:
#: The handout fixes the failure counts at 3 / 6 / 9 and the durations at
#: `15 + D1`, `30 + (2 * D1)` and `60 + (4 * D1)`. The handout's worked example
#: uses D1 = 4 (19 / 38 / 76 s); this student has D1 = 3, so the locks are
#: 18 / 36 / 72 seconds. Past the last row the longest lock repeats, so an
#: account is never left with no cooldown at all.
LOCKOUT_TIERS = (
    (3, 15 + D1),                        # 18 seconds
    (6, 30 + (2 * D1)),                  # 36 seconds
    (9, 60 + (4 * D1)),                  # 72 seconds
)

OTP_EXPIRY_MINUTES = 3 + (D2 % 3)        # 5 minutes

#: Failures before the first lockout. Surfaced to the client so the log-in
#: screen can show "attempt 3 of 5" instead of a bare error.
MAX_LOGIN_ATTEMPTS = LOCKOUT_TIERS[0][0]  # 5

#: Idle session timeout, in seconds. Ten seconds so the sign-out is visible
#: inside a short demo; production would raise this back to minutes.
IDLE_TIMEOUT_SECONDS = 10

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

# Every barangay is split into its own puroks, and the number differs from one
# barangay to the next. The counts below are the demo/pilot desk figures keyed
# by PSGC code, which survives a rename. A barangay outside the table falls
# back to ``DEFAULT_PUROK_COUNT`` so registration never loses the field.
PUROK_COUNTS_BY_PSGC = {
    "160203002": 7,   # Antonio Luna
    "160203005": 8,   # Bay-ang
    "160203006": 6,   # Bayabas
    "160203007": 5,   # Caasinan
    "160203009": 4,   # Cabinet
    "160203010": 6,   # Calamba
    "160203011": 7,   # Calibunan
    "160203012": 6,   # Comagascas
    "160203013": 5,   # Concepcion
    "160203014": 4,   # Del Pilar
    "160203016": 5,   # Katugasan
    "160203017": 6,   # Kauswagan
    "160203018": 12,  # La Union
    "160203019": 5,   # Mabini
    "160203021": 4,   # Poblacion 1
    "160203025": 3,   # Poblacion 2
    "160203026": 4,   # Poblacion 3
    "160203027": 5,   # Poblacion 4
    "160203028": 4,   # Poblacion 5
    "160203029": 3,   # Poblacion 6
    "160203030": 4,   # Poblacion 7
    "160203031": 3,   # Poblacion 8
    "160203032": 5,   # Poblacion 9
    "160203022": 3,   # Poblacion 10
    "160203023": 3,   # Poblacion 11
    "160203024": 4,   # Poblacion 12
    "160203033": 6,   # Puting Bato
    "160203037": 8,   # Sanghan
    "160203038": 5,   # Soriano
    "160203040": 6,   # Tolosa
    "160203041": 4,   # Mahaba
}
DEFAULT_PUROK_COUNT = 7
PUROK_OPTIONS = tuple(
    f"Purok {n}" for n in range(1, DEFAULT_PUROK_COUNT + 1)
)


def purok_count_for(psgc_code: str | None) -> int:
    """How many puroks the given barangay has."""
    return PUROK_COUNTS_BY_PSGC.get(psgc_code or "", DEFAULT_PUROK_COUNT)


def purok_options_for(psgc_code: str | None) -> tuple[str, ...]:
    """The exact purok labels a resident of that barangay may pick."""
    return tuple(f"Purok {n}" for n in range(1, purok_count_for(psgc_code) + 1))


#: Suffixes offered by name in the dropdown. "Other" is a client-side choice
#: that opens a free-text box; whatever is typed there is stored exactly as
#: typed and is never added to this list (handout 4.6). The roman numerals
#: (I, II, III, IV, IX, X) are typed through "Other" rather than listed.
NAME_EXTENSION_OPTIONS = ("Jr.", "Sr.")

#: ``users.name_extension`` is VARCHAR(10); over-long input would be truncated
#: by the database, so the validator refuses it first.
MAX_NAME_EXTENSION_LEN = 10

#: A typed suffix: letters, periods and spaces, e.g. "III", "Jr.", "IV".
NAME_EXTENSION_RE = re.compile(r"^[A-Za-z. ]{1,10}$")

# ---------------------------------------------------------------------------
# Government IDs
# ---------------------------------------------------------------------------
#
# A single barangay desk sees a handful of IDs, and each issuer prints its
# number in a different shape. One generic "xx-xxxxxxxxx-x" made every resident
# with a PhilID or a passport fail the form.
#
# ``groups`` drives the client's auto-hyphenation; ``pattern`` is what the
# server enforces. They live in one table so the two can never drift.
#   * PhilSys: the 16-digit PhilSys Card Number (PCN) printed on the card.
#     The 12-digit PSN is confidential and must never be collected.
#   * UMID: the 12-digit CRN, printed 4-7-1. Not the 10-digit SSS number.
#   * PhilHealth: the 12-digit PIN, printed 2-9-1.
#   * TIN: 9 digits; the 5-digit branch code is not part of the taxpayer's
#     own number.
#   * LTO license and passport numbers are alphanumeric, so no grouping.
#   * Senior/PWD/Other are LGU-issued with no national shape: accept the
#     printed text rather than reject a valid card.

_GOV_ID_TEXT_PATTERN = r"^[A-Za-z0-9][A-Za-z0-9\- ]{3,29}$"

GOV_ID_TYPES = (
    {
        "key": "philsys",
        "label": "PhilSys / National ID",
        "number_label": "PhilSys Card Number",
        "hint": "0000-0000-0000-0000",
        "groups": (4, 4, 4, 4),
        "pattern": r"^\d{4}-\d{4}-\d{4}-\d{4}$",
        "uppercase": False,
        "note": "The 16-digit number printed on the front of your PhilID or ePhilID.",
    },
    {
        "key": "umid",
        "label": "UMID (SSS / GSIS)",
        "number_label": "UMID CRN",
        "hint": "0000-0000000-0",
        "groups": (4, 7, 1),
        "pattern": r"^\d{4}-\d{7}-\d$",
        "uppercase": False,
        "note": "The 12-digit CRN on the card — not your 10-digit SSS number.",
    },
    {
        "key": "philhealth",
        "label": "PhilHealth ID",
        "number_label": "PhilHealth Number",
        "hint": "00-000000000-0",
        "groups": (2, 9, 1),
        "pattern": r"^\d{2}-\d{9}-\d$",
        "uppercase": False,
        "note": "The 12-digit number on your PhilHealth ID or Member Data Record.",
    },
    {
        "key": "tin",
        "label": "TIN (BIR)",
        "number_label": "TIN",
        "hint": "000-000-000",
        "groups": (3, 3, 3),
        "pattern": r"^\d{3}-\d{3}-\d{3}$",
        "uppercase": False,
        "note": "9 digits. Leave out the 5-digit branch code.",
    },
    {
        "key": "drivers_license",
        "label": "Driver's License (LTO)",
        "number_label": "Driver's License Number",
        "hint": "N01-23-456789",
        "groups": None,
        "pattern": r"^[A-Za-z0-9]{3}-\d{2}-\d{6}$",
        "uppercase": True,
        "note": "Letters and numbers, printed as three groups.",
    },
    {
        "key": "passport",
        "label": "Philippine Passport",
        "number_label": "Passport Number",
        "hint": "P1234567A",
        "groups": None,
        "pattern": r"^(?:[A-Za-z]{2}\d{7}|[A-Za-z]\d{7}[A-Za-z])$",
        "uppercase": True,
        "note": "9 characters, on the data page of your passport.",
    },
    {
        "key": "senior_citizen",
        "label": "Senior Citizen ID",
        "number_label": "Senior Citizen ID Number",
        "hint": "As printed on your OSCA ID",
        "groups": None,
        "pattern": _GOV_ID_TEXT_PATTERN,
        "uppercase": False,
        "note": "Issued by your city or municipality; copy it as printed.",
    },
    {
        "key": "pwd",
        "label": "PWD ID",
        "number_label": "PWD ID Number",
        "hint": "As printed on your PWD ID",
        "groups": None,
        "pattern": _GOV_ID_TEXT_PATTERN,
        "uppercase": False,
        "note": "Issued by your city or municipality; copy it as printed.",
    },
    {
        "key": "other",
        "label": "Other government ID",
        "number_label": "Government ID Number",
        "hint": "As printed on your ID",
        "groups": None,
        "pattern": _GOV_ID_TEXT_PATTERN,
        "uppercase": False,
        "note": "Voter's ID, postal ID, PRC ID, or any other government-issued ID.",
    },
)

GOV_ID_BY_KEY = {entry["key"]: entry for entry in GOV_ID_TYPES}

# ---------------------------------------------------------------------------
# Patterns
# ---------------------------------------------------------------------------

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
USERNAME_RE = re.compile(r"^[A-Za-z][A-Za-z0-9]*$")
THREE_IDENTICAL_RE = re.compile(r"([A-Za-z])\1{2}")
DOUBLE_SPACE_RE = re.compile(r"  ")
LETTERS_SPACES_RE = re.compile(r"^[A-Za-z ]+$")
PLACE_RE = re.compile(r"^[A-Za-z.'\- ]+$")
STREET_RE = re.compile(r"^[A-Za-z0-9 ]+$")
ZIP_RE = re.compile(r"^\d{4}$")
CONTACT_RE = re.compile(r"^09\d{9}$")

# Lowercase joining words in Philippine place names ("Agusan del Norte",
# "Sta. Maria de la Paz"). They stay lowercase inside Title Case.
TITLE_CASE_PARTICLES = {
    "de",
    "del",
    "dela",
    "las",
    "los",
    "la",
    "ng",
    "sa",
    "of",
    "the",
    "and",
}


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def _text(raw) -> str:
    return "" if raw is None else str(raw).strip()


def _is_place_title_case(value: str) -> bool:
    for index, word in enumerate(value.split(" ")):
        # Either casing of a joining word is acceptable: "Agusan del Norte"
        # and "Agusan Del Norte" are both what a desk types.
        if index > 0 and word.lower() in TITLE_CASE_PARTICLES:
            continue
        if word != word[:1].upper() + word[1:].lower():
            return False
    return True


# ---------------------------------------------------------------------------
# Core validators
# ---------------------------------------------------------------------------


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
    # The handout's rule 7 and its "juan" example both require the resident to
    # capitalise each word themselves; the server refuses and says what is
    # wrong instead of silently rewriting the name they typed.
    if any(word and not word[0].isupper() for word in value.split(" ")):
        return None, "First letter of your name must be capital."
    return value, None


def validate_name_extension(raw) -> tuple[str | None, str | None]:
    """Accept a listed suffix or one typed through "Other".

    Handout 4.6: the dropdown offers Jr., Sr. and "Other"; when "Other" is
    picked the resident types the suffix (I, II, III, IV, IX, X, ...) and it is
    saved exactly as typed. Nothing typed here is added to the dropdown list.
    """
    value = _text(raw)
    if not value:
        return None, None
    if len(value) > MAX_NAME_EXTENSION_LEN:
        return None, (
            f"Name Extension must be at most {MAX_NAME_EXTENSION_LEN} characters."
        )
    if not NAME_EXTENSION_RE.fullmatch(value):
        return None, "Name Extension may contain letters, periods and spaces only."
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
    if not PLACE_RE.fullmatch(value):
        return None, f"{field} may contain letters, spaces, hyphens and apostrophes only."
    if not _is_place_title_case(value):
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


def password_classes(password: str) -> tuple[bool, bool, bool, bool]:
    """Which character classes ``password`` contains (upper, lower, digit, symbol)."""
    return (
        any(ch.isupper() for ch in password),
        any(ch.islower() for ch in password),
        any(ch.isdigit() for ch in password),
        any(not ch.isalnum() for ch in password),
    )


def password_strength(password: str) -> str:
    """Return ``Weak``, ``Medium`` or ``Strong``.

    Weak is never accepted by registration or Change Password.

    All four character classes are required, which is what the refusal message
    has always promised ("Add uppercase, lowercase, a number and a symbol").
    The old tier accepted three of the four, so a password with no symbol was
    accepted while the message said a symbol was needed.
    """
    if not password or len(password) < MIN_PASSWORD_LEN:
        return "Weak"
    if not all(password_classes(password)):
        return "Weak"
    return "Strong" if len(password) >= 12 else "Medium"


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
    # The barangay decides the upper bound (see ``purok_options_for``); here we
    # only check the shape so a valid "Purok 12" is not rejected before the
    # tenant has been resolved.
    if purok_number(value) is None:
        return None, "Please select a valid purok or zone."
    return value, None


def purok_number(value: str) -> int | None:
    """Return N for ``Purok N`` (1–99), or None for any other text."""
    match = re.fullmatch(r"Purok (\d{1,2})", value)
    if match is None:
        return None
    number = int(match.group(1))
    return number if 1 <= number <= 99 else None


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


def validate_government_id_type(raw) -> tuple[str | None, str | None]:
    value = _text(raw)
    if not value:
        return None, "Choose the kind of government ID you will enter."
    if value not in GOV_ID_BY_KEY:
        return None, "Choose a valid kind of government ID."
    return value, None


def validate_government_id(
    raw, id_type: str | None = None
) -> tuple[str | None, str | None]:
    spec = GOV_ID_BY_KEY.get(id_type or "")
    if spec is None:
        # The type error is the actionable one; do not stack a second message
        # about the number on the same step.
        return None, None
    value = _text(raw)
    if not value:
        return None, f"{spec['number_label']} is required."
    if spec["uppercase"]:
        value = value.upper()
    if not re.fullmatch(spec["pattern"], value):
        return None, f"{spec['number_label']} must look like {spec['hint']}."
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
    id_type, id_type_error = validate_government_id_type(
        data.get("government_id_type")
    )
    if id_type_error:
        errors.append({"field": "government_id_type", "message": id_type_error})
    else:
        cleaned["government_id_type"] = id_type
        check(
            "government_id",
            validate_government_id(data.get("government_id"), id_type),
        )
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
