# -*- coding: utf-8 -*-
"""Builds a Zomato-style deck for BarangayFlow:
Slide 1 — Lean Canvas (red sidebar + yellow stickies)
Slide 2 — TAM / SAM / SOM market-size diagram
"""
from pptx import Presentation
from pptx.util import Inches, Pt
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.enum.shapes import MSO_SHAPE, MSO_CONNECTOR
from pptx.oxml.ns import qn

# ---- palette ----
RED    = RGBColor(0xC8, 0x10, 0x2E)   # sidebar / TAM red
BLACK  = RGBColor(0x1A, 0x1A, 0x1A)
GRAY   = RGBColor(0x9B, 0x9B, 0x9B)
BODY   = RGBColor(0x40, 0x40, 0x40)
SAM_GRAY = RGBColor(0xA6, 0xA6, 0xA6)
WHITE  = RGBColor(0xFF, 0xFF, 0xFF)
STICKY = RGBColor(0xF5, 0xD6, 0x6F)   # egg-yellow sticky
STICKY_EDGE = RGBColor(0xE0, 0xB9, 0x3F)
NOTE_TEXT   = RGBColor(0x3A, 0x30, 0x10)

SLIDE_W, SLIDE_H = 13.333, 7.5
prs = Presentation()
prs.slide_width  = Inches(SLIDE_W)
prs.slide_height = Inches(SLIDE_H)
s1 = prs.slides.add_slide(prs.slide_layouts[6])  # blank
s2 = prs.slides.add_slide(prs.slide_layouts[6])
s3 = prs.slides.add_slide(prs.slide_layouts[6])


def set_text(tf, lines, size, italic=False, bold=False, color=BLACK, font="Segoe Print",
             align=PP_ALIGN.LEFT, anchor=MSO_ANCHOR.TOP, wrap=True, space_after=4):
    tf.word_wrap = wrap
    tf.vertical_anchor = anchor
    first = tf.paragraphs[0]
    for i, line in enumerate(lines):
        p = first if i == 0 else tf.add_paragraph()
        p.alignment = align
        p.space_after = Pt(space_after)
        r = p.add_run()
        r.text = line
        f = r.font
        f.size = Pt(size)
        f.italic = italic
        f.bold = bold
        f.name = font
        f.color.rgb = color


def sidebar(slide, label):
    """Red vertical bar with rotated white title."""
    bar = slide.shapes.add_shape(MSO_SHAPE.RECTANGLE, Inches(0.15), Inches(0.15), Inches(0.75), Inches(7.2))
    bar.fill.solid()
    bar.fill.fore_color.rgb = RED
    bar.line.fill.background()
    bar.shadow.inherit = False
    tf = bar.text_frame
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    p = tf.paragraphs[0]
    p.alignment = PP_ALIGN.CENTER
    p._pPr.set('vert', 'vert')  # rotate text 90°
    r = p.add_run()
    r.text = label
    r.font.size = Pt(20)
    r.font.bold = True
    r.font.italic = True
    r.font.name = "Arial Black"
    r.font.color.rgb = WHITE


def compartment(slide, x, y, w, h, title, subtitle=None, title_size=13):
    box = slide.shapes.add_shape(MSO_SHAPE.RECTANGLE, Inches(x), Inches(y), Inches(w), Inches(h))
    box.fill.background()
    box.line.color.rgb = BLACK
    box.line.width = Pt(1)
    box.shadow.inherit = False
    tf = box.text_frame
    tf.margin_left = Inches(0.12)
    tf.margin_top = Inches(0.08)
    set_text(tf, [title], title_size, bold=True, color=BLACK, font="Arial Black")
    if subtitle:
        set_text(tf, [subtitle], 7.5, italic=True, color=GRAY, font="Segoe UI")
    return box


def sticky(slide, x, y, w, h, lines, rot=0.0, size=12):
    s = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x), Inches(y), Inches(w), Inches(h))
    s.adjustments[0] = 0.06
    s.fill.solid()
    s.fill.fore_color.rgb = STICKY
    s.line.color.rgb = STICKY_EDGE
    s.line.width = Pt(1)
    s.rotation = rot
    s.shadow.inherit = False
    set_text(s.text_frame, lines, size, italic=True, color=NOTE_TEXT, font="Segoe Print",
             anchor=MSO_ANCHOR.MIDDLE, align=PP_ALIGN.CENTER)
    return s


def circle(slide, x, y, d, fill, label, label_color, label_size=24, rot=0.0):
    c = slide.shapes.add_shape(MSO_SHAPE.OVAL, Inches(x), Inches(y), Inches(d), Inches(d))
    c.fill.solid()
    c.fill.fore_color.rgb = fill
    c.line.color.rgb = fill
    c.rotation = rot
    c.shadow.inherit = False
    set_text(c.text_frame, [label], label_size, bold=True, color=label_color, font="Arial Black",
             anchor=MSO_ANCHOR.MIDDLE, align=PP_ALIGN.CENTER, wrap=False)
    return c


# ==================================================================
# SLIDE 1 — LEAN CANVAS
# ==================================================================
sidebar(s1, "BARANGAYFLOW  |  LEAN CANVAS")

X0, X1 = 1.05, 13.25
Y0, Y1 = 0.35, 5.15          # top region
YB0, YB1 = 5.25, 7.05        # bottom row
COL_W = (X1 - X0) / 5
cols = [X0 + i * COL_W for i in range(6)]
MID = (Y0 + Y1) / 2 - 0.05

compartment(s1, cols[0], Y0, COL_W, Y1 - Y0, "PROBLEM", "List your top 1–3 problems")
compartment(s1, cols[1], Y0, COL_W, MID - Y0, "SOLUTION", "Outline a possible solution for each")
compartment(s1, cols[1], MID, COL_W, Y1 - MID, "KEY METRICS", "How you measure it")
compartment(s1, cols[2], Y0, COL_W, Y1 - Y0, "UNIQUE VALUE PROPOSITION",
            "Single clear message on why you're different")
compartment(s1, cols[3], Y0, COL_W, MID - Y0, "UNFAIR ADVANTAGE", "Can't be easily bought or copied")
compartment(s1, cols[3], MID, COL_W, Y1 - MID, "CHANNELS", "Your path to customers")
compartment(s1, cols[4], Y0, COL_W, Y1 - Y0, "CUSTOMER SEGMENTS", "Target customers and users")

SPLIT = (X0 + X1) / 2
compartment(s1, X0,  YB0, SPLIT - X0, YB1 - YB0, "COST STRUCTURE", "Your fixed and variable costs")
compartment(s1, SPLIT, YB0, X1 - SPLIT, YB1 - YB0, "REVENUE STREAMS", "Your sources of revenue")

def stickies_for(slide, x, y, w, h, lines, seed=0, size=12):
    m = 0.12
    sticky(slide, x + m, y + m + 0.28, w - 2 * m, h - 2 * m - 0.38, lines,
           rot=[-1.5, 1.5, -1.0, 2.0][seed % 4], size=size)

stickies_for(s1, cols[0], Y0, COL_W, Y1 - Y0, [
    "Manual forms and physical visits just to file a document request.",
    "Residents repeat follow-ups and still never know their request's status.",
    "Staff bury time in paper records and unorganized queues.",
], seed=0)

stickies_for(s1, cols[1], Y0, COL_W, MID - Y0, [
    "Mobile + web app: residents submit with attachments, get an instant reference number, and track a live timeline; staff get a searchable review queue.",
], seed=1)

stickies_for(s1, cols[1], MID, COL_W, Y1 - MID, [
    "Requests submitted per week; turnaround from Submitted → Completed; correction / back-and-forth rate; staff weekly use; re-submission rate.",
], seed=2)

stickies_for(s1, cols[2], Y0, COL_W, Y1 - Y0, [
    '"File barangay documents from your phone — submit once, get a reference number instantly, and know exactly where your request stands, without going back and forth."',
], seed=3)

stickies_for(s1, cols[3], Y0, COL_W, MID - Y0, [
    "First-mover trust with the pilot barangay + deep fit with the real workflow (statuses, corrections, pickup) and offline-first submission.",
], seed=0)

stickies_for(s1, cols[3], MID, COL_W, Y1 - MID, [
    "Pilot barangay as anchor reference; barangay hall posters and announcements; Facebook community groups; LGU word-of-mouth.",
], seed=1)

stickies_for(s1, cols[4], Y0, COL_W, Y1 - Y0, [
    "① Residents needing clearances, residency and indigency certificates.",
    "② Barangay staff drowning in manual queues.",
    "③ Barangay admins / LGUs wanting reports and audit trails.",
], seed=2)

stickies_for(s1, X0, YB0, SPLIT - X0, YB1 - YB0, [
    "Hosting + PostgreSQL, push/SMS costs, dev time (sweat equity), barangay onboarding and staff training, attachment storage.",
], seed=3)

stickies_for(s1, SPLIT, YB0, X1 - SPLIT, YB1 - YB0, [
    "SaaS subscription per barangay (₱500–₱1,500/mo), one-time setup fee, premium add-ons (SMS, reports), future LGU-wide multi-barangay licensing.",
], seed=0)

foot1 = s1.shapes.add_textbox(Inches(1.05), Inches(7.08), Inches(12.2), Inches(0.35))
set_text(foot1.text_frame,
         ["All blocks are working hypotheses — validate with 2–3 residents + 1–2 barangay staff before building. "
          "Source: docs/requirements.md (v0.1 single-barangay MVP)."],
         9, italic=True, color=GRAY, font="Segoe UI")

# ==================================================================
# SLIDE 2 — TAM / SAM / SOM
# ==================================================================
sidebar(s2, "BARANGAYFLOW  |  MARKET SIZE")

# --- nested circles (left half) ---
D_TAM, D_SAM, D_SOM = 5.5, 3.2, 1.5
TAM_X, TAM_Y = 1.35, 0.7
SAM_X = TAM_X + (D_TAM - D_SAM) / 2
SAM_Y = TAM_Y + D_TAM - D_SAM - 0.12
SOM_X = SAM_X + (D_SAM - D_SOM) / 2
SOM_Y = SAM_Y + D_SAM - D_SOM - 0.06

circle(s2, TAM_X, TAM_Y, D_TAM, RED,     "TAM", WHITE, 26)
circle(s2, SAM_X, SAM_Y, D_SAM, SAM_GRAY, "SAM", WHITE, 22, rot=-1.0)
circle(s2, SOM_X, SOM_Y, D_SOM, WHITE,   "SOM", BLACK, 18, rot=1.0)

# --- right-hand definitions, Zomato-style yellow estimates ---
RX, RW = 7.35, 5.85

blocks = [
    ("Total Addressable Market",
     ["The total possible market for the product, without limits of geography, competition or features:",
      "all ~42,000 Philippine barangays (~115M residents) plus the same request–review–track workflow in any civic context.",
      "Every resident who files a barangay document is in this market."],
     "≈ ₱250M–₱750M / year at ₱500–₱1,500 per barangay per month"),
    ("Serviceable Available Market",
     ["The portion of the TAM the product can reach given geographical constraints, regulations and capabilities:",
      "digitally ready urban / municipal barangays with smartphone-using residents and open LGUs.",
      "Roughly a quarter to a third of all barangays."],
     "≈ 10,000–12,000 barangays · ₱60M–₱200M / year"),
    ("Serviceable Obtainable Market",
     ["The portion the market can realistically capture in 2–4 years, based on the current product, plans, resources and GTM:",
      "1 pilot barangay now → 2–5 by year 2 → 30–50 barangays in one province cluster by year 4."],
     "≈ ₱200K–₱1M ARR (start with the free pilot)"),
]

y = 0.55
HEAD_H = 0.5
for title, body, estimate in blocks:
    head = s2.shapes.add_textbox(Inches(RX), Inches(y), Inches(RW), Inches(HEAD_H))
    set_text(head.text_frame, [title], 20, bold=True, color=RED, font="Georgia")
    body_box = s2.shapes.add_textbox(Inches(RX), Inches(y + HEAD_H), Inches(RW), Inches(1.15))
    set_text(body_box.text_frame, body, 11.5, color=BODY, font="Segoe UI", space_after=2)
    sticky(s2, RX, y + HEAD_H + 1.12, Inches(3.4), Inches(0.42), [estimate],
           rot=[-1.2, 1.2, -0.8][blocks.index((title, body, estimate)) % 3], size=10)
    y += 2.33

foot2 = s2.shapes.add_textbox(Inches(1.05), Inches(7.08), Inches(12.2), Inches(0.35))
set_text(foot2.text_frame,
         ["Estimates, not verified policy — sizing pending the resident / staff interviews and pilot data. "
          "Companion to the Lean Canvas (slide 1): revenue assumption ₱500–₱1,500/mo per barangay."],
         9, italic=True, color=GRAY, font="Segoe UI")

def arrow(slide, x1, y1, x2, y2):
    """Red axis line with an arrowhead at the far end."""
    c = slide.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(x1), Inches(y1), Inches(x2), Inches(y2))
    c.line.color.rgb = RED
    c.line.width = Pt(1)
    ln = c.line._get_or_add_ln()
    tail = ln.makeelement(qn('a:tailEnd'), {'type': 'triangle', 'w': 'med', 'len': 'med'})
    ln.append(tail)
    return c


def competitor(slide, x, y, label, fill, text_color=WHITE, rot=0.0):
    t = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x), Inches(y), Inches(1.7), Inches(0.32))
    t.adjustments[0] = 0.35
    t.fill.solid()
    t.fill.fore_color.rgb = fill
    t.line.fill.background()
    t.rotation = rot
    t.shadow.inherit = False
    set_text(t.text_frame, [label], 10, bold=True, color=text_color, font="Segoe UI",
             anchor=MSO_ANCHOR.MIDDLE, align=PP_ALIGN.CENTER, wrap=True, space_after=0)
    return t


# ==================================================================
# SLIDE 3 — MARKET POSITION MAP
# ==================================================================
sidebar(s3, "BARANGAYFLOW  |  MARKET POSITION")

# plot area: x 2.9→12.9 (low→high price), y 0.55→6.65 (high→low satisfaction)
VX, HY = 8.05, 3.6                       # axis cross point
arrow(s3, VX, 6.9, VX, 0.7)              # Y axis (satisfaction, up)
arrow(s3, 2.55, HY, 13.0, HY)            # X axis (price, right)

axl = s3.shapes.add_textbox(Inches(2.4), Inches(3.72), Inches(1.9), Inches(0.3))
set_text(axl.text_frame, ["Price LOW"], 11, bold=True, color=BLACK, font="Segoe UI")
axr = s3.shapes.add_textbox(Inches(11.15), Inches(3.72), Inches(1.9), Inches(0.3))
set_text(axr.text_frame, ["Price HIGH"], 11, bold=True, color=BLACK, font="Segoe UI")
axt = s3.shapes.add_textbox(Inches(4.15), Inches(0.18), Inches(3.1), Inches(0.3))
set_text(axt.text_frame, ["Workflow fit & resident experience HIGH"], 10.5, bold=True,
         color=RED, font="Segoe UI")
axb = s3.shapes.add_textbox(Inches(4.35), Inches(6.75), Inches(3.1), Inches(0.3))
set_text(axb.text_frame, ["Workflow fit & resident experience LOW"], 10.5, bold=True,
         color=RED, font="Segoe UI")

# competitors (x = price, y = satisfaction)
GRY = RGBColor(0x8B, 0x9D, 0xB3); YEL = RGBColor(0xF4, 0xC7, 0x31); BLU = RGBColor(0x00, 0xA2, 0xE8)
competitor(s3, 3.30, 5.60, "Pen & paper + walk-in", GRY, BLACK)
competitor(s3, 4.30, 4.95, "Facebook page + Excel", GRY, BLACK)
competitor(s3, 5.95, 4.45, "Google Forms", YEL, BLACK)
competitor(s3, 4.90, 5.95, "National gov platforms", YEL, BLACK)
competitor(s3, 9.55, 2.45, "Commercial barangay SaaS", RGBColor(0xC0, 0x2B, 0x2B))
competitor(s3, 10.70, 1.55, "Custom-built LGU contractor", RGBColor(0xC0, 0x2B, 0x2B))
competitor(s3, 11.10, 3.95, "Generic ticketing SaaS", BLU)

# BarangayFlow star: low price, high experience — breaks the trade-off
star = s3.shapes.add_shape(MSO_SHAPE.STAR_5_POINT, Inches(4.55), Inches(1.35), Inches(0.75), Inches(0.75))
star.fill.solid(); star.fill.fore_color.rgb = RGBColor(0x1F, 0xB1, 0x30)
star.line.color.rgb = RGBColor(0x0E, 0x7A, 0x1B); star.line.width = Pt(1)
star.rotation = -8
star.shadow.inherit = False
lbl = s3.shapes.add_textbox(Inches(5.35), Inches(1.45), Inches(2.4), Inches(0.3))
set_text(lbl.text_frame, ["BARANGAYFLOW"], 12, bold=True, color=BLACK, font="Arial Black")

# why this quadrant
why = s3.shapes.add_textbox(Inches(8.6), Inches(0.85), Inches(4.5), Inches(0.6))
set_text(why.text_frame,
         ["Purpose-built workflow (statuses, offline-first, reference numbers) at one-tenth the price of SaaS / contractors — the top-left quadrant."],
         11, italic=True, color=BODY, font="Segoe UI")

foot3 = s3.shapes.add_textbox(Inches(1.05), Inches(7.08), Inches(12.2), Inches(0.35))
set_text(foot3.text_frame,
         ["Axes = the two most important competitive factors: price to the barangay (X) and purpose-built workflow fit / resident experience (Y). "
          "Positioning hypothesis — to be confirmed in staff interviews."],
         9, italic=True, color=GRAY, font="Segoe UI")

prs.save("barangay-flow-lean-canvas.pptx")
print("saved barangay-flow-lean-canvas.pptx (3 slides)")
