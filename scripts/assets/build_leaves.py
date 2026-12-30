"""Composes foliage cards from ambientCG leaf scans (CC0).  python build_leaves.py <leaf dir> <out dir>"""
import sys, glob, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
SRC, OUT = sys.argv[1:3]; S = 1024
def leaves(d, boxes, rot=0):
    c = Image.open(glob.glob(f"{SRC}/{d}/*_Color.jpg")[0]).convert('RGB'); o = Image.open(glob.glob(f"{SRC}/{d}/*_Opacity.jpg")[0]).convert('L')
    c.putalpha(o); out = []
    for b in boxes:
        i = c.crop([int(v * c.size[0]) for v in b]); i = i.rotate(rot, expand=True) if rot else i; out.append(i.crop(i.getchannel('A').point(lambda a: 255 * (a > 40)).getbbox()))
    return out
def paste(im, lf, x, y, size, ang, shade):
    r = size / lf.size[1]; l = lf.resize((max(2, int(lf.size[0] * r)), int(size)), Image.LANCZOS)
    a = np.asarray(l, float).copy(); a[..., :3] = (a[..., :3] * shade).clip(0, 255); l = Image.fromarray(a.astype('u1'))
    pad = Image.new('RGBA', (int(size * 2.1),) * 2); pad.paste(l, (pad.size[0] // 2 - l.size[0] // 2, pad.size[1] // 2 - l.size[1])); l = pad.rotate(-ang, Image.BICUBIC)
    im.alpha_composite(l, (max(0, int(x - l.size[0] / 2)), max(0, int(y - l.size[1] / 2)))) if 0 <= x - l.size[0] / 2 and 0 <= y - l.size[1] / 2 else None
def finish(im, name):
    # Bleed colour under the transparent area so mipmaps stay leaf-coloured.
    a = np.asarray(im, float); rgb, al = a[..., :3], a[..., 3:] / 255
    b = im.copy()
    for r in (3, 9, 27, 81):
        p = Image.fromarray(np.dstack([rgb * al, al * 255]).astype('u1')).filter(ImageFilter.GaussianBlur(r)); q = np.asarray(p, float); f = q[..., :3] / np.maximum(q[..., 3:] / 255, 1e-3)
        m = (al < .02) & (q[..., 3:] > 2); rgb = np.where(m, f.clip(0, 255), rgb); al = np.where(m, .02, al)
    mean = rgb[al[..., 0] > .5].mean(0); rgb = np.where(al < .015, mean, rgb)
    Image.fromarray(np.dstack([rgb, a[..., 3]]).astype('u1')).save(f"{OUT}/leaf_{name}.png", optimize=True)
g3 = [(c / 3, r / 2, (c + 1) / 3, (r + 1) / 2) for r in range(2) for c in range(3)]
def twig(sets, n, lo, hi, name, seed):
    random.seed(seed); im = Image.new('RGBA', (S, S)); d = ImageDraw.Draw(im)
    stems = [((512, 1000), (512 + random.uniform(-60, 60), 160))] + [((512, y), (512 + s * random.uniform(260, 380), y - random.uniform(140, 260))) for y, s in ((860, 1), (740, -1), (620, 1), (500, -1), (400, 1), (320, -1))]
    for a, b in stems: d.line([a, b], fill=(74, 58, 38, 255), width=7)
    pts = []
    for a, b in stems:
        for k in range(n // len(stems)):
            t = random.uniform(.15, 1); ang = math.degrees(math.atan2(b[0] - a[0], a[1] - b[1])) + random.choice((-1, 1)) * random.uniform(15, 75)
            pts.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, ang))
    for i, (x, y, ang) in enumerate(pts): paste(im, random.choice(sets), min(max(x, 170), S - 170), min(max(y, 170), S - 100), random.uniform(lo, hi), ang, .62 + .5 * i / len(pts))
    finish(im, name)
elm = leaves('014', g3); beech = leaves('022', g3)
twig(elm, 120, 105, 165, 'broad', 1); twig(beech, 210, 50, 80, 'small', 4)
fir = leaves('019', [(0, .28, .95, .62), (0, .62, .95, 1)], 90)
im = Image.new('RGBA', (S, S)); random.seed(2)
for i, (x, y, a, s) in enumerate([(512, 980, 0, 900), (512, 800, 52, 430), (512, 800, -52, 430), (512, 620, 50, 400), (512, 620, -50, 400), (512, 440, 45, 330), (512, 440, -45, 330), (512, 280, 30, 240), (512, 280, -30, 240)]):
    lf = fir[i % 2]; r = s / lf.size[1]; l = lf.resize((int(lf.size[0] * r), int(s)), Image.LANCZOS); pad = Image.new('RGBA', (int(s * 2.1),) * 2); pad.paste(l, (pad.size[0] // 2 - l.size[0] // 2, pad.size[1] // 2 - l.size[1])); l = pad.rotate(-a, Image.BICUBIC)
    big = Image.new('RGBA', (S * 3, S * 3)); big.paste(l, (int(S + x - l.size[0] / 2), int(S + y - l.size[1] / 2))); im.alpha_composite(big.crop((S, S, 2 * S, 2 * S)))
finish(im, 'fir')
im = Image.new('RGBA', (S, S)); d = ImageDraw.Draw(im); random.seed(3); d.line([(512, 1020), (512, 20)], fill=(120, 118, 60, 255), width=12)
for k in range(64):
    y = 960 - k * 14.6; L = 430 * math.sin(math.pi * min(1, .16 + k / 64 * .86)) ** .6
    for s in (-1, 1):
        g = random.uniform(.75, 1.15); c = (int(62 * g), int(98 * g), int(38 * g), 255); y2 = y - L * .62 + random.uniform(-14, 14); x2 = 512 + s * L
        d.polygon([(512, y + 7), (512 + s * L * .45, (y + y2) / 2 - 16), (x2, y2), (512 + s * L * .45, (y + y2) / 2 + 2), (512, y - 7)], fill=c)
finish(im, 'palm')
im = Image.new('RGBA', (S, S)); d = ImageDraw.Draw(im); random.seed(5)
for k in range(150):
    x = random.gauss(512, 150); h = random.uniform(380, 900); b = random.uniform(-1, 1) * 260 + (x - 512) * .7; g = random.uniform(.6, 1.2); c = (int(92 * g), int(112 * g), int(48 * g), 255); w = random.uniform(5, 10); p = []
    for i in range(9): t = i / 8; p.append((x + b * t * t, 1020 - h * t, w * (1 - t)))
    d.polygon([(a - c2, y) for a, y, c2 in p] + [(a + c2, y) for a, y, c2 in reversed(p)], fill=c)
finish(im, 'grass')
