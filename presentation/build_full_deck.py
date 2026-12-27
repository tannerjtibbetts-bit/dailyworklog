# Builds "Daily Work Log - Complete Guide.pptx": every screen and feature, in the order the app is used.
# The content comes from the in-app user manual (mobile/assets/manual/manual.json + screenshots), so the deck
# matches the app. Run: python3 presentation/build_full_deck.py
import json
import math
import os
import re
import sys

from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_CONNECTOR, MSO_SHAPE
from pptx.enum.text import MSO_ANCHOR, PP_ALIGN
from pptx.util import Emu, Inches, Pt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAN = os.path.join(ROOT, 'mobile', 'assets', 'manual')
OUT = os.path.join(ROOT, 'presentation', 'Daily Work Log - Complete Guide.pptx')
VERSION = sys.argv[1] if len(sys.argv) > 1 else ''

NAVY = RGBColor(0x0F, 0x1A, 0x2B)
BLUE = RGBColor(0x17, 0x4A, 0x8B)
BRIGHT = RGBColor(0x12, 0x68, 0xD6)
YELLOW = RGBColor(0xF2, 0xC2, 0x00)
GREEN = RGBColor(0x1D, 0xB0, 0x4B)
RED = RGBColor(0xE5, 0x48, 0x4D)
LIGHT = RGBColor(0xEE, 0xF4, 0xFB)
PALE = RGBColor(0xA9, 0xC8, 0xEA)
GREY = RGBColor(0x46, 0x56, 0x6C)
TEXT = RGBColor(0x1C, 0x24, 0x30)
WHITE = RGBColor(0xFF, 0xFF, 0xFF)
TIPBG = RGBColor(0xFF, 0xF6, 0xD6)
HEAD, BODY = 'Arial', 'Calibri'

W, H = 13.333, 7.5
manual = json.load(open(os.path.join(MAN, 'manual.json')))
sections = manual['sections']
groups = []
for s in sections:
    if s['group'] not in groups:
        groups.append(s['group'])

GROUP_BLURB = {
    'Getting started': 'Opening the app, getting approved, your PIN and your profile.',
    'Projects & checklists': 'Projects, their tabs, and the daily log (checklist) you fill in each shift.',
    'Fields': 'The tasks on a checklist: completing, notes, photos, delays, assigning people, importing.',
    'Crew & texting': 'Your crew list, assignment texts, and sending notes to the crew.',
    'Tabs': 'Links, documents, contacts, forms, overtime, attendance, training, notes and sea cans.',
    'Reports': 'Turning the day into a PDF, Word or Excel report, and emailing it.',
    'App owner': 'Approving people who ask to use the app, and proving you own it.',
    'Help': 'The user manual, backups, moving phones, and fixing common problems.',
}

prs = Presentation()
prs.slide_width, prs.slide_height = Inches(W), Inches(H)
BLANK = prs.slide_layouts[6]
count = [0]


def new_slide(dark=False):
    s = prs.slides.add_slide(BLANK)
    bg = s.background.fill
    bg.solid()
    bg.fore_color.rgb = NAVY if dark else WHITE
    count[0] += 1
    return s


def box(slide, x, y, w, h, fill=None, line=None, shape=MSO_SHAPE.RECTANGLE, radius=None):
    sh = slide.shapes.add_shape(shape, Inches(x), Inches(y), Inches(w), Inches(h))
    if fill is None:
        sh.fill.background()
    else:
        sh.fill.solid()
        sh.fill.fore_color.rgb = fill
    if line is None:
        sh.line.fill.background()
    else:
        sh.line.color.rgb = line
        sh.line.width = Pt(1.25)
    sh.shadow.inherit = False
    if radius is not None and shape == MSO_SHAPE.ROUNDED_RECTANGLE:
        sh.adjustments[0] = radius
    return sh


def text(slide, x, y, w, h, s, size=16, color=TEXT, bold=False, font=BODY, align=PP_ALIGN.LEFT,
         anchor=MSO_ANCHOR.TOP, italic=False):
    tb = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = tb.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    tf.vertical_anchor = anchor
    lines = s if isinstance(s, list) else [s]
    for i, ln in enumerate(lines):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align
        r = p.add_run()
        r.text = ln
        f = r.font
        f.size, f.bold, f.italic, f.name = Pt(size), bold, italic, font
        f.color.rgb = color
    return tb


def phone(slide, file, x, y, h, caption=None, dark=False):
    """A manual screenshot in a dark rounded phone frame, with an optional caption under it."""
    w = h * 720 / 1560
    pad = 0.08
    from PIL import Image
    iw, ih = Image.open(os.path.join(MAN, file)).size
    if iw > ih:
        # A computer screenshot: keep its shape, centred in the phone's space, in a thin frame.
        sh = w * ih / iw
        sy = y + (h - sh) / 2
        box(slide, x - pad, sy - pad, w + 2 * pad, sh + 2 * pad, fill=RGBColor(0x22, 0x2B, 0x38),
            shape=MSO_SHAPE.ROUNDED_RECTANGLE, radius=0.06)
        slide.shapes.add_picture(os.path.join(MAN, file), Inches(x), Inches(sy), Inches(w), Inches(sh))
        if caption:
            text(slide, x - 0.35, sy + sh + 0.14, w + 0.7, 0.45, caption, size=11, color=PALE if dark else GREY,
                 align=PP_ALIGN.CENTER, italic=True)
        return w
    box(slide, x - pad, y - pad, w + 2 * pad, h + 2 * pad, fill=RGBColor(0x22, 0x2B, 0x38),
        shape=MSO_SHAPE.ROUNDED_RECTANGLE, radius=0.06)
    slide.shapes.add_picture(os.path.join(MAN, file), Inches(x), Inches(y), Inches(w), Inches(h))
    if caption:
        text(slide, x - 0.35, y + h + 0.14, w + 0.7, 0.45, caption, size=11, color=PALE if dark else GREY,
             align=PP_ALIGN.CENTER, italic=True)
    return w


def footer(slide, group):
    text(slide, 0.6, 7.06, 8, 0.3, f'Daily Work Log  ·  Complete guide  ·  {group}', size=10, color=GREY)
    text(slide, 11.9, 7.06, 0.8, 0.3, str(count[0]), size=10, color=GREY, align=PP_ALIGN.RIGHT)


# ---------- body text: manual blocks -> paragraphs, measured so nothing runs off the slide ----------

def clean(s):
    return re.sub(r'\s+', ' ', s).strip()


def block_paras(b):
    """(kind, text) paragraphs for one manual block."""
    t = b['type']
    if t == 'text':
        return [('text', clean(b['text']))]
    if t == 'steps':
        return [('step', clean(x)) for x in b['items']]
    if t == 'bullets':
        return [('bullet', clean(x)) for x in b['items']]
    if t == 'tip':
        return [('tip', clean(b['text']))]
    return []


_FONT = '/usr/share/fonts/truetype/crosextra/Carlito-Regular.ttf'
_fonts = {}


def _width(s, size):
    """Width of s in inches at size pt, measured with Carlito (same widths as Calibri)."""
    from PIL import ImageFont
    f = _fonts.get(size)
    if f is None:
        f = _fonts[size] = ImageFont.truetype(_FONT, size * 10)
    return f.getlength(s) / 10 / 72


def est_height(paras, width, size):
    lh = size * 1.2 / 72
    hgt = 0
    for kind, s in paras:
        indent = 0.32 if kind in ('step', 'bullet') else 0
        avail = width - indent - 0.05
        if kind == 'tip':
            s = 'Tip:  ' + s
        lines, cur = 1, ''
        for wd in s.split(' '):
            trial = (cur + ' ' + wd).strip()
            if cur and _width(trial, size) > avail:
                lines += 1
                cur = wd
            else:
                cur = trial
        hgt += lines * lh + size * (0.35 if kind in ('step', 'bullet') else 0.6) / 72
    return hgt * 1.04


def write_paras(slide, x, y, w, h, paras, size, start_step=1):
    tb = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = tb.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    step = start_step
    prev = None
    first = True
    for kind, s in paras:
        if kind == 'step' and prev != 'step':
            step = start_step if first else 1
        p = tf.paragraphs[0] if first else tf.add_paragraph()
        first = False
        p.space_after = Pt(size * (0.35 if kind in ('step', 'bullet') else 0.6))
        if prev is not None and kind != prev and prev in ('step', 'bullet'):
            p.space_before = Pt(size * 0.35)
        if kind in ('step', 'bullet'):
            marker = f'{step}.' if kind == 'step' else '•'
            r = p.add_run()
            r.text = marker + '\t'
            r.font.bold = True
            r.font.color.rgb = BRIGHT
            r.font.size = Pt(size)
            r.font.name = BODY
            _hang(p, 0.32)
            if kind == 'step':
                step += 1
        if kind == 'tip':
            r = p.add_run()
            r.text = 'Tip:  '
            r.font.bold = True
            r.font.color.rgb = RGBColor(0x9A, 0x6B, 0x00)
            r.font.size = Pt(size)
            r.font.name = BODY
        r = p.add_run()
        r.text = s
        r.font.size = Pt(size)
        r.font.name = BODY
        r.font.color.rgb = TEXT
        prev = kind
    return step


def _hang(p, inches):
    pPr = p._p.get_or_add_pPr()
    pPr.set('marL', str(int(Emu(Inches(inches)))))
    pPr.set('indent', str(-int(Emu(Inches(inches)))))


def split_pages(paras, width, height, sizes=(20, 19, 18, 17, 16, 15, 14, 13)):
    """Largest font that fits on one slide; else pages of paragraphs at the smallest comfortable size."""
    for sz in sizes:
        if est_height(paras, width, sz) <= height:
            return sz, [paras]
    sz = 15
    pages, cur = [], []
    for p in paras:
        if cur and est_height(cur + [p], width, sz) > height:
            pages.append(cur)
            cur = []
        cur.append(p)
    if cur:
        pages.append(cur)
    return sz, pages


# ---------- slide kinds ----------

def title_slide():
    s = new_slide(dark=True)
    box(s, 0, 0, 0.28, H, fill=YELLOW)
    text(s, 0.9, 1.7, 7.4, 0.5, 'COMPLETE GUIDE', size=16, color=YELLOW, bold=True, font=HEAD)
    text(s, 0.9, 2.25, 7.4, 1.4, 'Daily Work Log', size=60, color=WHITE, bold=True, font=HEAD)
    text(s, 0.9, 3.55, 7.0, 1.2, 'Every screen and every feature, in the order you use them', size=24, color=PALE)
    sub = 'iPhone and Android' + (f'  ·  {VERSION}' if VERSION else '')
    text(s, 0.9, 5.2, 7.0, 0.4, sub, size=14, color=PALE)
    phone(s, 'intro.png', 8.15, 0.85, 5.8)
    phone(s, 'log.png', 10.75, 1.45, 4.8)


def overview_slide():
    s = new_slide()
    text(s, 0.6, 0.4, 12, 0.8, 'How the app is organised', size=32, bold=True, color=NAVY, font=HEAD)
    text(s, 0.6, 1.15, 12, 0.5, 'Each box is a screen. Follow the arrows: this is the path through a normal day.',
         size=16, color=GREY)
    nodes = [
        ('Opening screen', 'Sign in with your PIN\n(first time: ask for access)', 0.6, 2.0),
        ('Projects', 'One per job or area.\nAdd, edit, search', 3.75, 2.0),
        ('Inside a project', 'Daily logs + tabs: Notify,\nLinks, Contacts, Notes, Sea cans…', 6.9, 2.0),
        ('Daily log (checklist)', 'Fields by area, crew,\n"Also today", day sheets', 10.05, 2.0),
        ('A field', 'Complete it, notes, photos,\ndelays, assign people', 10.05, 4.35),
        ('Day sheets', 'Overtime, Attendance,\nTraining for that day', 6.9, 4.35),
        ('Report', 'PDF, Word or Excel.\nEmail it to your list', 3.75, 4.35),
        ('Profile & More…', 'Your details, backup, user\nmanual, approvals (owner)', 0.6, 4.35),
    ]
    bw, bh = 2.7, 1.55
    shp = []
    for i, (t, d, x, y) in enumerate(nodes):
        accent = YELLOW if i in (0, 6) else BRIGHT
        b = box(s, x, y, bw, bh, fill=LIGHT, line=PALE, shape=MSO_SHAPE.ROUNDED_RECTANGLE, radius=0.12)
        box(s, x, y + 0.18, 0.09, bh - 0.36, fill=accent)
        text(s, x + 0.25, y + 0.15, bw - 0.35, 0.45, t, size=16, bold=True, color=NAVY, font=HEAD)
        text(s, x + 0.25, y + 0.62, bw - 0.35, 0.9, d.split('\n'), size=12, color=GREY)
        shp.append(b)

    def arrow(a, b, side):
        if side == 'right':
            x1, y1 = a.left + a.width, a.top + a.height // 2
            x2, y2 = b.left, b.top + b.height // 2
        elif side == 'down':
            x1, y1 = a.left + a.width // 2, a.top + a.height
            x2, y2 = b.left + b.width // 2, b.top
        else:  # left
            x1, y1 = a.left, a.top + a.height // 2
            x2, y2 = b.left + b.width, b.top + b.height // 2
        c = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, x1, y1, x2, y2)
        c.line.color.rgb = BLUE
        c.line.width = Pt(2)
        ln = c.line._get_or_add_ln()
        from lxml import etree
        tail = etree.SubElement(ln, '{http://schemas.openxmlformats.org/drawingml/2006/main}tailEnd')
        tail.set('type', 'triangle')

    arrow(shp[0], shp[1], 'right')
    arrow(shp[1], shp[2], 'right')
    arrow(shp[2], shp[3], 'right')
    arrow(shp[3], shp[4], 'down')
    arrow(shp[4], shp[5], 'left')
    arrow(shp[5], shp[6], 'left')
    text(s, 0.6, 6.25, 12.1, 0.6,
         'Everything saves on the phone as you go: there is no Save button. The same features are in the iPhone app '
         'and the classic Android app.', size=14, color=GREY, italic=True)
    footer(s, 'Overview')


VIDEO = os.path.join(ROOT, 'presentation', 'Daily Work Log - Demo Video.mp4')
POSTER = os.path.join(ROOT, 'presentation', 'demo-video-poster.png')


def video_slide():
    s = new_slide()
    text(s, 0.6, 0.4, 12, 0.8, 'Watch it in action', size=32, bold=True, color=NAVY, font=HEAD)
    text(s, 0.6, 1.15, 12, 0.5, 'A 3½-minute tour: the mouse pointer clicks through a normal day in the app. '
         'Click the picture to play (in slide show, or in PowerPoint\'s normal view).', size=16, color=GREY)
    vw = 9.2
    vh = vw * 9 / 16
    s.shapes.add_movie(VIDEO, Inches((W - vw) / 2), Inches(1.75), Inches(vw), Inches(vh),
                       poster_frame_image=POSTER, mime_type='video/mp4')
    footer(s, 'Demo video')


def contents_slide(starts):
    s = new_slide()
    text(s, 0.6, 0.4, 12, 0.8, 'What\'s in this guide', size=32, bold=True, color=NAVY, font=HEAD)
    for i, g in enumerate(groups):
        col, row = i % 2, i // 2
        x, y = 0.6 + col * 6.25, 1.45 + row * 1.35
        box(s, x, y, 5.9, 1.15, fill=LIGHT, shape=MSO_SHAPE.ROUNDED_RECTANGLE, radius=0.1)
        text(s, x + 0.25, y + 0.14, 0.7, 0.8, str(i + 1), size=30, bold=True, color=BRIGHT, font=HEAD)
        n = sum(1 for x2 in sections if x2['group'] == g)
        text(s, x + 0.95, y + 0.13, 3.9, 0.4, g, size=18, bold=True, color=NAVY, font=HEAD)
        text(s, x + 0.95, y + 0.53, 4.75, 0.6, GROUP_BLURB.get(g, ''), size=12, color=GREY)
        text(s, x + 4.6, y + 0.15, 1.15, 0.4, f'slide {starts[g]}', size=12, color=GREY, align=PP_ALIGN.RIGHT)
    footer(s, 'Contents')


def group_slide(i, g):
    s = new_slide(dark=True)
    box(s, 0, 0, 0.28, H, fill=YELLOW)
    text(s, 0.9, 1.0, 3, 0.5, f'PART {i + 1}', size=16, bold=True, color=YELLOW, font=HEAD)
    text(s, 0.9, 1.5, 11.5, 1.0, g, size=44, bold=True, color=WHITE, font=HEAD)
    text(s, 0.9, 2.55, 11.5, 0.6, GROUP_BLURB.get(g, ''), size=20, color=PALE)
    items = [x['title'] for x in sections if x['group'] == g]
    half = math.ceil(len(items) / 2)
    for c, chunk in enumerate([items[:half], items[half:]]):
        text(s, 0.9 + c * 6.0, 3.6, 5.7, 3.4, [f'•  {t}' for t in chunk], size=14, color=WHITE)


def badge(slide, x, y, label, colour):
    w = 0.13 * len(label) + 0.4
    b = box(slide, x, y, w, 0.34, fill=colour, shape=MSO_SHAPE.ROUNDED_RECTANGLE, radius=0.5)
    tf = b.text_frame
    tf.margin_top = tf.margin_bottom = 0
    p = tf.paragraphs[0]
    p.alignment = PP_ALIGN.CENTER
    r = p.add_run()
    r.text = label
    r.font.size, r.font.bold, r.font.name = Pt(11), True, BODY
    r.font.color.rgb = WHITE
    return w


def topic_slides(sec):
    g = sec['group']
    imgs = [(b['file'], b.get('caption', '')) for b in sec['blocks'] if b['type'] == 'image']
    paras = [p for b in sec['blocks'] for p in block_paras(b)]
    shown = imgs[:2]
    extra = imgs[2:]
    img_h = 5.15
    img_w = img_h * 720 / 1560
    right = (len(shown) * img_w + (len(shown) - 1) * 0.35 + 0.5) if shown else 0
    tw = 12.13 - right
    top = 2.0
    size, pages = split_pages(paras, tw, 6.85 - top)
    for pi, page in enumerate(pages):
        s = new_slide()
        text(s, 0.6, 0.35, 9, 0.35, g.upper(), size=12, bold=True, color=BRIGHT, font=HEAD)
        title = sec['title'] + (' (continued)' if pi else '')
        text(s, 0.6, 0.68, 12.1, 0.7, title, size=28 if len(title) < 55 else 24, bold=True, color=NAVY, font=HEAD)
        bx = 0.6
        if sec.get('newAppOnly'):
            bx += badge(s, bx, 1.45, 'New app only', BRIGHT) + 0.15
        if sec.get('classicOnly'):
            bx += badge(s, bx, 1.45, 'Classic Android app only', GREY) + 0.15
        if pi == 0 and sec.get('summary'):
            text(s, bx, 1.45, 12.73 - bx - right, 0.5, sec['summary'], size=14, color=GREY, italic=True)
        write_paras(s, 0.6, top + 0.05, tw, 6.85 - top, page, size)
        x = 12.73 - right + 0.5
        # Later pages show the topic's next screenshots (if it has more), else the same ones again.
        page_imgs = shown
        if pi and extra:
            nxt = extra[:len(shown)]
            del extra[:len(nxt)]
            page_imgs = nxt + shown[len(nxt):]
        for f, cap in page_imgs:
            phone(s, f, x, 1.45, img_h, cap)
            x += img_w + 0.35
        footer(s, g)
    if extra:
        # More screenshots of the same topic, side by side.
        s = new_slide()
        text(s, 0.6, 0.35, 9, 0.35, g.upper(), size=12, bold=True, color=BRIGHT, font=HEAD)
        text(s, 0.6, 0.68, 12.1, 0.7, sec['title'] + ': more screens', size=28, bold=True, color=NAVY, font=HEAD)
        h2 = 5.0
        w2 = h2 * 720 / 1560
        n = len(extra)
        total = n * w2 + (n - 1) * 0.9
        x = (W - total) / 2
        for f, cap in extra:
            phone(s, f, x, 1.5, h2, cap)
            x += w2 + 0.9
        footer(s, g)


def closing_slide():
    s = new_slide(dark=True)
    box(s, 0, 0, 0.28, H, fill=YELLOW)
    text(s, 0.9, 2.2, 11, 1.0, 'Daily Work Log', size=48, bold=True, color=WHITE, font=HEAD)
    text(s, 0.9, 3.25, 11, 1.2, ['The whole day\'s work in one place: checklists, crew, photos, sheets and '
                                 'reports, saved on the phone as you go.'], size=22, color=PALE)
    text(s, 0.9, 4.8, 11, 0.5, 'Inside the app: Support → User manual has every topic in this guide, with search.',
         size=16, color=YELLOW)


# ---------- build ----------
# Work out where each part starts (title, overview, contents come first).
def slides_for(sec):
    imgs = [b for b in sec['blocks'] if b['type'] == 'image']
    paras = [p for b in sec['blocks'] for p in block_paras(b)]
    n_shown = min(2, len(imgs))
    right = (n_shown * 5.15 * 720 / 1560 + (n_shown - 1) * 0.35 + 0.5) if n_shown else 0
    _, pages = split_pages(paras, 12.13 - right, 4.85)
    left = len(imgs) - n_shown - (len(pages) - 1) * n_shown
    return len(pages) + (1 if left > 0 else 0)


starts, k = {}, 5
for g in groups:
    starts[g] = k
    k += 1 + sum(slides_for(x) for x in sections if x['group'] == g)

title_slide()
overview_slide()
video_slide()
contents_slide(starts)
for i, g in enumerate(groups):
    assert count[0] + 1 == starts[g], (g, count[0], starts[g])
    group_slide(i, g)
    for sec in sections:
        if sec['group'] == g:
            topic_slides(sec)
closing_slide()

prs.core_properties.title = 'Daily Work Log: complete guide'
prs.core_properties.author = 'Daily Work Log'
prs.save(OUT)
print(OUT, count[0], 'slides')
