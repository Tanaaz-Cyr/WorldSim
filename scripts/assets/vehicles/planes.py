"""Aircraft at their true size: nose along +z, wheels on y = 0."""
import numpy as np
from forge import *
from cars import wheel
WPAINT = pal(CAR, (.74, .75, .76)); BELLY = pal(CAR, (.42, .44, .46)); WGREY = pal(CAR, (.40, .42, .44)); POL = pal(METAL, (.58, .59, .60)); SEAM = pal(PAINT, (.22, .23, .24)); BLADE = pal(METAL, (.13, .13, .14)); FAB = pal(CAR, (.40, .33, .18)); REDN = pal(EMIS, (1, .03, .02), 6); GRNN = pal(EMIS, (.03, .9, .2), 6); STROBE = pal(EMIS, (1, 1, 1), 6); WINC = pal(GLASS, (.02, .024, .028))
def foil(n, t, camber=.02):
    """Aerofoil points once round from the trailing edge over the top: (fraction from the leading edge, height / chord)."""
    b = np.linspace(0, np.pi, n); x = (1 + np.cos(b)) / 2; y = 5 * t * (.2969 * np.sqrt(x) - .126 * x - .3516 * x ** 2 + .2843 * x ** 3 - .1036 * x ** 4); c = camber * 4 * x * (1 - x); return np.r_[x, x[::-1][1:-1]], np.r_[c + y, (c - y)[::-1][1:-1]]
def wing(secs, q, label, n=None, sub=1.0):
    """Skin through sections (x, y, z of the leading edge, chord, thickness, twist); thickness stands square to the span."""
    S = np.array([tuple(s) + (0,) * (6 - len(s)) for s in secs], float); t = np.r_[0, np.cumsum(np.hypot(np.diff(S[:, 0]), np.diff(S[:, 1])))]; L = t[-1]; m = max(len(S), int((18, 9, 4)[q] * sub)); T = np.unique(np.r_[np.linspace(0, L, m), t]); F = np.stack([np.interp(T, t, S[:, k]) for k in range(6)], 1); n = n or (14, 8, 5)[q]; G = []; d = np.gradient(F[:, :2], T, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True)
    for f, (dx, dy) in zip(F, d): a, h = foil(n, f[4]); z = f[2] - a * f[3]; h = h * f[3] - (a - .3) * f[3] * np.sin(f[5]); G.append(np.stack([f[0] - dy * h, f[1] + dx * h, z], 1))
    o = sheet(G, label, closed=True); nn = o.A[..., 3:6]; w = Soup(o.A, o.L); c = np.array(G).mean(1); mm = o.A.mean(1); i = np.argmin(((mm[:, None, :3] - c[None]) ** 2).sum(-1), 1); w.A[..., 3:6] *= np.sign((((mm[:, :3] - c[i]) * [1, 1, .05]) * mm[:, 3:6]).sum(1).mean()); tip = flat(G[-1], label); tip2 = flat(G[-1][::-1], label); out = np.array([d[-1][0], d[-1][1], 0]); return w.add(tip if tip.A[0, 0, 3:6] @ out > 0 else tip2)
def part_of(secs):
    S = np.array([tuple(s)[:4] for s in secs], float); return lambda x: np.interp(x, S[:, 0], S[:, 2]), lambda x: np.interp(x, S[:, 0], S[:, 3])
def flaps(w, secs, q, panels, edge=.72, nose=True, spoil=None):
    """Control-surface gaps and a polished leading edge."""
    if q == 2: return w
    le, ch = part_of(secs); fr = lambda v: (le(v[:, 0]) - v[:, 2]) / ch(v[:, 0])
    if nose: w.paint(lambda v: (.055 - fr(v)) * ch(v[:, 0]), POL)
    if q == 0:
        for a, b in panels: w.line(lambda v: np.minimum((fr(v) - edge) * ch(v[:, 0]), np.minimum(v[:, 0] - a, b - v[:, 0])), .045, SEAM, lambda m: (fr(m) < .995) & (m[:, 0] > a - 1) & (m[:, 0] < b + 1))
        if spoil: a, b = spoil; w.line(lambda v: np.minimum(np.minimum((fr(v) - .60) * ch(v[:, 0]), (edge - .01 - fr(v)) * ch(v[:, 0])), np.minimum(v[:, 0] - a, b - v[:, 0])), .03, SEAM, lambda m: (m[:, 4] > .3) & (m[:, 0] > a - 1) & (m[:, 0] < b + 1))
    return w
class Hull:
    """Round fuselage. u runs back from the nose."""
    def __init__(s, q, L, R, cy, ln, lt, *, ry=None, drop=.30, up=.75, label=WPAINT, grow=None, sharp=.55, endr=.10):
        s.q, s.L, s.R, s.cy, s.ry, s.ln, s.lt = q, L, R, cy, ry or R, ln, lt; Z = s.Z = L / 2; n = (44, 24, 12)[q]; a = (40, 20, 12)[q]; U = np.unique(np.r_[ln * (1 - np.cos(np.linspace(.04, np.pi / 2, n // 2))), np.linspace(ln, L - lt, max(2, n // 5)), L - lt + lt * np.linspace(0, 1, n // 3) ** .9]); s.drop, s.up, s.grow, s.sharp, s.endr = drop, up, grow, sharp, endr
        th = np.linspace(0, 2 * np.pi, a, endpoint=False); G = [s.ring(u, th) for u in U]; s.b = sheet(G, label, closed=True, flip=False); m = s.b.A.mean(1); s.b.A[..., 3:6] *= np.sign((m[:, 0] * m[:, 3]).mean()); s.b.add(flat(G[-1], label) if flat(G[-1], label).A[0, 0, 5] < 0 else flat(G[-1][::-1], label)).add(flat(G[0], label) if flat(G[0], label).A[0, 0, 5] > 0 else flat(G[0][::-1], label)); s.x = Soup(); s.half = Soup()
    def dims(s, u):
        k = 1 - (1 - np.clip(u / s.ln, 0, 1)) ** 2; f = k ** s.sharp; t = np.clip((u - s.L + s.lt) / s.lt, 0, 1); g = 1 - (1 - s.endr) * t ** 1.55; r = s.R * f * g; ry = s.ry * f * g; c = s.cy - s.drop * s.ry * (1 - k) + s.up * s.ry * (1 - g); return r, ry, c
    def ring(s, u, th):
        r, ry, c = s.dims(u); y = np.cos(th) * ry; x = np.sin(th) * r
        if s.grow: y = y + s.grow(u) * np.clip(np.cos(th), 0, 1) ** .8; x = x * (1 - .12 * np.clip(s.grow(u) / s.ry, 0, 1) * np.clip(np.cos(th), 0, 1))
        return np.stack([x, c + y, np.full(len(th), s.Z - u)], 1)
    def skin(s, u, y):
        """Point and outward direction on the right-hand side at station u and height y."""
        th = np.linspace(0, np.pi, 200); P = s.ring(u, th); i = np.argmin(np.abs(P[:, 1] - y)); i = min(max(i, 1), 198); t = P[i + 1] - P[i - 1]; n = np.array([-t[1], t[0], 0]); n *= np.sign(n[0] if abs(n[0]) > 1e-6 else 1) / np.linalg.norm(n); return P[i], n
    def windows(s, us, y, w=.25, h=.36, label=WINC, rim=True):
        n = (10, 6, 4)[s.q]
        if s.q == 2:      # far away the row reads as one dark line
            for a, b in zip(us[:-1:12], list(us[12::12]) + [us[-1]]): (p, n1), (p2, _) = s.skin(a, y), s.skin(b, y); d = np.array([0, h * .33, 0]); q = flat([p + n1 * .02 - d, p2 + n1 * .02 - d, p2 + n1 * .02 + d, p + n1 * .02 + d], label); s.half.add(q if q.A[0, 0, 3] > 0 else flat([p + n1 * .02 + d, p2 + n1 * .02 + d, p2 + n1 * .02 - d, p + n1 * .02 - d], label))
            return s
        a = np.linspace(0, 2 * np.pi, n, endpoint=False) + np.pi / n
        for u in us:
            p, d = s.skin(u, y); up = np.array([-d[1], d[0], 0]); f = np.array([0, 0, -1.])
            for k, l, o in (((1.22, POL, .006),) if rim and s.q == 0 else ()) + ((1, label, .012),): P = [p + d * o + f * np.sign(np.cos(t)) * abs(np.cos(t)) ** .7 * w / 2 * k + up * np.sign(np.sin(t)) * abs(np.sin(t)) ** .7 * h / 2 * k for t in a]; q = flat(P, l); s.half.add(q if q.A[0, 0, 3:6] @ d > 0 else flat(P[::-1], l))
        return s
    def door(s, u, y0, y1, w=.86):
        if s.q == 0: f = poly([(u - w / 2, y0), (u + w / 2, y0), (u + w / 2, y1), (u - w / 2, y1)], .14); s.b.line(lambda v: f(s.Z - v[:, 2], v[:, 1]), .035, SEAM, lambda m: np.abs(m[:, 3]) > .4); s.windows([u], y0 + (y1 - y0) * .68, .18, .26)
        return s
    def cockpit(s, y0, y1, u1, posts=(0, .62, 1.12), eye=True, lab=WINC, u0=0):
        uu = lambda v: s.Z - v[:, 2]; f = lambda v: smin(.05, v[:, 1] - y0 - .25 * np.clip(uu(v) - u1 + 1.2, 0, 1) * .5, y1 - v[:, 1], u1 - uu(v), uu(v) - u0); gate = lambda m: (s.Z - m[:, 2] < u1 + .6) & (m[:, 1] > y0 - .4)
        if eye: s.b.paint(lambda v: f(v) + .09, GLOSS, gate)
        s.b.paint(f, lab, gate)
        if s.q < 2:
            for p in posts: s.b.paint(lambda v: np.minimum(.035 - np.abs((np.arctan2(np.abs(v[:, 0]), np.maximum(v[:, 1] - s.dims(uu(v))[2], .05)) - p)) * .9, f(v) + .05), GLOSS if eye else label_of(s), lambda m: gate(m) & (m[:, 1] > y0 - .05))
        return s
    def belly(s, f, lab): s.b.paint(f, lab); return s
def label_of(h): return h.b.L[0]
def body_sign(o, want): return o
def nacelle(q, x, y, z, R, Ln, label=WPAINT, core=True, spin=True, lip=POL, chev=False):
    """A turbofan hanging at (x, y), its intake at z."""
    n = (40, 20, 10)[q]; o = lathe([(-Ln, R * .70), (-Ln * .78, R * .84), (-Ln * .5, R * .965), (-Ln * .28, R), (-Ln * .10, R * .965)], n, label, sharp=False).add(lathe([(-Ln * .10, R * .965), (-Ln * .03, R * .915), (0, R * .86), (-Ln * .02, R * .80)], n, lip, sharp=False)).add(lathe([(-Ln * .02, R * .80), (-Ln * .15, R * .79), (-Ln * .36, R * .82)], n, GREY, sharp=False)).add(lathe([(-Ln * .9, R * .62), (-Ln, R * .68), (-Ln, R * .70)], n, DKMETAL))
    o.add(lathe([(-Ln * .36, R * .82), (-Ln * .36, 0)], n, BLACK) if False else flat([(np.cos(a) * R * .82, np.sin(a) * R * .82, -Ln * .36) for a in np.linspace(0, 2 * np.pi, n, endpoint=False)], BLACK))
    o.add(lathe([(-Ln * .86, R * .2), (-Ln * .85, R * .62)], n, BLACK)) if q < 2 else None
    if core: o.add(lathe([(-Ln * 1.28, R * .34), (-Ln * 1.0, R * .46), (-Ln * .84, R * .54)], n, STEEL, sharp=False)).add(lathe([(-Ln * 1.5, 0), (-Ln * 1.35, R * .14), (-Ln * 1.2, R * .24)], n, DKMETAL, sharp=False)).add(lathe([(-Ln * 1.27, .05), (-Ln * 1.27, R * .33)], n, BLACK))
    o = o.move(x, y, z); f = Soup(); zz = -Ln * .30
    if q < 2:
        k = 22 if q == 0 else 14
        for i in range(k):
            a = i / k * 2 * np.pi; r = np.linspace(R * .22, R * .80, 5 if q == 0 else 3); tw = np.linspace(.45, 1.05, len(r)); c = np.linspace(.075, .125, len(r)) * R * (1 if q == 0 else 1.4); sw = np.linspace(0, .22, len(r)) ** 1.5; G = []
            for rr, t, cc, w in zip(r, tw, c, sw): e = np.array([np.cos(a + w), np.sin(a + w), 0]); g = np.array([-np.sin(a + w), np.cos(a + w), 0]); d = g * np.sin(t) * cc + np.array([0, 0, 1]) * np.cos(t) * cc; G.append([e * rr - d, e * rr + d])
            b = sheet(G, BLADE); b.A[..., 3:6] *= np.sign(b.A[..., 5].mean()); f.add(b)
        f.add(lathe([(-.10 * R, R * .24), (R * .05, R * .20), (R * .22, R * .09), (R * .27, 0)], 20, GLOSS, sharp=False)); t = np.linspace(0, 4.5, 12)
        if q == 0: f.add(sheet([[(np.cos(v) * rr, np.sin(v) * rr, h) for rr, h in (((.06 + .03 * v) * R * k2 + .004, (.262 - .045 * v) * R + .012) for k2 in (1, 1.35))] for v in t], WHITE)); m = f.A[-22:]; m[..., 3:6] *= np.sign(m[..., 5].mean())
        f = f.move(x, y, z + zz + .05); f.moves(2, x, y, z)
    return o + f
def pylon(x, y0, y1, z0, z1, rake, w=.18, label=WPAINT): return loft([[(x - w / 2 * k, y, z1 - r + 0), (x, y, z1 - r + .25), (x + w / 2 * k, y, z1 - r), (x + w / 2 * k, y, z0 - r * .2), (x, y, z0 - r * .2 - .5), (x - w / 2 * k, y, z0 - r * .2)] for y, r, k in ((y0, 0, 1), (y1, rake, 1.2))], label)
def prop(q, x, y, z, D, blades=4, w=.24, label=BLACK, tips=True, spin=ALU, sr=.24, sl=.55):
    f = Soup()
    for i in range(blades):
        a = i / blades * 2 * np.pi; r = np.linspace(sr * .7, D / 2, (8, 5, 3)[q]); G = []
        for rr in r: t = .95 - .65 * rr / (D / 2); cc = w / 2 * (np.sin(np.clip((rr / (D / 2)) * .82 + .16, 0, 1) * np.pi) ** .6 + .12); e = np.array([np.cos(a), np.sin(a), 0]); g = np.array([-np.sin(a), np.cos(a), 0]); d = g * np.cos(t) * cc + np.array([0, 0, 1]) * np.sin(t) * cc; nn = np.cross(e, d / cc) * .03; G.append([e * rr - d, e * rr + nn, e * rr + d, e * rr - nn])
        f.add(loft(G, label, caps=False)); f.add(loft([G[-1], [p * 1.0 + np.array([np.cos(a), np.sin(a), 0]) * .10 for p in np.array(G[-1])]], YELLOW)) if tips and q < 2 else None
    f.add(lathe([(-.18, sr), (.05, sr), (sl * .5, sr * .78), (sl * .85, sr * .36), (sl, 0)], (20, 12, 8)[q], spin, sharp=False)); f = f.move(x, y, z); f.moves(2, x, y, z); return f
def radial(q, x, y, z, R, Ln, label, back=True):
    """Radial engine cowling with its cylinders behind the ring; z at the front."""
    n = (32, 16, 10)[q]; o = lathe([(-Ln, R * .25), (-Ln * .7, R * .72), (-1.1, R * .98), (-.45, R), (-.1, R * .95), (0, R * .86), (-.08, R * .80)], n, label, sharp=False).add(lathe([(-.08, R * .80), (-.6, R * .80)], n, BLACK)).add(flat([(np.cos(a) * R * .8, np.sin(a) * R * .8, -.55) for a in np.linspace(0, 2 * np.pi, n, endpoint=False)], BLACK))
    if q < 2: [o.add(tube([(np.cos(a) * R * .25, np.sin(a) * R * .25, -.35), (np.cos(a) * R * .76, np.sin(a) * R * .76, -.35)], R * .13, DKMETAL, 8)) for a in np.linspace(0, 2 * np.pi, 9, endpoint=False)]; o.add(ball((0, 0, -.3), (R * .32, R * .32, .2), ALU, 12, 8))
    return o.move(x, y, z)
def gear(q, x, y1, z, r, w, rows=1, twin=.0, strut=.14, doors=True, lean=0):
    """A leg at x with its wheels; `rows` pairs one behind the other."""
    o = tube([(x - lean, y1, z), (x, r, z)], strut, ALU, 8).add(tube([(x - lean * .4, y1 * .75, z + .8 * r + .5), (x, r * 1.6, z)], strut * .45, STEEL, 6)); zs = (np.arange(rows) - (rows - 1) / 2) * r * 2.35
    if rows > 1: o.add(tube([(x, r, z + zs[0]), (x, r, z + zs[-1])], strut * .8, ALU, 8))
    for zz in zs:
        if twin: o.add(tube([(x - twin, r, z + zz), (x + twin, r, z + zz)], strut * .6, STEEL, 6)).add(wheel(x + twin / 2 + w / 2 + .05, z + zz, r, w, 'truck', max(q, 1))); k = wheel(-(x - twin / 2 - w / 2 - .05), z + zz, r, w, 'truck', max(q, 1)).mirror(); o.add(k)
        else: o.add(wheel(x + w / 2, z + zz, r, w, 'truck', max(q, 1)))
    if doors: o.add(box(x + twin * .5 + w + .08, x + twin * .5 + w + .12, r * 2 + .1, y1, z - r, z + r, WPAINT)) if x > .5 else None
    o.moves(1); return o
def lights(o, x, y, z): return o.add(ball((x, y, z), (.12, .08, .2), GRNN, 8, 5))
def livery(h, kind):
    """Generic schemes, none of them any real airline's."""
    Z, cy, R = h.Z, h.cy, h.ry; u = lambda v: Z - v[:, 2]
    if kind in ('tail', 'sweep', 'belly'): h.b.paint(lambda v: cy - R * .52 - v[:, 1], BELLY)
    if kind == 'sweep': f = curve([(0, -9), (h.L - h.lt * 1.35, cy - R * 1.2), (h.L - h.lt * .7, cy + R * .6), (h.L - h.lt * .45, cy + R * 2.5), (h.L + 1, cy + R * 4)]); h.b.paint(lambda v: (f(u(v)) - v[:, 1]) * .5, OWN, lambda m: Z - m[:, 2] > h.L - h.lt * 1.6)
    if kind == 'full': h.b.L[h.b.L == WPAINT] = OWN; h.b.paint(lambda v: cy - R * .6 - v[:, 1], BELLY)
    if kind == 'belly': h.b.paint(lambda v: cy - R * .30 - v[:, 1], OWN)
    if kind == 'line': h.b.paint(lambda v: np.minimum(v[:, 1] - cy + R * .02, cy + R * .40 - v[:, 1] - .0 * u(v)), OWN); h.b.paint(lambda v: cy - R * .02 - v[:, 1], POL)
    if kind == 'bare': h.b.L[h.b.L == WPAINT] = POL; h.b.paint(lambda v: np.minimum(v[:, 1] - cy - R * .02, cy + R * .14 - v[:, 1]), OWN)
def jet(q, L, R, cy, span, *, ry=None, ln=None, lt=None, root, tip, mid=None, sweep, dih=.10, wz, wy=None, winglet=0, eng=(), engR=1, engL=3, tail=(6, 4, 2), stab=(6, 3.5, 1.4), ttail=False, rows=((None, None),), pitch=.53, scheme='tail', gearm=(2.9, .55, .4, 1), gearn=(.38, .26), gz=None, cock=None, grow=None, aft=None, upper=None, skip=None, freight=False, trijet=False, body2=None, drop=.30, fint=.10):
    """An airliner. root/tip: chords; sweep: metres the tip's leading edge lies behind the root's; wz: leading edge root behind the nose."""
    ry = ry or R; ln = ln or R * 2.3; lt = lt or R * 6.2; h = Hull(q, L, R, cy, ln, lt, ry=ry, grow=grow, drop=drop); Z = L / 2; yb = cy + ry * .18; cb = cock or (cy + ry * .26, cy + ry * .60, R * 1.55); livery(h, scheme); h.cockpit(*cb); wy = wy if wy is not None else cy - ry * .55
    for y, skipu in rows:
        if freight or y is not None and y < 0: continue
        y = yb if y is None else y; us = np.arange(ln * 1.15 + .6, L - lt * .74, pitch); us = np.array([u for u in us if not any(abs(u - d) < .75 for d in (ln * 1.15 + .2, L - lt * .80, wz + root * .45))]); h.windows(us, y)
    for u in (ln * 1.15 + .2, L - lt * .80): h.door(u, yb - .95, yb + .62)
    if upper: y, a, b = upper; h.windows(np.arange(a, b, pitch), y)
    if freight: f = poly([(ln * 1.5, yb - .9), (ln * 1.5 + 3.6, yb - .9), (ln * 1.5 + 3.6, yb + 1.5), (ln * 1.5, yb + 1.5)], .15); h.b.line(lambda v: f(Z - v[:, 2], v[:, 1]), .05, SEAM, lambda m: m[:, 3] > .3) if q == 0 else None
    sx = span / 2; ky = sx * .36; kc = mid or root * .62; secs = [(0, wy, Z - wz + sweep * .0, root * 1.08, .13, .05), (R * .9, wy + .02, Z - wz - sweep * (R * .9 / sx) * 1.0, root, .13, .04), (ky, wy + dih * ky, Z - wz - sweep * ky / sx, kc, .115, .02), (sx, wy + dih * sx * 1.12, Z - wz - sweep, tip, .10, -.02)]; base = list(secs)
    if winglet: x, y, z, c = secs[-1][:4]; secs += [(x + winglet * .22, y + winglet * .10, z - winglet * .16, c * .86, .09), (x + winglet * .42, y + winglet * .42, z - winglet * .42, c * .66, .08), (x + winglet * .55, y + winglet, z - winglet * .95, c * .36, .08)]
    w = wing(secs, q, WGREY); flaps(w, base, q, ((R * 1.05, ky - .1), (ky + .05, sx * .68), (sx * .72, sx * .95)), spoil=(ky, sx * .66))
    if winglet: w.paint(lambda v: v[:, 1] - base[-1][1] - winglet * .2, OWN, lambda m: m[:, 0] > sx)
    lights(w, sx + (winglet * .25 if winglet else .02), base[-1][1] + .02, base[-1][2] - .15); h.half.add(w); Y = lambda x: np.interp(x, [s[0] for s in base], [s[1] for s in base]); LE = lambda x: np.interp(x, [s[0] for s in base], [s[2] for s in base]); CH = lambda x: np.interp(x, [s[0] for s in base], [s[3] for s in base])
    if q < 2: [h.half.add(ball((x, Y(x) - CH(x) * .055, LE(x) - CH(x) * .86), (CH(x) * .035 + .06, CH(x) * .055 + .05, CH(x) * .30), WGREY, 10, 8)) for x in (ky * .72, ky * 1.25, sx * .55, sx * .66)]
    for x in eng: z = LE(x) + engL * .78; y = Y(x) - engR * 1.12 - CH(x) * .05; h.half.add(nacelle(q, x, y, z, engR, engL, OWN if scheme in ('sweep', 'full') else WPAINT)).add(pylon(x, y + engR * .86, Y(x) + .02, LE(x) - CH(x) * .5, z - engL * .28, engL * .62))
    if q < 2: f = [[(np.sin(a) * (R * .80 * k + .1), wy + .1 - np.cos(a) * ry * .62 * k, zz) for a in np.linspace(0, np.pi * .62, 9)] for zz, k in zip(np.linspace(Z - wz + root * .28, Z - wz - root * 1.45, 11), np.sin(np.linspace(.12, np.pi - .12, 11)) ** .55)]; o = sheet(f, BELLY); o.A[..., 3:6] *= np.sign((o.A.mean(1)[:, 0] * o.A.mean(1)[:, 3]).mean()); h.half.add(o)
    fh, fr, ft = tail; r0, ry0, c0 = h.dims(L - lt * .55); fy = c0 + ry0 * .7; fz = -Z + fr * 1.08 + (.0 if not aft else .1); fs = [(0, fy, fz, fr * 1.25, fint), (0, fy + fh * .10, fz - fh * .16, fr, fint), (0, fy + fh, fz - fh * .86, ft, fint * .9)]; fin = vfin(fs, q, OWN); h.x.add(fin)
    sh, sr, st = stab; sy = fy + fh * .97 if ttail else h.dims(L - lt * .28)[2] + .1; sz = fz - fh * .80 if ttail else -Z + sr * 1.32; ss_ = [(0, sy, sz, sr * 1.05, .09), (sh, sy + sh * (.0 if ttail else .11), sz - sh * .62, st, .08)]; t = wing(ss_, q, WGREY if not ttail else OWN, sub=.7); flaps(t, ss_, q, ((.4 if ttail else max(.6, r0 * .5), sh * .94),)); h.half.add(t)
    if aft: ax, ay, az = aft; z = -Z + az; h.half.add(nacelle(q, ax, ay, z, engR, engL, OWN if scheme in ('sweep', 'full') else WPAINT)).add(loft([[(R * .5, ay - .12, zz), (ax - engR * .8, ay - .10, zz), (ax - engR * .8, ay + .10, zz), (R * .5, ay + .12, zz)] for zz in (z - engL * .25, z - engL * .85)], WPAINT))
    if trijet: z = fz - fh * .02; y = fy + fh * .20 + engR * .4; h.x.add(nacelle(q, 0, y, z + 1.0, engR, engL * 1.55, OWN))
    gz = gz or wz + root * .74; x, rr, wd, rw = gearm; h.half.add(gear(q, x, wy + .1, Z - gz, rr, wd, rw, twin=wd * 1.5)); rn, wn = gearn; n = gear(q, 0, cy - ry * .8, Z - ln * 1.02, rn, wn, 1, twin=wn * 1.1, strut=.10); h.x.add(n)
    if body2: h.half.add(gear(q, body2, wy + .1, Z - gz - rr * 3.2, rr, wd, rw, twin=wd * 1.5))
    h.x.add(ball((0, cy + ry + (grow(wz + root * .4) if grow else 0), Z - wz - root * .4), (.1, .12, .2), REDN, 8, 5)); return h.b + h.x + h.half.both()
def vfin(fs, q, label):
    """An upright surface: a wing turned on its side."""
    o = wing([(y, 0, z, c, t) for _, y, z, c, t in fs], q, label, sub=.7); flaps(o, [(y, 0, z, c, t) for _, y, z, c, t in fs], q, ((fs[0][1] + (fs[-1][1] - fs[0][1]) * .14, fs[-1][1] * .985),), edge=.70, nose=True); A = o.A; X = A[..., 0].copy(); A[..., 0] = A[..., 1]; A[..., 1] = X; X = A[..., 3].copy(); A[..., 3] = A[..., 4]; A[..., 4] = X; return Soup(A[:, ::-1].copy(), o.L, o.U)
PLANES = {}
def add(name, f, **o): PLANES[name] = lambda q: made(f, q, o)
def made(f, q, o): Soup.fine = (.10, .3, 1.2)[q]; return f(q, **o)
# ---- airliners
NB = dict(L=39.5, R=1.97, ry=2.03, cy=3.35, span=34.6, root=7.4, tip=1.5, mid=4.5, sweep=8.6, dih=.10, wz=12.2, winglet=2.3, eng=(4.95,), engR=1.03, engL=3.3, tail=(7.0, 6.2, 2.2), stab=(7.1, 4.4, 1.5), gearm=(2.75, .56, .40, 1), gearn=(.36, .22))
add('narrowbody', jet, **NB); add('narrowlong', jet, **dict(NB, L=44.5, wz=14.6, scheme='sweep', winglet=1.5, engR=1.18, engL=3.6, cy=3.5, gearm=(2.75, .58, .42, 1)))
add('narrowshort', jet, **dict(NB, L=33.8, wz=10.2, scheme='full', winglet=2.0, tail=(7.3, 6.2, 2.2)))
add('widebody', jet, L=66.8, R=2.98, ry=3.05, cy=5.35, span=60.5, root=13.2, tip=2.1, mid=7.6, sweep=17.2, dih=.095, wz=20.6, winglet=3.0, eng=(9.7,), engR=1.86, engL=5.4, tail=(9.6, 9.4, 3.4), stab=(9.7, 6.6, 2.1), gearm=(5.3, .70, .52, 2), gearn=(.53, .38), scheme='sweep')
add('widelong', jet, L=73.9, R=3.1, ry=3.1, cy=5.6, span=64.0, root=14.2, tip=1.6, mid=8.2, sweep=19.5, dih=.09, wz=23.0, winglet=0, eng=(9.9,), engR=2.0, engL=6.0, tail=(10.0, 9.8, 3.4), stab=(10.7, 7.4, 2.3), gearm=(5.5, .68, .52, 3), gearn=(.54, .38), scheme='tail')
add('quadjet', jet, L=63.7, R=2.82, ry=2.85, cy=5.2, span=58.5, root=11.8, tip=2.2, mid=6.8, sweep=17.6, dih=.10, wz=19.4, winglet=2.3, eng=(9.3, 19.2), engR=1.20, engL=4.3, tail=(8.8, 8.6, 3.2), stab=(9.4, 6.4, 2.2), gearm=(5.0, .66, .48, 2), gearn=(.5, .36), scheme='belly')
add('jumbo', jet, L=70.6, R=3.25, ry=3.35, cy=5.55, span=63.0, root=14.8, tip=2.6, mid=8.3, sweep=21.5, dih=.11, wz=20.0, winglet=2.1, eng=(11.7, 20.8), engR=1.35, engL=4.7, tail=(10.4, 11.4, 4.0), stab=(10.8, 8.0, 2.4), gearm=(5.2, .62, .46, 2), body2=1.9, gearn=(.62, .42), scheme='line', ln=8.0, cock=(8.55, 9.15, 5.2, (0, .5, .95)), grow=lambda u: 2.0 * ss(1.6, 6.0, u) * (1 - ss(17, 27, u)), upper=(8.55, 8.2, 19.5))
add('superjumbo', jet, L=72.7, R=3.57, ry=4.2, cy=6.5, span=78.0, root=17.5, tip=3.0, mid=10.8, sweep=24.5, dih=.10, wz=20.2, winglet=1.6, eng=(14.7, 25.6), engR=1.72, engL=5.4, tail=(14.0, 13.0, 4.8), stab=(14.6, 10.5, 3.4), gearm=(6.2, .70, .53, 2), body2=2.5, gearn=(.62, .45), scheme='sweep', ln=8.6, rows=((5.9, None), (8.5, None)), cock=(6.75, 7.55, 4.3), lt=27)
add('freighter', jet, L=58.5, R=3.0, ry=3.05, cy=5.3, span=50.0, root=12.0, tip=2.4, mid=7.2, sweep=15.2, dih=.10, wz=20.5, winglet=2.0, eng=(8.4,), engR=1.35, engL=4.6, tail=(9.6, 8.6, 3.4), stab=(9.0, 6.4, 2.4), gearm=(5.3, .66, .5, 2), gearn=(.5, .36), freight=True, trijet=True, scheme='full')
add('regional', jet, L=32.0, R=1.35, cy=2.45, span=23.2, root=5.0, tip=1.4, mid=3.3, sweep=6.0, dih=.04, wz=13.6, winglet=1.3, engR=.78, engL=3.2, aft=(2.15, 2.95, 9.2), ttail=True, tail=(4.4, 4.0, 3.0), stab=(4.2, 2.6, 1.3), gearm=(1.85, .42, .28, 1), gearn=(.24, .16), ln=3.6, lt=9.5, scheme='sweep')
add('executive', jet, L=19.6, R=1.06, cy=1.95, span=18.6, root=4.0, tip=1.2, mid=2.6, sweep=4.9, dih=.05, wz=7.9, winglet=1.2, engR=.56, engL=2.5, aft=(1.65, 2.45, 6.2), ttail=True, tail=(3.2, 3.1, 2.1), stab=(3.3, 1.9, 1.0), gearm=(1.5, .32, .2, 1), gearn=(.2, .13), ln=3.4, lt=6.6, pitch=1.0, scheme='line')
add('firstjet', jet, L=44.0, R=1.82, ry=1.95, cy=3.35, span=42.6, root=9.0, tip=2.2, mid=5.2, sweep=14.8, dih=.10, wz=13.0, eng=(8.3, 14.2), engR=.68, engL=4.4, tail=(7.6, 6.4, 2.6), stab=(6.6, 5.0, 2.0), gearm=(3.3, .55, .38, 2), gearn=(.42, .28), ln=5.4, scheme='line')
add('trijet', jet, L=46.0, R=1.88, ry=1.95, cy=3.25, span=32.6, root=7.8, tip=2.0, mid=4.6, sweep=10.0, dih=.05, wz=17.2, engR=.70, engL=4.4, aft=(2.55, 4.0, 12.2), trijet=True, ttail=True, tail=(6.4, 6.6, 4.4), stab=(5.4, 3.8, 1.8), gearm=(2.85, .58, .42, 1), gearn=(.38, .24), scheme='line')

def sst(q):
    """A slender delta airliner."""
    L = 61.0; h = Hull(q, L, 1.44, 4.9, 13, 20, ry=1.6, drop=.55, up=.15, sharp=.62, endr=.04); Z = L / 2; h.b.paint(lambda v: cyan(v), OWN) if False else None; h.cockpit(4.75, 5.35, 7.9, (0, .7), u0=5.6); h.windows(np.arange(11.5, 45, .52), 5.1, .16, .22); [h.door(u, 4.2, 5.75, .7) for u in (10.6, 27)]
    S = [(0, 3.9, Z - 15, 40.5, .03), (1.5, 3.9, Z - 17, 38, .03), (3.2, 3.95, Z - 26, 29.5, .032), (6.5, 4.0, Z - 36.5, 19.0, .034), (10.2, 4.0, Z - 45.0, 10.6, .034), (12.6, 3.98, Z - 51.8, 3.6, .035), (12.8, 3.98, Z - 53.5, 1.6, .035)]; w = wing(S, q, WPAINT); flaps(w, S, q, ((1.8, 6.0), (8.9, 12.4)), edge=.90); lights(w, 12.8, 4, Z - 54); h.half.add(w)
    for x in (5.9, 8.0): h.half.add(loft([[(x + a * 1.02, 3.0 + b * .82, zz) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for zz in (Z - 43.5, Z - 52.5)], WGREY)).add(box(x - .9, x + .9, 2.3, 3.7, Z - 43.5, Z - 43.44, BLACK)).add(lathe([(-2.4, .58), (-1, .78), (0, .82)], (20, 12, 8)[q], STEEL, at=(x, 3.0, Z - 52.5))).add(flat([(x + np.cos(a) * .6, 3 + np.sin(a) * .6, Z - 54.88) for a in np.linspace(2 * np.pi, 0, 12, endpoint=False)], BLACK))
    h.x.add(vfin([(0, 5.9, Z - 43.5, 13.5, .035), (0, 7.4, Z - 48.5, 9.5, .035), (0, 11.6, Z - 56.2, 3.0, .035)], q, OWN)); h.half.add(gear(q, 3.9, 3.9, Z - 38.5, .6, .4, 2, .6)); h.x.add(gear(q, 0, 3.6, Z - 19, .4, .25, 1, .3)); return h.b + h.x + h.half.both()
add('supersonic', sst)
def prope(q, L, R, cy, span, *, ry=None, root, tip, sweep=1.0, dih=.06, wz, wy, eng, engy=0, D=4, blades=4, engR=.6, engL=4, kind='radial', tail=(4, 3.5, 2), stab=(5, 2.6, 1.3), ttail=False, tri=False, scheme='line', gearm=(3, .5, .3, 1), drag=False, ln=None, lt=None, rows=None, pitch=.9, win=(.42, .42), cock=None, nose=None, struts=False, hgt=None, cowl=None, fixed=False, skinl=WPAINT, wlab=None, gearn=(.35, .22)):
    """Propeller airliners."""
    ry = ry or R; ln = ln or R * 2.2; lt = lt or R * 6; h = Hull(q, L, R, cy, ln, lt, ry=ry, label=skinl, drop=.18, up=.55 if not drag else .35); Z = L / 2; livery(h, scheme) if scheme else None; h.cockpit(*(cock or (cy + ry * .30, cy + ry * .72, ln * .82)), eye=False); us = np.arange(ln * 1.25 + .7, L - lt * .85, pitch); h.windows(us, rows or cy + ry * .22, *win); h.door(L - lt * .92, cy - ry * .45, cy + ry * .62, .8)
    sx = span / 2; S = [(0, wy, Z - wz, root, .16, .03), (max(eng or (1,)) * .9 + .3, wy + .01, Z - wz - sweep * .15, root * .97, .16, .03), (sx * .96, wy + dih * sx, Z - wz - sweep, tip * 1.1, .12), (sx, wy + dih * sx + .02, Z - wz - sweep - tip * .2, tip * .55, .10)]; w = wing(S, q, wlab or (WGREY if scheme != 'bare' else POL)); flaps(w, S, q, ((R * 1.1, sx * .52), (sx * .55, sx * .93)), nose=scheme != 'bare'); lights(w, sx, S[-1][1], S[-1][2] - .2); h.half.add(w); Y = lambda x: np.interp(x, [s[0] for s in S], [s[1] for s in S])
    for x in eng:
        z = Z - wz + engL * .52; y = Y(x) + engy; lab = OWN if kind == 'turbo' else (POL if scheme == 'bare' else WPAINT if scheme else skinl)
        if kind == 'turbo': h.half.add(lathe([(-engL, engR * .3), (-engL * .7, engR * .8), (-engL * .4, engR), (-engL * .12, engR * .9), (0, engR * .5)], (24, 14, 8)[q], lab, sharp=False).move(x, y, z, scale=(.85, 1.15, 1))).add(box(x - .28, x + .28, y - engR * 1.05, y - engR * .6, z - .7, z - .28, BLACK, .06)).add(prop(q, x, y, z + .05, D, blades, .34, sr=engR * .5, sl=.75, spin=WPAINT))
        else: h.half.add(radial(q, x, y, z, engR, engL, lab)).add(prop(q, x, y, z + .05, D, blades, .30, sr=engR * .2, sl=.35))
    if nose: nr, nl, nd, nb = nose; h.x.add(radial(q, 0, cy - .05, Z + .35, nr, nl, cowl or lab_(scheme, skinl))).add(prop(q, 0, cy - .05, Z + .42, nd, nb, .24, sr=nr * .2, sl=.3, label=BLACK if nb > 2 else WOOD, tips=nb > 2))
    fh, fr, ft = tail; r0, ry0, c0 = h.dims(L - lt * .5); fy = c0 + ry0 * .6; col = OWN if scheme != 'bare' else POL; fn = lambda y0, hh, x: vfin([(0, y0, -Z + fr * 1.35, fr * 1.3, .10), (0, y0 + hh * .25, -Z + fr * 1.05, fr, .10), (0, y0 + hh * .85, -Z + fr * .72, (fr + ft) / 2 * .9, .09), (0, y0 + hh, -Z + fr * .52, ft * .6, .08)], q, col).move(x=x)
    if tri: h.x.add(fn(c0 + ry0 * .5, fh * .8, 0)); h.half.add(fn(c0 - fh * .16, fh, stab[0] * .96))
    else: h.x.add(fn(fy, fh, 0))
    sh, sr, st = stab; sy = fy + fh * .98 if ttail else c0 + ry0 * .35; ss_ = [(0, sy, -Z + sr * 1.3, sr, .10), (sh * .9, sy + sh * .03, -Z + sr * 1.05, st * 1.1, .09), (sh, sy + sh * .03, -Z + sr * .9, st * .6, .09)]; h.half.add(flaps(wing(ss_, q, wlab or (WGREY if scheme != 'bare' else POL), sub=.7), ss_, q, ((.5, sh * .92),), nose=False))
    x, rr, wd, rw = gearm; gz = Z - wz - root * (.62 if not drag else .10); g = gear(q, x, (Y(x) if not struts else cy), gz, rr, wd, 1, twin=wd * 1.3 if rw > 1 else 0, doors=False); h.half.add(g)
    if drag: t = gear(q, 0, h.dims(L - lt * .16)[2], -Z + lt * .16, .22, .14, doors=False, strut=.06); h.x.add(t.move(y=hgt or 1.5))
    else: h.x.add(gear(q, 0, cy - ry * .7, Z - ln * 1.1, *gearn, 1, twin=gearn[1], strut=.09, doors=False))
    o = h.b + h.x + h.half.both()
    if fixed: o.U[np.isin(o.U, [i for i, p in enumerate(PARTS) if p[0] == 1])] = 0
    if drag:      # sits on its tail wheel
        a = np.arctan2(hgt or 1.5, gz + Z - lt * .16); o.U[:] = o.U; A = Soup(o.A.copy(), o.L, o.U).move(y=-rr * 0, pitch=0); return sit(A, a, gz)
    return o
def lab_(s, l): return POL if s == 'bare' else l
def sit(o, a, gz):
    """Tips an aircraft back about its main wheels (moving parts are kept level, their hubs tipped too)."""
    B = o.move(z=-gz).move(pitch=-a).move(z=gz); U = B.U.copy()
    for u in np.unique(o.U):
        k = PARTS[u]
        if k[0] == 2: z = o.A[o.U == u][..., 2].mean() - gz; y = k[2]; U[o.U == u] = part(2, k[1], y * np.cos(a) + z * np.sin(a), a)
    B.U = U; B.A[..., 1] -= max(0, min(B.A[..., 1].min(), 0)); return B
add('turboprop', prope, L=27.2, R=1.38, cy=2.35, span=27.0, root=2.9, tip=1.6, sweep=.35, dih=.0, wz=11.2, wy=3.78, eng=(4.05,), engy=-.35, D=3.95, blades=6, engR=.62, engL=4.4, kind='turbo', tail=(4.4, 4.2, 2.6), stab=(3.7, 2.3, 1.5), ttail=True, scheme='sweep', gearm=(2.05, .46, .3, 2), rows=2.75, win=(.28, .40), pitch=.78, gearn=(.26, .16))
add('propliner', prope, L=34.6, R=1.72, ry=1.78, cy=3.55, span=37.6, root=5.5, tip=1.9, sweep=1.8, dih=.10, wz=11.4, wy=2.6, eng=(4.9, 9.9), engy=.15, D=4.6, blades=4, engR=.72, engL=5.0, tail=(4.6, 3.6, 2.2), stab=(7.4, 3.4, 1.6), tri=True, scheme='line', gearm=(4.9, .62, .40, 2), win=(.42, .46), pitch=1.0, gearn=(.42, .24), lt=13, ln=5)
add('twinprop', prope, L=19.6, R=1.22, ry=1.25, cy=2.2, span=28.9, root=4.3, tip=1.4, sweep=2.6, dih=.07, wz=5.2, wy=1.45, eng=(2.95,), engy=.1, D=3.5, blades=3, engR=.68, engL=4.2, tail=(3.0, 3.0, 1.9), stab=(4.0, 2.4, 1.2), scheme='bare', gearm=(2.95, .57, .38, 1), drag=True, hgt=1.95, ln=3.1, lt=9.0, pitch=1.15, win=(.52, .42), cock=(2.72, 3.12, 2.7))
add('trimotor', prope, L=15.6, R=.98, ry=1.15, cy=2.5, span=23.7, root=3.9, tip=2.3, sweep=.6, dih=.035, wz=3.3, wy=3.48, eng=(2.75,), engy=-1.35, D=2.8, blades=2, engR=.58, engL=1.9, tail=(1.9, 2.5, 1.8), stab=(3.6, 2.0, 1.4), scheme='bare', gearm=(2.75, .52, .24, 1), drag=True, hgt=1.9, nose=(.60, 1.6, 2.8, 2), ln=2.1, lt=8, pitch=.95, win=(.62, .52), fixed=True, cock=(2.9, 3.35, 2.1))
def biplane(q):
    """An early airliner of wood and cloth."""
    L = 11.0; h = Hull(q, L, .72, 1.95, 1.5, 6.6, ry=.90, label=OWN, drop=.05, up=.1, sharp=.42, endr=.14); Z = L / 2; h.windows(np.arange(2.7, 5.0, .78), 2.2, .52, .46); h.cockpit(2.55, 2.84, 2.3, (0, .9), eye=False, u0=1.5); h.x.add(radial(q, 0, 1.9, Z + .25, .62, 1.3, BRASS)).add(prop(q, 0, 1.9, Z + .32, 2.9, 2, .24, WOOD, False, BRASS, .12, .2)); W = []
    for y, sx, z in ((3.25, 7.2, Z - 2.1), (1.25, 6.6, Z - 2.75)): S = [(0, y, z, 1.75, .09), (sx * .94, y + .28, z - .05, 1.7, .09), (sx, y + .30, z - .35, 1.1, .08)]; w = wing(S, q, FAB); flaps(w, S, q, ((sx * .6, sx * .92),), nose=False); q == 0 and w.slats(0, np.arange(.4, sx, .42), .018, WOOD, FAB); h.half.add(w)
    for x in (2.2, 5.4):
        for dz in (.35, 1.35): h.half.add(tube([(x, 1.35 + x * .042, Z - 2.75 - dz), (x, 3.25 + x * .042, Z - 2.1 - dz)], .05, WOOD, 6))
    for a, b in (((.6, 1.3, Z - 3.2), (2.2, 3.35, Z - 2.6)), ((2.2, 1.45, Z - 3.2), (5.4, 3.5, Z - 2.6)), ((.5, 3.25, Z - 2.6), (2.2, 1.45, Z - 3.2)), ((2.2, 3.35, Z - 2.6), (5.4, 1.58, Z - 3.2)), ((.35, 2.8, Z - 2.4), (.5, 3.25, Z - 2.5)), ((.35, 2.8, Z - 3.4), (.5, 3.25, Z - 3.5))): h.half.add(tube([a, b], .014 if b[1] - a[1] > 1 or a[1] > b[1] else .04, STEEL, 4))
    h.x.add(vfin([(0, 2.1, -Z + 1.7, 1.65, .05), (0, 3.0, -Z + 1.2, 1.35, .05), (0, 3.45, -Z + .8, .7, .05)], q, OWN)); S = [(0, 2.25, -Z + 2.1, 1.6, .05), (2.0, 2.27, -Z + 1.9, 1.25, .05), (2.3, 2.28, -Z + 1.6, .6, .05)]; h.half.add(flaps(wing(S, q, FAB, sub=.6), S, q, ((.2, 2.0),), edge=.55, nose=False)); g = wheel(1.1, Z - 2.6, .42, .13, 'wire', max(q, 1), STEEL); h.half.add(g).add(tube([(.5, 1.2, Z - 2.1), (1.02, .42, Z - 2.6)], .04, WOOD, 6)).add(tube([(.5, 1.2, Z - 3.3), (1.02, .42, Z - 2.6)], .04, WOOD, 6)); h.x.add(tube([(-1.02, .42, Z - 2.6), (1.02, .42, Z - 2.6)], .035, STEEL, 6)).add(tube([(0, 1.75, -Z + .9), (0, 1.25, -Z + .4)], .045, WOOD, 6)); return sit(h.b + h.x + h.half.both(), np.arctan2(1.25, L - 3.0), Z - 2.6)
add('biplane', biplane)
def light(q):
    """A small high-winged machine for private flying."""
    L = 8.2; h = Hull(q, L, .58, 1.45, 1.35, 5.3, ry=.52, drop=-.05, up=.15, sharp=.40, endr=.12, grow=lambda u: .42 * ss(1.2, 2.1, u) * (1 - ss(3.0, 5.2, u))); Z = L / 2; h.b.paint(lambda v: np.minimum(v[:, 1] - 1.34, 1.50 - v[:, 1]), OWN); f = lambda v: Z - v[:, 2]; W = poly([(1.35, 1.72), (1.95, 2.24), (3.55, 2.16), (4.2, 1.74)], .06); h.b.paint(lambda v: W(f(v), v[:, 1]), WINC); h.b.paint(lambda v: smin(.03, v[:, 1] - 1.72, 2.3 - v[:, 1], 1.95 - f(v)), WINC); [h.b.paint(lambda v: np.minimum(.03 - np.abs(f(v) - u - (v[:, 1] - 2) * .2), v[:, 1] - 1.7), WPAINT, lambda m: np.abs(m[:, 3]) > .4) for u in (2.1, 3.0)]; h.x.add(prop(q, 0, 1.5, Z + .02, 1.9, 2, .17, spin=WPAINT, sr=.17, sl=.35))
    S = [(0, 2.42, Z - 1.85, 1.62, .12), (2.6, 2.46, Z - 1.85, 1.62, .12), (5.4, 2.52, Z - 2.05, 1.12, .11), (5.5, 2.53, Z - 2.2, .8, .09)]; w = wing(S, q, WPAINT); flaps(w, S, q, ((.6, 2.7), (2.8, 5.2)), nose=False); lights(w, 5.5, 2.53, Z - 2.4); h.half.add(w).add(tube([(.5, 1.1, Z - 2.5), (2.5, 2.4, Z - 2.5)], .045, WPAINT, 6)); h.x.add(vfin([(0, 1.7, -Z + 1.95, 1.9, .07), (0, 1.95, -Z + 1.3, 1.25, .07), (0, 2.95, -Z + .75, .68, .06)], q, OWN)); S = [(0, 1.62, -Z + 1.3, 1.1, .08), (1.7, 1.62, -Z + 1.05, .8, .07)]; h.half.add(wing(S, q, WPAINT, sub=.5))
    h.half.add(tube([(.4, 1.05, Z - 3.0), (1.15, .32, Z - 3.1)], .045, ALU, 6)).add(wheel(1.28, Z - 3.1, .22, .15, 'disc', max(q, 1))); h.x.add(tube([(0, 1.1, Z - .75), (0, .2, Z - .75)], .035, ALU, 6)).add(wheel(.07, Z - .75, .19, .14, 'disc', max(q, 1))); return h.b + h.x + h.half.both()
add('lightplane', light)
def blended(q):
    """Tomorrow's airliner: wing and cabin in one."""
    Z = 22.0; S = [(0, 4.6, Z, 40, .155), (3.5, 4.6, Z - 2.0, 36.5, .155), (7.5, 4.7, Z - 9.5, 27.5, .135), (11.5, 4.95, Z - 17.0, 17.5, .115), (16, 5.3, Z - 23, 9.5, .10), (31, 7.0, Z - 34.5, 2.9, .09)]; T = S + [(32.0, 7.5, Z - 35.6, 2.5, .08), (33.0, 10.6, Z - 38.8, 1.2, .08)]; w = wing(T, q, WPAINT, n=(20, 12, 7)[q], sub=1.5); flaps(w, S, q, ((7, 15.5), (16, 29.5)), edge=.86, nose=False); w.paint(lambda v: 4.35 - v[:, 1] + .0 * v[:, 0], BELLY, lambda m: m[:, 4] < .2); w.paint(lambda v: v[:, 1] - 7.4, OWN, lambda m: m[:, 0] > 31)
    f = lambda v: smin(.1, 2.6 - np.abs(v[:, 0]), Z - .55 - .10 * v[:, 0] ** 2 - v[:, 2], v[:, 2] - Z + 2.3 + .10 * v[:, 0] ** 2); w.paint(f, WINC, lambda m: (m[:, 4] > .1) & (m[:, 2] > Z - 5)); le, ch = part_of(S); w.paint(lambda v: np.minimum(.07 - np.abs((le(v[:, 0]) - v[:, 2]) - 1.6) * .25 - .0, np.minimum(v[:, 0] - 3.2, 10.5 - v[:, 0])), WINC, lambda m: (m[:, 4] > .1)); w.paint(lambda v: np.minimum(.9 - np.abs(v[:, 2] + v[:, 0] * .6 - 6), v[:, 0] - 0), OWN, lambda m: m[:, 4] > .1); o = w
    lights(o, 32.6, 9, Z - 38); o.add(nacelle(q, 4.6, 8.7, -Z + 12.5, 1.55, 4.6, WPAINT)).add(loft([[(4.5, 5.2, zz), (4.7, 5.2, zz), (4.7, 7.3, zz - .8), (4.5, 7.3, zz - .8)] for zz in (-Z + 10.5, -Z + 7.5)], WPAINT)); v = vfin([(0, 4.7, -Z + 9.6, 7.0, .08), (0, 11.5, -Z + 4.2, 2.6, .07)], q, OWN).move(x=9.2); o.add(v).add(gear(q, 5.2, 3.4, -2.5, .68, .5, 2, .75)); h = gear(q, 0, 3.6, Z - 6, .5, .36, 1, .4); return h + o.both()
add('blendedwing', blended)
