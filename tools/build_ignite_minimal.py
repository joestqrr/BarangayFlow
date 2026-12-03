"""
Minimal Ignite Venture Milestone deck, Modules 8-11 (Activities 8.1-11.4).

One idea per slide. Big type, generous white space, no dense tables.
Output overwrites barangay-flow-ignite-milestone-modules-8-11.pptx

Run from the repo root:
    python tools/build_ignite_minimal.py
"""

from pptx import Presentation
from pptx.util import Inches, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR, MSO_AUTO_SIZE
from pptx.enum.shapes import MSO_SHAPE
from pptx.oxml.ns import qn

# --------------------------------------------------------------------------
# Tokens
# --------------------------------------------------------------------------
INK    = "111827"
BODY   = "374151"
MUTED  = "6B7280"
LIGHT  = "9CA3AF"
INDIGO = "4338CA"
ORANGE = "F97316"
BORDER = "E5E7EB"
PAPER  = "F9F8F6"
WHITE  = "FFFFFF"
GREEN  = "15803D"
AMBER  = "C2410C"

SANS  = "Segoe UI"
BLACK = "Arial Black"
MONO  = "Consolas"

W, H = 13.333, 7.5
TOTAL = 12

# 12-month model: the only numbers that appear in the deck
PAID = [0, 0, 0, 2, 3, 4, 5, 6, 7, 8, 9, 10]
REV = COST = 0
QUARTERS = []
for q in range(4):
    qrev = qcost = 0
    for m in range(q * 3 + 1, q * 3 + 4):
        paid = PAID[m - 1]
        city = 2 if m >= 10 else 0
        subs = (paid - city) * 1000 + city * 1500
        new = paid - PAID[m - 2] if m > 1 else 0
        setup = 5000 * new if m >= 5 else 0
        addons = 200 * round(0.3 * paid) if m >= 6 else 0
        revenue = subs + setup + addons

        active = max(3, paid)
        cost = (500 + 175 * active + 750 + 2000
                + (20000 + 15000 if m == 1 else 0)
                + (6000 if m == 2 else 4000 if m == 8 else 0)
                + (1000 if m >= 4 else 0)
                + (500 if m >= 4 else 0)
                + (500 if m >= 5 else 0))
        qrev += revenue
        qcost += cost
        REV += revenue
        COST += cost
    QUARTERS.append((f"Q{q + 1}", qrev, qcost))

NET = REV - COST   # -12,700


def rgb(h):
    return RGBColor.from_string(h)


def shape(slide, kind, x, y, w, h, fill=None, line=None, lw=0.75, radius=None):
    s = slide.shapes.add_shape(kind, Inches(x), Inches(y), Inches(w), Inches(h))
    s.shadow.inherit = False
    style = s._element.find(qn("p:style"))
    if style is not None:
        s._element.remove(style)
    if fill is None:
        s.fill.background()
    else:
        s.fill.solid()
        s.fill.fore_color.rgb = rgb(fill)
    if line is None:
        s.line.fill.background()
    else:
        s.line.color.rgb = rgb(line)
        s.line.width = Pt(lw)
    if radius is not None and kind == MSO_SHAPE.ROUNDED_RECTANGLE:
        s.adjustments[0] = radius
    if s.has_text_frame:
        tf = s.text_frame
        tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    return s


def tb(slide, x, y, w, h, text, size=11, color=BODY, bold=False, font=SANS,
       spc=None, line=1.15, align=PP_ALIGN.LEFT, anchor=MSO_ANCHOR.TOP, italic=False):
    box = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = box.text_frame
    tf.word_wrap = True
    tf.auto_size = MSO_AUTO_SIZE.NONE
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    tf.vertical_anchor = anchor
    for i, line_text in enumerate(text.split("\n")):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align
        p.line_spacing = line
        r = p.add_run()
        r.text = line_text
        r.font.name = font
        r.font.size = Pt(size)
        r.font.bold = bold
        r.font.italic = italic
        r.font.color.rgb = rgb(color)
        if spc is not None:
            r._r.get_or_add_rPr().set("spc", str(int(spc * 100)))
    return box


def hairline(slide, x, y, w, color=BORDER, lw=0.75):
    ln = slide.shapes.add_connector(1, Inches(x), Inches(y), Inches(x + w), Inches(y))
    ln.line.color.rgb = rgb(color)
    ln.line.width = Pt(lw)
    return ln


def slide_base(prs, num, activity, headline, sub):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    # Activity marker
    shape(s, MSO_SHAPE.RECTANGLE, 0.90, 0.60, 0.09, 0.09, INDIGO)
    tb(s, 1.08, 0.555, 8.0, 0.18, f"{num}    {activity}",
       size=7.4, color=MUTED, bold=True, spc=1.1)
    tb(s, 0.88, 0.86, 11.6, 0.62, headline, size=31, color=INK, bold=True,
       font=BLACK, line=1.0)
    tb(s, 0.90, 1.55, 9.4, 0.40, sub, size=12, color=MUTED, line=1.25)
    return s


def footer(slide, page):
    tb(slide, 0.90, 7.02, 3.0, 0.16, "BarangayFlow", size=7.2, color=LIGHT)
    tb(slide, 11.30, 7.02, 1.10, 0.16, f"{page:02d} / {TOTAL}", size=7.2,
       color=LIGHT, align=PP_ALIGN.RIGHT)


def stat(slide, x, y, w, value, label, size=34, color=INK):
    tb(slide, x, y, w, 0.60, value, size=size, color=color, bold=True,
       font=BLACK, line=1.0)
    tb(slide, x, y + 0.62, w, 0.34, label, size=9.5, color=MUTED, line=1.2)


# --------------------------------------------------------------------------
# 01 — cover
# --------------------------------------------------------------------------
def cover(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    shape(s, MSO_SHAPE.RECTANGLE, 0.90, 0.75, 0.09, 0.09, INDIGO)
    tb(s, 1.08, 0.705, 8.0, 0.18, "IGNITE VENTURE MILESTONE   ·   MODULES 8–11",
       size=7.4, color=MUTED, bold=True, spc=1.2)
    tb(s, 0.90, 1.12, 4.0, 0.18, "BARANGAYFLOW", size=8.2, color=INDIGO,
       bold=True, spc=1.6)

    tb(s, 0.88, 1.45, 8.4, 1.60, "The plan,\nin brief.", size=46, color=INK,
       bold=True, font=BLACK, line=1.02)
    tb(s, 0.90, 3.15, 6.2, 0.75,
       "BarangayFlow — go-to-market, sales, money, team, and pitch readiness.",
       size=13, color=BODY, line=1.35)

    modules = [
        ("08", "Go-to-market", "3 activities"),
        ("09", "Financial management", "3 activities"),
        ("10", "Team and talent", "1 activity"),
        ("11", "Scaling and pitching", "4 activities"),
    ]
    tb(s, 8.40, 1.42, 4.0, 0.18, "ELEVEN ACTIVITIES", size=6.8, color=LIGHT,
       bold=True, spc=1.0)
    for i, (num, label, count) in enumerate(modules):
        y = 1.76 + i * 1.05
        hairline(s, 8.40, y, 4.0, BORDER)
        tb(s, 8.40, y + 0.17, 0.55, 0.22, num, size=10, color=INDIGO, bold=True, font=MONO)
        tb(s, 9.05, y + 0.16, 2.4, 0.22, label, size=11, color=INK, bold=True)
        tb(s, 11.55, y + 0.18, 0.85, 0.20, count, size=8, color=LIGHT, align=PP_ALIGN.RIGHT)

    tb(s, 0.90, 6.42, 6.0, 0.2, "One slide per activity. Planning estimates.",
       size=8, color=LIGHT)


# --------------------------------------------------------------------------
# 02 — 8.1
# --------------------------------------------------------------------------
def gtm(prs):
    s = slide_base(prs, "8.1", "BUILD YOUR GO-TO-MARKET STRATEGY",
                   "Win one city first.",
                   "Proof earns referrals; density lowers the cost of the next sale.")
    steps = [
        ("01", "Pilot proof", "90 days, real numbers"),
        ("02", "City referral", "captain to captain"),
        ("03", "Density", "five halls, one city"),
        ("04", "Lower CAC", "referral, not cold calls"),
    ]
    x0, width, gap = 0.90, 2.45, 0.62
    for i, (num, title, note) in enumerate(steps):
        x = x0 + i * (width + gap)
        hairline(s, x, 2.55, width, INK, 1.1)
        tb(s, x, 2.68, width, 0.2, num, size=8, color=ORANGE, bold=True, font=MONO)
        tb(s, x, 2.98, width, 0.3, title, size=15, color=INK, bold=True)
        tb(s, x, 3.36, width, 0.26, note, size=10.5, color=MUTED)
        if i < 3:
            tb(s, x + width + 0.10, 3.02, 0.4, 0.3, "→", size=16, color=LIGHT,
               align=PP_ALIGN.CENTER)

    hairline(s, 0.90, 4.55, 11.53, BORDER)
    facts = [
        (0.90, "BEACHHEAD", "Cabadbaran City\n31 barangays · 3–5 pilot halls", 3.3),
        (4.60, "MESSAGE", "“File once. Know where it stands.”", 3.5),
        (8.25, "MEASURE", "Pilot-to-paid conversion\ntime to first review", 3.8),
    ]
    for x, label, text, width in facts:
        tb(s, x, 4.78, width, 0.22, label, size=7.2, color=LIGHT, bold=True, spc=1.0)
        tb(s, x, 5.02, width, 0.65, text, size=12.5,
           color=INDIGO if label == "MESSAGE" else INK, line=1.35)
    footer(s, 2)


# --------------------------------------------------------------------------
# 03 — 8.2
# --------------------------------------------------------------------------
def sales(prs):
    s = slide_base(prs, "8.2", "BUILD YOUR SALES & SERVICE APPROACH",
                   "Sell to the captain. Serve the counter.",
                   "Convert the hall, then keep it.")
    tb(s, 0.90, 2.25, 3.0, 0.2, "SELL", size=7.2, color=LIGHT, bold=True, spc=1.2)
    funnel = [("31", "barangays"), ("12", "talks"), ("5", "demos"), ("3", "pilots"), ("2", "paid")]
    x0, step = 0.90, 2.28
    for i, (num, label) in enumerate(funnel):
        x = x0 + i * step
        tb(s, x, 2.50, 1.05, 0.55, num, size=27, color=INK, bold=True, font=BLACK)
        tb(s, x, 3.10, 1.05, 0.2, label, size=9, color=MUTED)
        if i < 4:
            tb(s, x + 0.98, 2.62, 0.5, 0.3, "→", size=15, color=LIGHT)

    hairline(s, 0.90, 3.78, 11.53, BORDER)

    tb(s, 0.90, 4.02, 3.0, 0.2, "SERVE", size=7.2, color=LIGHT, bold=True, spc=1.2)
    stages = [
        ("Onboard", "week 1 — catalog and training"),
        ("Adopt", "week 2–4 — shadow the queue"),
        ("Prove", "day 90 — one-page report"),
        ("Renew", "month 4 — paid and referred"),
    ]
    for i, (title, note) in enumerate(stages):
        x = 0.90 + i * 2.92
        tb(s, x, 4.28, 2.55, 0.26, title, size=13, color=INK, bold=True)
        tb(s, x, 4.62, 2.55, 0.45, note, size=10, color=MUTED, line=1.2)

    tb(s, 0.90, 5.78, 11.3, 0.3,
       "Same-day reply  ·  monthly note  ·  30-day exit, no lock-in",
       size=10.5, color=INDIGO)
    footer(s, 3)


# --------------------------------------------------------------------------
# 04 — 8.3
# --------------------------------------------------------------------------
def pitch(prs):
    s = slide_base(prs, "8.3", "BUILD YOUR SALES PITCH",
                   "Five minutes. One ask.",
                   "Their Tuesday, our proof, a free pilot.")
    beats = [
        ("0:00", "Their Tuesday", "Maria loses a day to ask if her clearance is ready."),
        ("1:30", "The demo", "File on a phone; staff move it; she sees “ready”."),
        ("3:00", "The proof", "88 checks, 378 tests, two halls from data alone."),
        ("4:00", "The ask", "90 days, one hall, two staff seats."),
    ]
    for i, (time, title, note) in enumerate(beats):
        x = 0.90 + i * 2.92
        hairline(s, x, 2.55, 2.55, INK, 1.1)
        tb(s, x, 2.68, 2.55, 0.2, time, size=8, color=ORANGE, bold=True, font=MONO)
        tb(s, x, 2.98, 2.55, 0.3, title, size=15, color=INK, bold=True)
        tb(s, x, 3.36, 2.50, 0.85, note, size=10.5, color=MUTED, line=1.25)

    tb(s, 0.90, 4.95, 11.3, 0.55, "“File once. Know where it stands.”",
       size=26, color=INDIGO, bold=True, font=BLACK)
    tb(s, 0.90, 5.78, 11.3, 0.3,
       "Then stop talking and open the queue.", size=10.5, color=MUTED)
    footer(s, 4)


# --------------------------------------------------------------------------
# 05 — 9.1
# --------------------------------------------------------------------------
def costs(prs):
    s = slide_base(prs, "9.1", "DOCUMENT YOUR FINANCIAL PLANNING ASSUMPTIONS",
                   "₱113K to run a year.",
                   "Cash costs only. Founder salaries are excluded.")
    buckets = [
        ("₱35K", "Legal and devices", "one-time, month 1"),
        ("₱43K", "Field, print, community", "travel and demand work"),
        ("₱35K", "Platform and support", "hosting, storage, tools"),
        ("₱0", "Founder salaries", "sweat equity"),
    ]
    for i, (amount, label, note) in enumerate(buckets):
        x = 0.90 + i * 2.92
        hairline(s, x, 2.55, 2.55, INK, 1.1)
        tb(s, x, 2.80, 2.55, 0.55, amount, size=28, color=INK, bold=True, font=BLACK)
        tb(s, x, 3.48, 2.55, 0.26, label, size=10.5, color=INK, bold=True)
        tb(s, x, 3.76, 2.55, 0.26, note, size=10, color=MUTED)

    hairline(s, 0.90, 4.65, 11.53, BORDER)
    tb(s, 0.90, 4.90, 4.0, 0.2, "SALES ASSUMPTIONS", size=7.2, color=LIGHT, bold=True, spc=1.1)
    tb(s, 0.90, 5.16, 11.3, 0.6,
       "3 free pilots  ·  2 convert in month 4  ·  +1 paid hall each month  ·  ₱1,000/month",
       size=13, color=INK, line=1.3)
    tb(s, 0.90, 5.92, 11.3, 0.3,
       "Setup is ₱5,000 for new halls, waived for pilots.", size=9.5, color=MUTED)
    footer(s, 5)


# --------------------------------------------------------------------------
# 06 — 9.2
# --------------------------------------------------------------------------
def projections(prs):
    s = slide_base(prs, "9.2", "REVIEW YOUR FINANCIAL PROJECTIONS",
                   "One expensive quarter.",
                   "Q1 carries setup. Q2–Q4 pay their own way.")
    base_y, max_h = 5.35, 2.35
    scale = max_h / 55000
    centers = [1.85, 3.45, 5.05, 6.65]
    bw = 0.46
    for i, (label, rev, cost) in enumerate(QUARTERS):
        cx = centers[i]
        for j, (val, color) in enumerate([(rev, INDIGO), (cost, BORDER)]):
            if not val:
                continue
            h = val * scale
            x = cx - bw - 0.05 + j * (bw + 0.10)
            shape(s, MSO_SHAPE.RECTANGLE, x, base_y - h, bw, h, color)
            tb(s, x - 0.12, base_y - h - 0.20, bw + 0.24, 0.16,
               f"{val / 1000:.0f}K", size=6.6, color=MUTED, align=PP_ALIGN.CENTER)
        tb(s, cx - 0.55, base_y + 0.10, 1.1, 0.2, label, size=9, color=INK, bold=True,
           align=PP_ALIGN.CENTER)

    hairline(s, 1.20, base_y, 6.6, "D1D5DB", 1.0)

    for i, (label, color) in enumerate([("Revenue", INDIGO), ("Cash cost", BORDER)]):
        x = 0.90 + i * 1.55
        shape(s, MSO_SHAPE.RECTANGLE, x, 2.30, 0.10, 0.10, color)
        tb(s, x + 0.18, 2.255, 1.2, 0.18, label, size=7.4, color=MUTED)

    stat(s, 8.85, 2.75, 3.8, "₱132K", "exit ARR", size=36, color=INDIGO)
    tb(s, 8.85, 4.02, 3.7, 0.3, "Year 1:  ₱100K in, ₱113K out — a ₱12.7K gap.",
       size=10, color=MUTED, line=1.3)
    tb(s, 8.85, 4.80, 3.7, 0.75,
       "Recurring revenue covers monthly cost from month 9.",
       size=11, color=INK, line=1.3)
    footer(s, 6)


# --------------------------------------------------------------------------
# 07 — 9.3
# --------------------------------------------------------------------------
def health(prs):
    s = slide_base(prs, "9.3", "ANALYZE YOUR FINANCIAL HEALTH",
                   "Margins are fine. Demand is the question.",
                   "The model works at ten halls. Getting there is the risk.")
    stats = [
        ("79%", "gross margin"),
        ("3.0 mo", "CAC payback"),
        ("17×", "lifetime value to CAC"),
    ]
    for i, (value, label) in enumerate(stats):
        x = 0.90 + i * 3.85
        hairline(s, x, 2.55, 3.25, INK, 1.1)
        tb(s, x, 2.80, 3.25, 0.62, value, size=34, color=INK, bold=True, font=BLACK)
        tb(s, x, 3.55, 3.25, 0.3, label, size=10, color=MUTED)

    tb(s, 0.90, 4.55, 10.5, 0.35,
       "Below 50% pilot conversion, break-even slips past month 15.",
       size=13, color=BODY)
    hairline(s, 0.90, 5.15, 11.53, BORDER)
    tb(s, 0.90, 5.42, 11.3, 0.45, "Raise for proof, not scale.",
       size=20, color=INDIGO, bold=True, font=BLACK)
    tb(s, 0.90, 5.98, 11.3, 0.3,
       "The gap is small only because founders are unpaid.", size=9.5, color=MUTED)
    footer(s, 7)


# --------------------------------------------------------------------------
# 08 — 10.1
# --------------------------------------------------------------------------
def team(prs):
    s = slide_base(prs, "10.1", "TEAM MEMBER PROFILES",
                   "Four people, no handoffs.",
                   "Replace the placeholders with the current team.")
    members = [
        ("[Founder name]", "Product and engineering", "App, console, API. 378 tests green."),
        ("[Team member]", "Operations and pilot delivery", "Onboarding, training, support."),
        ("[Team member]", "Growth and partnerships", "City LGU, captain pipeline."),
        ("[Team member]", "Finance and compliance", "Budget, DPA, collections."),
    ]
    for i, (name, role, note) in enumerate(members):
        x = 0.90 + (i % 2) * 5.86
        y = 2.55 + (i // 2) * 1.85
        hairline(s, x, y, 5.42, INK, 1.0)
        tb(s, x, y + 0.22, 5.3, 0.3, name, size=16, color=INK, bold=True)
        tb(s, x, y + 0.60, 5.3, 0.22, role, size=8, color=INDIGO, bold=True, spc=0.5)
        tb(s, x, y + 0.88, 5.3, 0.26, note, size=10.5, color=MUTED)

    footer(s, 8)


# --------------------------------------------------------------------------
# 09 — 11.1
# --------------------------------------------------------------------------
def viability(prs):
    s = slide_base(prs, "11.1", "VENTURE VIABILITY ASSESSMENT & ANALYSIS",
                   "Strong product. Unproven demand.",
                   "Scored against evidence, not ambition.")
    tb(s, 0.90, 2.50, 3.2, 0.75, "3.3", size=56, color=INK, bold=True, font=BLACK)
    tb(s, 0.90, 3.42, 3.2, 0.3, "out of 5", size=10, color=MUTED)

    tb(s, 4.35, 2.45, 3.6, 0.2, "STRONG", size=7.2, color=GREEN, bold=True, spc=1.1)
    strong = ["Workflow fit", "Audit trail", "Data-only config"]
    for i, item in enumerate(strong):
        tb(s, 4.35, 2.76 + i * 0.46, 3.5, 0.3, item, size=12, color=INK)

    tb(s, 8.25, 2.45, 3.9, 0.2, "MUST IMPROVE", size=7.2, color=AMBER, bold=True, spc=1.1)
    improve = ["No user sessions", "No willingness-to-pay talks", "One developer"]
    for i, item in enumerate(improve):
        tb(s, 8.25, 2.76 + i * 0.46, 4.2, 0.3, item, size=12, color=INK)

    hairline(s, 0.90, 4.85, 11.53, BORDER)
    tb(s, 0.90, 5.10, 11.3, 0.45, "Fundable as a pilot, not yet as a scale story.",
       size=19, color=INDIGO, bold=True, font=BLACK)
    footer(s, 9)


# --------------------------------------------------------------------------
# 10 — 11.2
# --------------------------------------------------------------------------
def next_steps(prs):
    s = slide_base(prs, "11.2", "NEXT STEPS AND RESOURCES NEEDED",
                   "Four gates, one city.",
                   "Each gate closes before the next spend.")
    gates = [
        ("Q1", "Prove", "2 halls used weekly"),
        ("Q2", "Convert", "₱2K MRR, zero churn"),
        ("Q3", "Densify", "6 paying halls"),
        ("Q4", "City tier", "₱132K exit ARR"),
    ]
    for i, (q, title, gate) in enumerate(gates):
        x = 0.90 + i * 2.92
        hairline(s, x, 2.55, 2.55, INK, 1.1)
        tb(s, x, 2.67, 1.5, 0.2, q, size=8, color=ORANGE, bold=True, font=MONO)
        tb(s, x, 2.98, 2.55, 0.3, title, size=17, color=INK, bold=True)
        tb(s, x, 3.48, 2.5, 0.2, "GATE", size=6.6, color=LIGHT, bold=True, spc=1.0)
        tb(s, x, 3.70, 2.5, 0.5, gate, size=11, color=BODY, line=1.2)

    hairline(s, 0.90, 4.75, 11.53, BORDER)
    tb(s, 0.90, 5.00, 4.0, 0.2, "WHAT WE NEED", size=7.2, color=LIGHT, bold=True, spc=1.1)
    tb(s, 0.90, 5.28, 11.3, 0.45,
       "₱150,000  ·  3 introductions  ·  2 mentors  ·  2 halls",
       size=17, color=INDIGO, bold=True)
    tb(s, 0.90, 5.86, 11.3, 0.3,
       "Pilot delivery, legal, travel, and a buffer — not headcount.",
       size=9.5, color=MUTED)
    footer(s, 10)


# --------------------------------------------------------------------------
# 11 — 11.3
# --------------------------------------------------------------------------
def readiness(prs):
    s = slide_base(prs, "11.3", "PITCH READINESS",
                   "Seven of ten areas are ready.",
                   "The three gaps are evidence, not slides.")
    gaps = [
        ("Demand", "0 of 5 user sessions run"),
        ("Willingness to pay", "0 of 5 interviews done"),
        ("Procurement", "No MOU signed"),
    ]
    for i, (title, note) in enumerate(gaps):
        y = 2.55 + i * 0.92
        shape(s, MSO_SHAPE.RECTANGLE, 0.90, y + 0.06, 0.09, 0.09, AMBER)
        tb(s, 1.12, y, 3.6, 0.3, title, size=14, color=INK, bold=True)
        tb(s, 1.12, y + 0.34, 5.0, 0.26, note, size=10.5, color=MUTED)

    tb(s, 7.10, 2.48, 4.0, 0.2, "READY", size=7.2, color=GREEN, bold=True, spc=1.1)
    ready = ["Product", "Pricing", "Plan", "Team", "Risks", "Competition", "Demo"]
    for i, item in enumerate(ready):
        tb(s, 7.10, 2.76 + i * 0.36, 3.0, 0.26, item, size=11, color=BODY)

    hairline(s, 0.90, 5.55, 11.53, BORDER)
    tb(s, 0.90, 5.80, 11.3, 0.6, "Present the pilot as the test, not the proof.",
       size=20, color=INDIGO, bold=True, font=BLACK)
    footer(s, 11)


# --------------------------------------------------------------------------
# 12 — 11.4
# --------------------------------------------------------------------------
def mentors(prs):
    s = slide_base(prs, "11.4", "MENTOR INFORMATION",
                   "Three mentors, three questions.",
                   "Each one owns what we cannot answer alone.")
    people = [
        ("Procurement", "“Which route signs in 30 days?”", "Prospect"),
        ("Product", "“What breaks first at 50 barangays?”", "Active"),
        ("Pricing", "“Is ₱1,000 defensible?”", "Prospect"),
    ]
    for i, (domain, question, status) in enumerate(people):
        x = 0.90 + i * 3.92
        hairline(s, x, 2.55, 3.55, INK, 1.1)
        tb(s, x, 2.70, 3.5, 0.2, f"M{i + 1}", size=8, color=ORANGE, bold=True, font=MONO)
        tb(s, x, 2.98, 2.25, 0.24, domain, size=8, color=INDIGO, bold=True, spc=0.8)
        tb(s, x + 2.45, 2.98, 1.05, 0.22, status, size=7.0, color=LIGHT, bold=True,
           spc=0.7, align=PP_ALIGN.RIGHT)
        tb(s, x, 3.35, 3.45, 0.85, question, size=14, color=INK, line=1.3)

    hairline(s, 0.90, 4.55, 11.53, BORDER)
    tb(s, 0.90, 4.78, 11.3, 0.3, "Faculty adviser:  [name]", size=10, color=MUTED)
    tb(s, 0.90, 5.16, 11.3, 0.3, "Not covered yet: a resident-side community partner.",
       size=10, color=MUTED)
    footer(s, 12)


# --------------------------------------------------------------------------
def main():
    prs = Presentation()
    prs.slide_width = Emu(12192000)
    prs.slide_height = Emu(6858000)
    prs.core_properties.title = "BarangayFlow — Ignite Venture Milestone, Modules 8–11"
    prs.core_properties.author = "BarangayFlow"

    cover(prs)
    gtm(prs)
    sales(prs)
    pitch(prs)
    costs(prs)
    projections(prs)
    health(prs)
    team(prs)
    viability(prs)
    next_steps(prs)
    readiness(prs)
    mentors(prs)

    notes = [
        "Minimal deck for Modules 8–11. One slide per activity, one idea per slide.",
        "The loop is proof → referral → density → lower CAC. Win one city before widening.",
        "Sell the hall, then serve it. Conversion targets: 31 → 12 → 5 → 3 → 2.",
        "Hook with a resident, demo live, prove with numbers, ask for a free pilot.",
        "Three cost buckets plus the sales assumptions behind the model.",
        "Q1 carries legal and devices; every quarter after that is operating-positive.",
        "Margins are healthy. The risk is pilot conversion, not pricing.",
        "Replace placeholders with the real team before presenting.",
        "Score against evidence: product strong, demand unproven.",
        "Four gates. Resources map to gates, not wishes.",
        "Seven areas ready; demand, willingness to pay, and procurement are the gaps.",
        "Three mentors, each with one question we cannot answer ourselves.",
    ]
    for slide, note in zip(prs.slides, notes):
        slide.notes_slide.notes_text_frame.text = note

    out = "barangay-flow-ignite-milestone-modules-8-11.pptx"
    prs.save(out)
    print("saved", out, "slides", len(prs.slides))
    print(f"revenue {REV:,.0f} cost {COST:,.0f} net {NET:,.0f}")
    print(QUARTERS)


if __name__ == "__main__":
    main()
