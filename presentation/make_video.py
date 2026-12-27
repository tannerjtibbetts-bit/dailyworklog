# Turns the pictures from mobile/test_demo/demo_video_test.dart into the demo video: the app on a phone, a mouse
# pointer that moves to each button and clicks, and a caption for every step.
#   python3 presentation/make_video.py <frames folder> <out.mp4>
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

FR, OUT = sys.argv[1], sys.argv[2]
W, H, FPS = 1920, 1080, 30
NAVY, NAVY2 = (15, 26, 43), (23, 40, 66)
YELLOW, PALE, WHITE = (242, 194, 0), (169, 200, 234), (255, 255, 255)
FONT = '/usr/share/fonts/truetype/crosextra/Carlito-Regular.ttf'
BOLD = '/usr/share/fonts/truetype/crosextra/Carlito-Bold.ttf'

steps = json.load(open(os.path.join(FR, 'steps.json')))
PH_H = 990
PH_W = round(PH_H * 1080 / 2340)
PX, PY = 250, (H - PH_H) // 2  # phone screen position
SC = PH_H / 2340  # phone picture pixels -> video pixels

_img = {}


def screen(name):
    if name not in _img:
        _img[name] = Image.open(os.path.join(FR, name)).convert('RGB').resize((PH_W, PH_H), Image.LANCZOS)
    return _img[name]


def font(size, bold=False):
    return ImageFont.truetype(BOLD if bold else FONT, size)


def wrap(d, text, f, width):
    lines, cur = [], ''
    for w in text.split(' '):
        t = (cur + ' ' + w).strip()
        if cur and d.textlength(t, font=f) > width:
            lines.append(cur)
            cur = w
        else:
            cur = t
    lines.append(cur)
    return lines


def backdrop():
    bg = Image.new('RGB', (W, H), NAVY)
    d = ImageDraw.Draw(bg)
    for y in range(H):  # soft vertical gradient
        k = y / H
        d.line([(0, y), (W, y)], fill=tuple(int(NAVY[i] * (1 - k) + NAVY2[i] * k) for i in range(3)))
    d.rectangle([0, 0, 10, H], fill=YELLOW)
    # phone body
    d.rounded_rectangle([PX - 22, PY - 26, PX + PH_W + 22, PY + PH_H + 26], radius=58, fill=(8, 12, 20))
    d.rounded_rectangle([PX - 22, PY - 26, PX + PH_W + 22, PY + PH_H + 26], radius=58, outline=(60, 72, 92), width=3)
    d.text((W - 80, 60), 'DAILY WORK LOG', font=font(26, True), fill=YELLOW, anchor='ra')
    return bg


BASE = backdrop()
TX = PX + PH_W + 140
TW = W - TX - 110


def panel(i, caption):
    """The backdrop with this step's caption on the right."""
    im = BASE.copy()
    d = ImageDraw.Draw(im)
    d.text((TX, 300), f'STEP {i + 1} OF {len(steps)}', font=font(28, True), fill=PALE)
    f = font(58, True) if len(caption) < 90 else font(50, True)
    y = 360
    for ln in wrap(d, caption, f, TW):
        d.text((TX, y), ln, font=f, fill=WHITE)
        y += int(f.size * 1.22)
    # progress bar
    d.rounded_rectangle([TX, 900, TX + TW, 908], radius=4, fill=(45, 60, 85))
    d.rounded_rectangle([TX, 900, TX + int(TW * (i + 1) / len(steps)), 908], radius=4, fill=YELLOW)
    return im


ARROW = [(0, 0), (0, 34), (9, 26), (16, 42), (22, 39), (15, 24), (27, 24)]


def cursor(d, x, y, pressed=False):
    s = 1.35 * (0.9 if pressed else 1)
    pts = [(x + px * s, y + py * s) for px, py in ARROW]
    d.polygon([(px + 3, py + 3) for px, py in pts], fill=(0, 0, 0, 90))
    d.polygon(pts, fill=WHITE, outline=(0, 0, 0))
    d.line(pts + [pts[0]], fill=(0, 0, 0), width=2)


def ring(d, x, y, k):
    r = 14 + 40 * k
    a = int(230 * (1 - k))
    d.ellipse([x - r, y - r, x + r, y + r], outline=(242, 194, 0, a), width=6)


def ease(k):
    return k * k * (3 - 2 * k)


ff = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}',
                       '-r', str(FPS), '-i', '-', '-c:v', 'libx264', '-preset', 'medium', '-crf', '20',
                       '-pix_fmt', 'yuv420p', '-movflags', '+faststart', OUT], stdin=subprocess.PIPE)
n_frames = 0


def emit(img):
    global n_frames
    ff.stdin.write(img.tobytes())
    n_frames += 1


def frame(bg, shot, cur=None, pressed=False, ring_k=None):
    im = bg.copy()
    im.paste(shot, (PX, PY))
    if cur is not None:
        o = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(o)
        if ring_k is not None:
            ring(d, cur[0], cur[1], ring_k)
        cursor(d, cur[0], cur[1], pressed)
        im.paste(o, (0, 0), o)
    return im


# Opening card
title = BASE.copy()
d = ImageDraw.Draw(title)
d.text((TX, 380), 'Daily Work Log', font=font(96, True), fill=WHITE)
d.text((TX, 510), 'A quick tour of the app, step by step', font=font(44), fill=PALE)
first = screen(steps[0]['after'])
for _ in range(int(FPS * 3)):
    emit(frame(title, first))

pos = (PX + PH_W * 0.75, PY + PH_H * 0.6)
shown = first
for i, s in enumerate(steps):
    bg = panel(i, s['caption'])
    hold = max(2.4, min(5.0, len(s['caption']) * 0.055))
    before, after = screen(s['before']), screen(s['after'])
    if 'x' in s:
        tgt = (PX + s['x'] * SC, PY + s['y'] * SC)
        # caption + the screen before the click
        for _ in range(int(FPS * 0.5)):
            emit(frame(bg, before, pos))
        # move
        steps_n = int(FPS * 0.8)
        for k in range(1, steps_n + 1):
            e = ease(k / steps_n)
            emit(frame(bg, before, (pos[0] + (tgt[0] - pos[0]) * e, pos[1] + (tgt[1] - pos[1]) * e)))
        # click
        for k in range(int(FPS * 0.35)):
            emit(frame(bg, before, tgt, pressed=k < 5, ring_k=k / (FPS * 0.35)))
        pos = tgt
        cur_from = before
    else:
        cur_from = shown
    # change to the new screen
    fade = int(FPS * 0.3)
    for k in range(1, fade + 1):
        emit(frame(bg, Image.blend(cur_from, after, k / fade), pos))
    for _ in range(int(FPS * hold)):
        emit(frame(bg, after, pos))
    shown = after

# Closing card
end = BASE.copy()
d = ImageDraw.Draw(end)
d.text((TX, 360), 'Daily Work Log', font=font(96, True), fill=WHITE)
for j, ln in enumerate(['Checklists, crew, photos, day sheets and reports.', 'All on your phone, saved as you go.']):
    d.text((TX, 500 + j * 62), ln, font=font(44), fill=PALE)
d.text((TX, 680), 'Full guide in the app: Support → User manual', font=font(34, True), fill=YELLOW)
for _ in range(int(FPS * 4)):
    emit(frame(end, shown))

ff.stdin.close()
ff.wait()
print(OUT, f'{n_frames / FPS:.0f} s')
