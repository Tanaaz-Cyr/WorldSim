"""Cars, vans, lorries and buses: bodies worked out from side, front and plan views and blended into one smooth skin."""
import numpy as np
from forge import *

def nets(F, lo, hi, h, normal=0.004):
    """Skin of F = 0 (F > 0 inside) for the half x >= 0 as soft quads, every corner drawn onto the surface."""
    nx = int(np.ceil(hi[0] / h)) + 1; X = (np.arange(nx + 1) - .5) * h; ny, nz = [int(np.ceil((hi[i] - lo[i]) / h)) for i in (1, 2)]; Y = lo[1] + np.arange(ny + 1) * h; Z = lo[2] + np.arange(nz + 1) * h
    g = F(*np.meshgrid(X, Y, Z, indexing='ij')); s = g > 0; C = np.zeros((nx, ny, nz, 3)); n = np.zeros((nx, ny, nz)); ax = [X, Y, Z]
    for d in range(3):
        for a in (0, 1):
            for b in (0, 1):
                e, f = (d + 1) % 3, (d + 2) % 3; sl = [None] * 3; sl[d] = slice(0, None); sl[e] = slice(a, g.shape[e] - 1 + a); sl[f] = slice(b, g.shape[f] - 1 + b); v = g[tuple(sl)]; w = s[tuple(sl)]; k0 = [slice(None)] * 3; k1 = [slice(None)] * 3; k0[d] = slice(0, -1); k1[d] = slice(1, None); g0, g1 = v[tuple(k0)], v[tuple(k1)]; c = w[tuple(k0)] != w[tuple(k1)]; t = np.where(c, g0 / np.where(g0 == g1, 1, g0 - g1), 0); i = np.nonzero(c); P = np.zeros((len(i[0]), 3)); o = [0, 0, 0]; o[e], o[f] = a, b
                for q in range(3): P[:, q] = ax[q][i[q] + o[q]] + (t[i] * h if q == d else 0)
                C[i] += P; n[i] += 1
    idx = -np.ones(n.shape, int); on = n > 0; idx[on] = np.arange(on.sum()); P = C[on] / n[on][:, None]; first = np.nonzero(on)[0] == 0
    def grad(P): return np.stack([(F(*(P + e).T) - F(*(P - e).T)) / (2 * normal) for e in np.eye(3) * normal], 1)
    P0 = P.copy()
    for _ in range(4): G = grad(P); P = np.clip(P, P0 - .6 * h, P0 + .6 * h); P -= np.clip(F(*P.T) / (G ** 2).sum(1).clip(.05), -h * .5, h * .5)[:, None] * G; P[first, 0] = 0
    N = -grad(P); N /= np.linalg.norm(N, axis=1, keepdims=True).clip(1e-9); T = []
    for d in range(3):
        e, f = (d + 1) % 3, (d + 2) % 3; sl0 = [slice(1, -1)] * 3; sl1 = [slice(1, -1)] * 3; sl0[d] = slice(0, -1); sl1[d] = slice(1, None); a, b = s[tuple(sl0)], s[tuple(sl1)]; i = np.array(np.nonzero(a != b)).T; flip = a[tuple(i.T)]; base = i + 1; base[:, d] -= 1; q = []
        for da, db in ((-1, -1), (0, -1), (0, 0), (-1, 0)): c = base.copy(); c[:, e] += da; c[:, f] += db; q.append(idx[tuple(c.T)])
        q = np.stack(q, 1); q[~flip] = q[~flip][:, ::-1]; q = q[(q >= 0).all(1)]; d1 = ((P[q[:, 0]] - P[q[:, 2]]) ** 2).sum(1); d2 = ((P[q[:, 1]] - P[q[:, 3]]) ** 2).sum(1); m = d1 < d2; T += [q[m][:, [0, 1, 2]], q[m][:, [0, 2, 3]], q[~m][:, [0, 1, 3]], q[~m][:, [1, 2, 3]]]
    T = np.concatenate(T); fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); fn *= np.sign((fn * N[T].sum(1)).sum(1))[:, None]; vn = np.zeros_like(P); [np.add.at(vn, T[:, k], fn) for k in range(3)]; vn /= np.linalg.norm(vn, axis=1, keepdims=True).clip(1e-12); bad = (vn * N).sum(1) < .75; N[bad] = vn[bad]; V = np.concatenate([P, N, P[:, 2:]], 1); A = V[T]; cr = np.cross(A[:, 1, :3] - A[:, 0, :3], A[:, 2, :3] - A[:, 0, :3]); ok = np.linalg.norm(cr, axis=1) > 1e-9; return Soup(A[ok], OWN)

# ------------------------------------------------------------------ wheels
def wheel(x, z, r, w, kind, q, lab=ALU):
    """A wheel facing +x, its outer side at x."""
    n = (40, 20, 10)[q]; R = r * .66 if kind not in ('wire', 'disc', 'white', 'truck') else r * (.72 if kind == 'wire' else .56 if kind == 'truck' else .62); side = WHITE if kind == 'white' else RUBBER
    o = lathe([(-w, R), (-w, r * .93), (-w * .93, r * .985), (-w * .8, r), (-w * .2, r), (-w * .07, r * .985), (0, r * .93), (.006, r * .84), (0, R + .012), (-.02, R)], n, RUBBER, 'x', labels=[RUBBER] * 6 + [RUBBER, side, side])
    o.add(lathe([(-w * .9, 0), (-w * .9, R)], n, BLACK, 'x')) if kind != 'wire' else o.add(lathe([(-w, R - .03), (-w, R)], n, lab, 'x'))
    if q == 2: o.add(lathe([(-.02, R), (-.01, 0)], n, lab, 'x')); return o.move(x, r, z)
    if kind == 'wire':
        o.add(lathe([(-.005, R - .03), (-w, R - .03)], n, lab, 'x'))
        o.add(lathe([(-.02, R), (-.005, R - .008), (-.005, R - .03), (-.05, R - .035)], n, lab, 'x')).add(lathe([(-.03, .075), (.05, .07), (.07, .04), (.07, 0)], 14, BRASS if lab == WOOD else CHROME, 'x')); k = 12 if lab == WOOD else 24
        for i in range(k): a = i / k * 2 * np.pi; b = a + (0 if lab == WOOD else .25 * (-1) ** i); o.add(tube([(-.0 - .02 * (i % 2), np.sin(a) * .06, np.cos(a) * .06), (-.03, np.sin(b) * (R - .02), np.cos(b) * (R - .02))], .021 if lab == WOOD else .005, lab, 6 if lab == WOOD else 4, False))
        return o.move(x, r, z)
    if kind == 'truck':
        o.add(lathe([(-.02, R), (-.01, R - .02), (-.12, R - .05), (-.13, R * .55), (-.05, R * .45), (-.04, R * .3), (.0, R * .25), (.0, 0)], n, lab, 'x'))
        for i in range(10): a = i / 10 * 2 * np.pi; o.add(tube([(-.13, np.sin(a) * R * .66, np.cos(a) * R * .66), (-.09, np.sin(a) * R * .66, np.cos(a) * R * .66)], .018, STEEL, 6))
        return o.move(x, r, z)
    if kind in ('disc', 'white'):
        o.add(lathe([(-.02, R), (-.008, R - .01), (-.014, R - .03), (-.035, R - .05), (-.03, R * .62), (-.005, R * .55)], n, CHROME if kind == 'white' else lab, 'x')).add(lathe([(-.005, R * .55), (.02, R * .42), (.032, R * .15), (.034, 0)], n, CHROME, 'x')); return o.move(x, r, z)
    k, wd, tw = {'five': (5, .30, 0), 'ten': (10, .11, 0), 'twin': (5, .13, 1), 'turbine': (16, .07, 0), 'mesh': (20, .05, 0), 'six': (6, .26, 0), 'cover': (9, .24, 0)}[kind]
    o.add(lathe([(-.02, R), (.002, R - .006), (.002, R - .022), (-.03, R - .035), (-w * .8, R - .05)], n, lab, 'x')).add(lathe([(-w * .55, R * .96), (-w * .55, .05)], n, BLACK, 'x')).add(lathe([(-w * .5, R * .74), (-w * .42, R * .74), (-w * .42, R * .2)], n, STEEL, 'x'))      # rim, shadow, brake disc
    o.add(lathe([(-.05, .075), (-.018, .068), (-.012, .03), (-.012, 0)], 16, lab, 'x'))
    for i in range(k):
        for t in ((-.16, .16) if tw else (0,)):
            a = i / k * 2 * np.pi + t; c, s = np.cos(a), np.sin(a); rr = np.linspace(.045, R - .018, 4 if q == 0 else 2); wv = np.interp(rr, [0, R], [wd * .6, wd]) * r * (.72 if kind != 'five' else .5); xx = -.014 - .02 * np.sin(np.linspace(0, np.pi, len(rr))); G = []
            for j in range(len(rr)): u = np.array([0, s, c]) * rr[j]; v = np.array([0, c, -s]) * wv[j] / 2; G.append([u - v * 1.1 + [xx[j] - .035, 0, 0], u - v + [xx[j] - .006, 0, 0], u - v * .7 + [xx[j], 0, 0], u + v * .7 + [xx[j], 0, 0], u + v + [xx[j] - .006, 0, 0], u + v * 1.1 + [xx[j] - .035, 0, 0]])
            o.add(loft(G, lab, closed=False, caps=False))
            m = o.A[-len(G):]; del m
    return o.move(x, r, z)

# ------------------------------------------------------------------ bodies
class Body:
    """One car. u runs back from the nose; z = L/2 - u."""
    def __init__(s, q, L, W, H, wb, fo, r, gc, low, cab, nose, tail, sec, plan, k=.07, kc=.09, bow=(.16, .10), wbow=.16, belt=.9, tum=.17, cw=.06, cplan=None, arch=.040, flare=.0, crown=.03, crease=(), grid=.078, rw=None, lowx=None, cabk=.02, tyre=.22, cut=True):
        s.q, s.L, s.W, s.H, s.r, s.gc, s.tyre = q, L, W, H, r, gc, tyre; s.zf, s.zr = L / 2 - fo, L / 2 - fo - wb; s.u = lambda z: L / 2 - z; s.h = (grid, grid * 1.5, grid * 4.2)[q]; s.arch = r + arch; s.belt = belt
        T = curve(low, .10); C = curve(cab, .14) if cab else None; sc = curve(sec); pl = curve(plan, .12); cp = curve(cplan) if cplan else (lambda u: 1 + 0 * u); nz, tz = curve(nose), curve(tail); hw = W / 2; slope = lambda f, x: np.sqrt(1 + ((f(x + .01) - f(x - .01)) / .02) ** 2); s.pl, s.sc, s.T, s.C = pl, sc, T, C; s.rw = rw or r
        def F(x, y, z):
            x = np.abs(x); u = L / 2 - z; a = np.clip(x / hw, 0, 1.2); uf = u - bow[0] * a ** 2.4; ur = u + bow[1] * a ** 2.4; um = np.where(u < L / 2, uf, ur)
            top = T(um) - crown * a ** 2 - y
            if lowx: top = top + lowx(x / hw, u, y)
            bulge = 0
            for cy, ca, cwid in crease: bulge = bulge + ca * np.exp(-((y - cy) / cwid) ** 2)
            if flare: bulge = bulge + flare * sum(np.exp(-((np.hypot(z - c, y - R_) - s.arch - .02) / .09) ** 2 * (1 + 0 * x)) for c, R_ in ((s.zf, r), (s.zr, s.rw)))
            side = (sc(y) * pl(u) + bulge) - x
            front = uf - nz(y); rear = (L - ur) - tz(y); bot = y - gc - .05 * np.clip((s.zr - .35 - z) / .5, 0, 1) - .03 * np.clip((z - s.zf - .4) / .4, 0, 1)
            f = smin(k, top / slope(T, um), side, front / slope(nz, y), rear / slope(tz, y)); f = smin(.05, f, bot)
            if C:
                v = u - wbow * a ** 2.2 * np.clip(1 - u / (L * .5), 0, 1) * 2 + .10 * a ** 2.2 * np.clip(u / (L * .5) - 1, 0, 1) * 2; ct = (C(v) - .045 * a ** 2 - y) / slope(C, v); t = np.clip((y - belt) / (H - belt), -.3, 1); cs = (hw - cw - tum * (t * .72 + .28 * t * np.abs(t))) * cp(u) - x; c = smin(kc, ct, cs / np.sqrt(1 + (tum / (H - belt)) ** 2)); c = np.minimum(c, y - belt + .25); c = smin(.05, c, rear / slope(tz, y) - .045 + .50 * ss(belt - .22, belt + .34, y)); f = -smin(cabk, -f, -c)      # the cabin never comes out through the tail
            return f
        s.F = F; s.cabside = lambda y, u: (hw - cw - tum * np.clip((y - belt) / (H - belt), 0, 1)) * cp(u)
        s.b = nets(F, (0, gc - .12, -L / 2 - .12), (hw + .12, H + .12, L / 2 + .12), s.h); s.x = Soup()
        # Arches cut clean through the flanks, with dark liners behind.
        for c, R_ in ((s.zf, r), (s.zr, s.rw)) if cut else ():
            if c < -L / 2: continue
            Ra = R_ + arch; i0 = hw - .36; s.b.paint(lambda v: Ra - np.hypot(v[:, 2] - c, v[:, 1] - R_), None, lambda m: m[:, 0] > i0); n = (26, 14, 8)[q]; l = lathe([(hw * 1.0, Ra + .003), (i0, Ra + .003), (i0, 0)], n, BLACK, 'x', a0=-np.pi / 2 - .62, a1=np.pi / 2 + .62); rad = (l.A[..., 4:5] * l.A[..., 1:2] + l.A[..., 5:6] * l.A[..., 2:3]); l.A[..., 3:6] *= np.where(rad > .02, -1, 1); l = l.move(0, R_, c); l.A[..., 1] = np.maximum(l.A[..., 1], gc + .035)
            xs = np.linspace(i0, hw + .1, 240); edge = l.A[..., 0] > hw - .1; py, pz = l.A[..., 1][edge], l.A[..., 2][edge]; inn = F(xs[None], py[:, None], pz[:, None]) > 0; l.A[..., 0][edge] = np.where(inn.any(1), xs[239 - inn[:, ::-1].argmax(1)], hw - .05) if len(py) else []; s.x.add(l)
    # marks on the skin
    def side(s, f, lab, lo=None): s.b.paint(lambda v: f(s.u(v[:, 2]), v[:, 1]), lab, lambda m: (m[:, 3] > .45) & ((m[:, 1] > lo) if lo is not None else True)); return s
    def sideline(s, f, w=.010, lab=BLACK):
        if s.q == 0: s.b.line(lambda v: f(s.u(v[:, 2]), v[:, 1]), w, lab, lambda m: m[:, 3] > .45)
        return s
    def front(s, f, lab, deep=.48): s.b.paint(lambda v: smin(.04, f(np.abs(v[:, 0]), v[:, 1]), v[:, 2] - s.L / 2 + deep), lab, lambda m: (m[:, 5] > .0) & (m[:, 2] > s.L / 2 - deep - .2)); return s
    def back(s, f, lab, deep=.26): s.b.paint(lambda v: smin(.04, f(np.abs(v[:, 0]), v[:, 1]), deep - s.L / 2 - v[:, 2]), lab, lambda m: (m[:, 5] < 0) & (m[:, 2] < deep + .2 - s.L / 2)); return s
    def topline(s, f, w=.010, gate=None):
        if s.q == 0: s.b.line(lambda v: f(np.abs(v[:, 0]), s.u(v[:, 2])), w, BLACK, lambda m: (m[:, 4] > .35) & (gate(m) if gate else True))
        return s
    def screen(s, y0, y1, pil=.075, rear=False, label=WIN, frame=True):
        """Windscreen or rear window, a strip of black round the glass."""
        sg = -1 if rear else 1; f = lambda e: (lambda v: smin(.05, s.cabside(v[:, 1], s.u(v[:, 2])) - pil + e - np.abs(v[:, 0]), y1 + e - v[:, 1], v[:, 1] - y0 + e, (sg * v[:, 5] - np.maximum(.10, v[:, 3] * .85)) * .25)); gate = lambda m: (sg * m[:, 5] > np.maximum(.02, m[:, 3] * .6)) & (m[:, 1] > y0 - .08) & (sg * m[:, 2] > -s.L * .5 if rear else m[:, 2] > -s.L * .2)
        if frame and s.q < 2: s.b.paint(f(.022), GLOSS, gate)
        s.b.paint(f(0), label, gate); return s
    def put(s, o, both=True):
        s.x.add(o); return s
    def wheels(s, kind, lab=ALU, w=None, rear=None):
        w = w or s.tyre
        for c, R_ in ((s.zf, s.r), (s.zr, s.rw)):
            if c < -s.L / 2: continue
            x = s.pl(s.u(c)) * s.sc(R_) - .022; s.x.add(wheel(x, c, R_, w, kind, s.q, lab).moves(3, 0, R_, c))
        return s
    def surf(s, u, y):
        """Outer x of the skin at a place on the side."""
        xs = np.linspace(.2, s.W / 2 + .15, 400); f = s.F(xs, np.full(400, float(y)), np.full(400, s.L / 2 - u)); i = np.nonzero(f > 0)[0]; return xs[i[-1]] if len(i) else s.W / 2
    def noseat(s, x, y, rear=False):
        zs = np.linspace(0, s.L / 2 + .1, 900) * (-1 if rear else 1); f = s.F(np.full(900, float(x)), np.full(900, float(y)), zs); i = np.nonzero(f > 0)[0]; return zs[i[-1]] if len(i) else 0
    def handle(s, u, y, lab=OWN, l=.20):
        if s.q == 0: x = s.surf(u, y); s.x.add(box(x - .01, x + .028, y - .014, y + .014, s.L / 2 - u - l / 2, s.L / 2 - u + l / 2, lab, .009))
        return s
    def mirror(s, u, y, lab=OWN, sz=1.0):
        if s.q < 2: x = s.surf(u, y - .02); z = s.L / 2 - u; o = ball((x + .13 * sz, y + .05, z), (.105 * sz, .068 * sz, .06 * sz), lab, 12 if s.q == 0 else 8, 8 if s.q == 0 else 5); o.paint(lambda v: smin(.02, z - .018 - v[:, 2], .09 * sz - np.abs(v[:, 0] - x - .13 * sz)), WINL); s.x.add(o).add(tube([(x - .04, y - .02, z + .01), (x + .07 * sz, y + .02, z)], .02, BLACK, 6))
        return s
    def plate(s, y, yr=None, w=.26, lab=PLATE, h=.055):
        if s.q == 2: return s
        for yy, rear in ((y, False), (yr or y, True)):
            if yy is None: continue
            z = s.noseat(0, yy, rear); d = -1 if rear else 1; s.x.add(box(0, w, yy - h, yy + h, z - .02 if not rear else z - .012, z + .012 if not rear else z + .02, lab))
        return s
    def strip(s, pts, h, lab=CHROME, out=.012):
        """A bright strip along the flank, through (u, y) points."""
        if s.q == 2: return s
        us = np.arange(pts[0][0], pts[-1][0], .10 if s.q == 0 else .25); ys = np.interp(us, [p[0] for p in pts], [p[1] for p in pts]); G = []
        for u, y in zip(us, ys): x = s.surf(u, y); z = s.L / 2 - u; G.append([(x - .01, y - h / 2, z), (x + out, y - h / 4, z), (x + out, y + h / 4, z), (x - .01, y + h / 2, z)])
        o = sheet(G, lab); o.A[..., 3:6] *= np.sign(o.A[..., 3:4].mean() or 1); s.x.add(o); return s
    def wiper(s, y, x0, x1):
        if s.q == 0: a, b = s.noseat(x0, y), s.noseat(x1, y + .03); s.x.add(tube([(x0, y, a + .012), (x1, y + .03, b + .012)], .009, BLACK, 4)).add(tube([((x0 + x1) / 2 + .1, y - .06, s.noseat((x0 + x1) / 2 + .1, y - .06) + .01), ((x0 + x1) / 2, y + .015, (a + b) / 2 + .02)], .008, BLACK, 4))
        return s
    def done(s):
        """Both halves, the underside dark."""
        s.b.paint(lambda v: -v[:, 4] - .55, BLACK, lambda m: m[:, 1] < s.gc + .16)
        o = s.b + s.x; return o.both()

def rect(x0, x1, y0, y1, r=.02): return poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r)
def bars(f, y0, step, duty=.45, vertical=False): return lambda x, y: np.minimum(f(x, y), step * duty / 2 - np.abs(((x if vertical else y) - y0 + step / 2) % step - step / 2))

def modern(q, L, W, H, wb, fo, r, *, uc, ut, ur, ub, hb, hn, hd, belt, hr=None, gc=.17, tail=None, nose=None, doors=4, tum=.17, style='hex', lamp='slim', rim='five', rimlab=ALU, wagon=False, clad=False, k=.075, roof=OWN, rails=False, flare=.012, dlo=None, grille=None, taillamp='bar', light=0.0, extra=None, bow=(.20, .12), tyre=.225, kc=.085, glassroof=False, sill=None, crown=.035, wing=0, stop=.075, cabk=None):
    """Any present-day car: where the windscreen starts (uc) and ends (ut), the roof ends (ur) and the rear screen lands (ub)."""
    hr = hr or H - .05; hw = W / 2; low = [(-.3, hn - .10), (.02, hn - .02), (.35, hn + (hb - hn) * .42), (uc * .7, hb - .035), (uc + .15, hb), ((uc + ub) / 2, belt), (ub, hd), (L - .12, hd - .015), (L + .3, hd - .10)]; cab = [(uc - .45, hb - .30), (uc, hb - .03), (ut, H - .055), (ut + .45, H), (max(ut + .9, ur - .55), H - .012), (ur, hr), (ub, hd - .02 if not wagon else belt + .06), (ub + .25, hd - .35)]
    sec = [(0, hw - .10), (gc, hw - .075), (gc + .10, hw - .030), (.45, hw - .012), (.62, hw), (belt - .10, hw - .018), (belt, hw - .05), (belt + .3, hw - .10), (H + .2, hw - .2)]; plan = [(-.2, .88), (.25, .945), (fo, .985), (L * .5, 1), (L - .75, .985), (L - .15, .935), (L + .2, .88)]
    nose = nose or [(0, .10), (gc, .06), (gc + .14, .0), (.52, .012), (hn - .05, .07), (hn + .2, .25)]; tail = tail or [(0, .16), (gc, .10), (gc + .16, .01), (.55, .0), (hd - .12, .03), (hd + .2, .10)]
    c = Body(q, L, W, H, wb, fo, r, gc, low, cab, nose, tail, sec, plan, k=k, kc=kc, belt=belt, tum=tum, bow=bow, flare=flare, crown=crown, cabk=cabk or (.11 if wagon else .02), lowx=(lambda a, u, y: wing * np.exp(-((u - fo) / .55) ** 4) * ss(.5, .85, a)) if wing else None, crease=((belt - .13, .010, .05), (gc + .17, .012, .06)), tyre=tyre, cplan=[(0, .97), (ut, 1), ((ut + ur) / 2, 1), (L - .2, .93), (L + 1, .88)]); Z = L / 2
    # Glass: windscreen, rear screen, then the side windows with slim dark pillars.
    c.screen(hb + .015, H - stop, .095).screen(hd + (.03 if not wagon else .10), (hr if not wagon else H) - .09, .10, True)
    sl0, sl1 = (ut - uc) / (H - .055 - hb), (ub - ur) / max(.2, hr - hd); y0, y1 = belt + .025, H - .125; yr = min(y1, hr - .10); d = dlo or [(uc + .32, y0), (uc + .30 + sl0 * (y1 - y0) * .93, y1), (ur - (.30 if not wagon else .05), yr), (ub - (.42 if not wagon else .33), y0 + .05 if not wagon else y0 + .12), (ub - (.56 if not wagon else .33), y0 + .01)]; win = poly(d, .035)
    c.side(lambda u, y: win(u, y) + .020, CHROME if light > .5 else GLOSS, belt - .03 - .08 * q).side(win, WIN, belt - .03 - .08 * q)
    B = uc + .32 + (ub - uc) * (.43 if doors == 4 else .60); fd0 = uc + .10; rd1 = min(c.u(c.zr) - .12, ub - .30) if doors == 4 else B + .02
    if q < 2: c.side(lambda u, y: np.minimum(win(u, y) + .01, .038 - np.abs(u - B - (y - y0) * .10)), GLOSS, belt - .03 - .08 * q)
    if q < 2 and doors == 4 and ub - .5 - B > .9: w2 = min(rd1 + .02, ub - .75); c.side(lambda u, y: np.minimum(win(u, y) + .01, .020 - np.abs(u - w2 - (y - y0) * .18)), GLOSS, belt - .03 - .08 * q)
    # Shut lines.
    lo = gc + .13; top = belt + .012; c.sideline(poly([(fd0, lo + .02), (B, lo), (B, top), (fd0 + .02, top)], .05))
    if doors == 4: a0 = c.u(c.zr) - c.arch - .03; c.sideline(poly([(B, lo), (a0 - .06, lo + .01), (a0 + .05, lo + .22), (rd1 + .06, belt - .2), (rd1 + .06, top), (B, top)], .04))
    c.topline(lambda x, u: smin(.05, hw * .80 - x - u * 0, uc - .03 - u + .12 * (x / hw) ** 2, u - .16 - .22 * (x / hw) ** 2), .009, lambda m: m[:, 2] > Z - uc - .1)
    if not wagon: c.topline(lambda x, u: smin(.05, hw * .76 - x, L - .02 - u, u - ub - .05), .009, lambda m: m[:, 2] < -Z + (L - ub) + .1)
    else: c.b.line(lambda v: smin(.06, hw - .17 - np.abs(v[:, 0]), v[:, 1] - .58, H - .10 - v[:, 1]), .010, BLACK, lambda m: (m[:, 5] < -.3) & (m[:, 2] < -Z + 1)) if q == 0 else None
    # Nose: grille, lower intake, lamps.
    gy = (hn + gc) / 2; g = grille or {'hex': poly([(-1, hn - .17), (hw * .46, hn - .17), (hw * .56, gy + .02), (hw * .42, gc + .15), (-1, gc + .15)], .03), 'slim': poly([(-1, hn - .15), (hw * .62, hn - .135), (hw * .60, hn - .215), (-1, hn - .23)], .02), 'tall': rect(-1, hw * .40, gc + .22, hn - .08, .05), 'wide': poly([(-1, hn - .12), (hw * .66, hn - .12), (hw * .58, gy + .03), (-1, gy + .03)], .04), 'none': None, 'twin': rect(.03, hw * .33, gy + .02, hn - .12, .06)}[style]
    if g:
        c.front(lambda x, y: g(x, y) + .012, CHROME if light > .2 else GLOSS).front(g, BLACK)
        if q < 2: c.b.slats(0 if style == 'tall' else 1, np.arange(0 if style == 'tall' else gc, 1.3, .045), .014, CHROME if light > .2 else PLASTIC, BLACK, lambda m: (m[:, 2] > Z - .4) & (g(m[:, 0], m[:, 1]) > .004))
    if style != 'hex': lg = poly([(-1, gc + .17), (hw * .50, gc + .17), (hw * .60, gc + .075), (-1, gc + .065)], .02); c.front(lg, BLACK)
    fog = poly([(hw * .68, gc + .22), (hw * .88, gc + .28), (hw * .86, gc + .12), (hw * .72, gc + .11)], .02); c.front(fog, BLACK if not clad else PLASTIC)
    ly = hn - .135
    shape = {'slim': [(hw * .50, ly - .030), (hw * .56, ly + .025), (hw * 1.1, ly + .085), (hw * 1.1, ly - .005), (hw * .74, ly - .065)], 'big': [(hw * .52, ly - .09), (hw * .55, ly + .02), (hw * 1.1, ly + .10), (hw * 1.1, ly - .05), (hw * .76, ly - .13)], 'round': None, 'square': [(hw * .62, ly - .10), (hw * .62, ly + .06), (hw * 1.1, ly + .06), (hw * 1.1, ly - .10)]}[lamp]
    if shape is None:
        f = ell(hw * .72, ly - .03, .115, .115); c.front(lambda x, y: f(x, y) + .016, GLOSS).front(f, LENS).front(ell(hw * .72, ly - .03, .05, .05), HEAD); c.front(lambda x, y: .010 - np.abs(f(x, y) - .02), DRL)
    else:
        f = poly(shape, .015); c.front(lambda x, y: f(x, y) + .010, GLOSS).front(f, LENS)
        for x in (.66, .80): c.front(ell(hw * x, ly + (x - .7) * .18 - (.03 if lamp == 'big' else .008), .034, .026), HEAD)
        if q < 2: c.front(lambda x, y: np.minimum(f(x, y) - .006, .020 - f(x, y)) if lamp == 'slim' else np.minimum(f(x, y) - .005, y * 0 + .018 - np.abs(y - (ly - .07 + (x - hw * .5) * .0))), DRL)
    # Tail: lamps, dark valance, exhausts.
    ty = hd - .14 if not wagon else belt - .06
    tl = {'bar': poly([(-1, ty + .012), (hw * .5, ty + .020), (hw * 1.1, ty + .065), (hw * 1.1, ty - .055), (hw * .62, ty - .030), (-1, ty - .012)], .008), 'block': poly([(hw * .52, ty + .05), (hw * 1.1, ty + .07), (hw * 1.1, ty - .08), (hw * .60, ty - .07)], .02), 'tall': poly([(hw * .74, belt + .42), (hw * 1.1, belt + .42), (hw * 1.1, belt - .16), (hw * .70, belt - .14), (hw * .78, belt + .05)], .02), 'round': ell(hw * .70, ty - .01, .07, .07)}[taillamp]
    was, c.b.fine = c.b.fine, c.b.fine * .45
    c.back(lambda x, y: tl(x, y) + .008, GLOSS).back(tl, REDLENS).back(lambda x, y: np.minimum(tl(x, y) - .012, .016 - np.abs(tl(x, y) - .022)) if taillamp != 'bar' else tl(x, y) - .016, TAIL)
    if taillamp == 'block': c.back(lambda x, y: np.minimum(tl(x, y) - .006, .022 - np.abs(y - ty + .045)), AMBER)
    c.b.fine = was
    c.back(poly([(-1, gc + .17), (hw * .75, gc + .17), (hw * .84, 0), (-1, 0)], .02), PLASTIC); pr = rect(-1, .30, ty - .24 if not wagon else .62, ty - .10 if not wagon else .76, .02); c.back(pr, PLASTIC)
    if clad:
        for z, R_ in ((c.zf, r), (c.zr, r)): c.b.paint(lambda v: c.arch + .055 - np.hypot(v[:, 2] - z, v[:, 1] - R_), PLASTIC, lambda m: m[:, 3] > .3)
    c.side(lambda u, y: (sill or (gc + (.15 if clad else .055))) - y, PLASTIC)
    if roof != OWN: c.b.paint(lambda v: v[:, 1] - (H - .13), roof, lambda m: (m[:, 4] > .2) & (m[:, 1] > H - .2)) if True else None
    if glassroof and q < 2: c.b.paint(lambda v: smin(.05, hw * .60 - np.abs(v[:, 0]), c.u(v[:, 2]) - ut - .12, ur - .25 - c.u(v[:, 2])), WIN, lambda m: m[:, 4] > .8)
    for h_u in ([B - .17, rd1 - .10] if doors == 4 else [B - .17]): c.handle(h_u, belt - .085, CHROME if light else OWN)
    c.mirror(uc + .47, belt + .03, sz=1.15).plate(gc + .25 if style != 'slim' else gc + .22, ty - .17 if not wagon else .69)
    if q == 0:
        c.wiper(hb + .05, .10, .58)
        c.x.add(tube([(hw * .58, gc + .115, -Z + .25), (hw * .58, gc + .115, c.noseat(hw * .58, gc + .14, True) - .012)], .036, CHROME, 12)); c.x.add(loft([[(0 + a * .015, H + b * .045 - .02, -Z + (L - ur) + .05 + d) for a, b, d in ((0, 0, .11), (1, 0, .1), (.5, 1, -.02), (0, 1, -.03))], [(0 + a * .015, H - .03, -Z + (L - ur) + .05 + d) for a, b, d in ((0, 0, .11), (1, 0, .1), (.5, 1, -.02), (0, 1, -.03))]], GLOSS)) if not roof == CANVAS else None
    if rails and q < 2: x = hw - .10 - tum * .95; ys = np.linspace(belt, H + .1, 300); top = lambda u: ys[np.nonzero(c.F(np.full(300, x), ys, np.full(300, Z - u)) > 0)[0][-1]]; us = np.linspace(ut + .35, ur - .12, 9); c.x.add(tube([(x, top(us[0]) - .02, Z - us[0] + .05)] + [(x, top(u) + .035, Z - u) for u in us] + [(x, top(us[-1]) - .02, Z - us[-1] - .05)], .016, ALU, 6))
    c.wheels(rim, rimlab)
    if extra: extra(c)
    return c
def sedan(q, **o):
    d = dict(L=4.72, W=1.83, H=1.45, wb=2.80, fo=.86, r=.335, uc=1.32, ut=2.22, ur=3.45, ub=4.22, hb=.95, hn=.76, hd=1.05, belt=.94, hr=1.37); d.update(o); return modern(q, **d).done()

def pick_bed(c, u0, u1, floor, top, lab=PLASTIC):
    """A pickup's open bed."""
    hw = c.W / 2 - .12; Z = c.L / 2; z0, z1 = Z - u1, Z - u0; c.b.paint(lambda v: smin(.01, hw - np.abs(v[:, 0]), v[:, 2] - z0, z1 - v[:, 2]), None, lambda m: (m[:, 1] > top - .25) & (m[:, 4] > .2) & (m[:, 1] < top + .2))
    for x0, x1, a, b, y0, y1 in ((hw - .01, c.W / 2 - .06, z0 - .04, z1 + .04, top - .05, top + .012), (0, hw, z0 - .07, z0, top - .05, top + .012), (0, hw, z1, z1 + .05, top - .05, top + .012), (hw - .24, hw + .004, c.zr - .48, c.zr + .48, floor - .05, .88)): c.x.add(box(x0, x1, y0, y1, a, b, lab, .008))
    for P, n in (([(0, floor, z0), (hw, floor, z0), (hw, floor, z1), (0, floor, z1)], (0, 1, 0)), ([(hw, floor, z0), (hw, floor, z1), (hw, top, z1), (hw, top, z0)], (-1, 0, 0)), ([(0, floor, z0), (hw, floor, z0), (hw, top, z0), (0, top, z0)], (0, 0, 1)), ([(0, floor, z1), (hw, floor, z1), (hw, top, z1), (0, top, z1)], (0, 0, -1))): f = flat(P, lab); f.A[..., 3:6] = n; c.x.add(f)
def lightbar(c, u, y, w=.62, cols=(BLUEL, BLUEL)):
    z = c.L / 2 - u; c.x.add(box(0, w, y, y + .05, z - .12, z + .12, BLACK, .01)); c.x.add(box(.10, w, y + .05, y + .13, z - .11, z + .11, cols[0], .03)); c.x.add(box(0, .09, y + .05, y + .12, z - .10, z + .10, WHITE, .02))
def stripe(c, y0, y1, lab, checks=None, u0=.3, u1=99):
    c.side(lambda u, y: np.minimum(np.minimum(y - y0, y1 - y), np.minimum(u - u0, u1 - u)), lab)
    if checks: h = (y1 - y0) / 2; c.side(lambda u, y: np.minimum(np.minimum(np.minimum(y - y0, y1 - y), np.minimum(u - u0, u1 - u)), np.where((np.floor((y - y0) / h) % 2) == 0, .15 - np.abs(u % .6 - .15), .15 - np.abs((u + .3) % .6 - .15))), checks)

def classic(q, L, W, H, wb, fo, r, *, uc, ut, ur, ub, hb, hn, hd, belt, hr=None, gc=.20, doors=4, tum=.13, k=.08, kc=.08, roof=OWN, fins=0, strips=((.72, .05),), lamp=.095, lamps=1, grille='bars', rim='white', bow=(.14, .08), bumper=1, crown=.05, square=False, dlo=None, taill='round', hips=.0, cabk=.02, nose=None, tail=None, plan=None, ltone=None, wagon=False, wing=0.0, rear0=None):
    """Cars with chrome: bumpers, strips, round lamps."""
    hr = hr or H - .05; hw = W / 2; Z = L / 2
    low = [(-.3, hn - .06), (.04, hn), (.5, hn + (hb - hn) * .55), (uc * .75, hb - .02), (uc + .15, hb), ((uc + ub) / 2, belt), (ub, hd), (L - .15, hd - .03), (L + .3, hd - .12)]; cab = [(uc - .4, hb - .3), (uc, hb - .03), (ut, H - .06), (ut + .4, H), (max(ut + .7, ur - .5), H - .01), (ur, hr), (ub, hd - .02), (ub + .25, hd - .35)]
    sec = [(0, hw - .12), (gc, hw - .09), (gc + .12, hw - .025), (.5, hw), (belt - .15, hw - .01), (belt, hw - .05), (belt + .3, hw - .1), (H + .2, hw - .2)]; lx = None
    if fins: lx = lambda a, u, y: fins * ss(L * .62, L - .1, u) * ss(.66, .93, a) - .03 * ss(L * .62, L, u) * (1 - ss(.5, .8, a))
    if wing: lx = lambda a, u, y: wing * np.maximum(np.exp(-((u - fo) / .62) ** 4), .0) * ss(.45, .85, a) - wing * .2 * (u < uc)
    c = Body(q, L, W, H, wb, fo, r, gc, low, cab, nose or [(0, .14), (gc, .08), (gc + .2, .01), (hn - .12, .0), (hn + .2, .16)], tail or [(0, .16), (gc, .08), (gc + .2, .0), (hd - .1, .0), (hd + .25, .12)], sec, plan or [(-.2, .93), (.2, .965), (fo, .99), (L * .5, 1), (L - .6, .985), (L + .2, .92)], k=k, kc=kc, belt=belt, tum=tum, bow=bow, crown=crown, lowx=lx, flare=.008, crease=() if not hips else ((hips, .02, .07),), tyre=.17, cabk=cabk, cplan=[(0, .97), (ut, 1), (ur, .98), (L, .92)], wbow=.10)
    if roof != OWN: c.b.paint(lambda v: smin(.02, v[:, 1] - max(belt, hb) - .015, c.u(v[:, 2]) - uc + .25, ub + .12 - c.u(v[:, 2])), roof)
    c.screen(hb + .03, H - .10, .09, frame=False).screen(rear0 or hd + .06, hr - .09, .12, True, frame=False); y0, y1 = belt + .035, H - .13; yr = min(y1, hr - .09); sl = (ut - uc) / (H - .055 - hb); d = dlo or [(uc + .24, y0), (uc + .22 + sl * (y1 - y0) * .9, y1), (ur - .05, yr), (ub - .34, y0)]; win = poly(d, .04)
    c.side(lambda u, y: win(u, y) + .022, CHROME, belt - .02).side(win, WIN, belt - .02); B = uc + .22 + (ub - uc) * (.43 if doors == 4 else .62); c.side(lambda u, y: np.minimum(win(u, y) + .01, .030 - np.abs(u - B - (y - y0) * .05)), OWN if roof == OWN else roof, belt - .02)
    if ltone: c.side(lambda u, y: np.minimum(strips[0][0] - y, y - gc - .09), ltone)
    c.sideline(poly([(uc + .08, gc + .14), (B, gc + .13), (B, belt), (uc + .10, belt)], .05))
    if doors == 4: rd = min(c.u(c.zr) - .05, ub - .25); c.sideline(poly([(B, gc + .13), (c.u(c.zr) - c.arch - .06, gc + .14), (rd, belt - .25), (rd, belt), (B, belt)], .05))
    c.topline(lambda x, u: smin(.05, hw * .74 - x, uc - .05 - u, u - .10), .009, lambda m: m[:, 2] > Z - uc - .1).topline(lambda x, u: smin(.05, hw * .70 - x, L - .05 - u, u - ub - .06), .009, lambda m: m[:, 2] < -Z + L - ub + .1)
    gy = hn - .24; g = {'bars': rect(-1, hw * .58, gy - .09, gy + .08, .04), 'wide': rect(-1, hw * .96, gy - .08, gy + .10, .03), 'tall': rect(-1, hw * .22, gy - .12, gy + .20, .06), 'none': None, 'egg': ell(0, gy, hw * .62, .13)}[grille]
    if g: c.front(lambda x, y: g(x, y) + .016, CHROME).front(g, BLACK); c.b.slats(0 if grille == 'tall' else 1, np.arange(0, 1.3, .042), .017, CHROME, BLACK, lambda m: (m[:, 2] > Z - .4) & (g(m[:, 0], m[:, 1]) > .004)) if q < 2 else None
    ly = hn - .14
    for i in range(lamps):
        x = hw * .78 - i * (lamp * 2.2)
        if square: f = rect(x - lamp * 1.5, hw * 1.1 if i == 0 else x + lamp, ly - lamp * .8, ly + lamp * .6, .02); c.front(lambda x, y: f(x, y) + .012, CHROME).front(f, LENS).front(rect(x - lamp * .9, x + lamp * .4, ly - lamp * .6, ly + lamp * .3, .02), HEAD)
        else:
            z = c.noseat(x, ly); zz = z - .05; n = (28, 14, 8)[q]; c.x.add(lathe([(-.16, lamp * 1.0), (.02, lamp * 1.12), (.045, lamp * 1.08), (.045, lamp * .97)], n, CHROME, 'z', (x, ly, zz))).add(lathe([(.04, lamp * .97), (.06, lamp * .7), (.07, 0)], n, LENS, 'z', (x, ly, zz))).add(lathe([(.072, lamp * .42), (.078, 0)], n, HEAD, 'z', (x, ly, zz)))
    if bumper:
        for yy, rear in ((gc + .17, False), (gc + .20, True)):
            hx = min(c.surf(L - .32 if rear else .32, yy), hw) + .01; xs = np.linspace(0, hx, (14, 7, 4)[q]); P = []
            for x in xs: P.append([x, yy, (c.noseat(min(x, hx - .07), yy, rear)) * 1.0 + (-.07 if rear else .07) * (1 if x < hx - .06 else .3)])
            P += [[hx + .02, yy, P[-1][2] - (.30 if not rear else -.30)]]; G = []; hh = .075 * bumper; sg = -1 if rear else 1
            for p in P: G.append([(p[0], p[1] - hh, p[2] - sg * .03), (p[0], p[1] - hh * .6, p[2] + sg * .02), (p[0], p[1], p[2] + sg * .035), (p[0], p[1] + hh * .6, p[2] + sg * .02), (p[0], p[1] + hh, p[2] - sg * .03)])
            o = sheet(G, CHROME); sgn = np.sign((o.A[..., 5] * sg).mean()); o.A[..., 3:6] *= sgn; c.x.add(o)
            if bumper > .9 and q < 2: z = c.noseat(hw * .45, yy, rear) + sg * .09; c.x.add(box(hw * .45 - .03, hw * .45 + .03, yy - .11, yy + .13, z - .03, z + .03, CHROME, .025))
    for y, h in strips: c.strip([(.35, y), (L - .30, y + .03)], h * .6)
    ty = hd - .18 + fins * .6
    if taill == 'round': c.x.add(ball((hw * .80, ty, c.noseat(hw * .80, ty, True) - .0), (.055, .06, .05), TAIL if q == 2 else REDLENS, 10, 6)); c.back(lambda x, y: ell(hw * .80, ty, .075, .08)(x, y), CHROME)
    elif taill == 'fin': c.back(poly([(hw * .84, ty + .15), (hw * 1.1, ty + .15), (hw * 1.1, ty - .16), (hw * .80, ty - .12)], .02), REDLENS); c.x.add(lathe([(-.12, 0), (-.07, .035), (0, .05)], 10, REDLENS, 'z', (hw * .87, ty - .06, c.noseat(hw * .87, ty - .06, True) + .02)))
    else: f = rect(hw * .48, hw * 1.1, ty - .07, ty + .06, .01); c.back(lambda x, y: f(x, y) + .012, CHROME).back(f, REDLENS).back(lambda x, y: np.minimum(f(x, y) - .006, .02 - np.abs(y - ty + .03)), AMBER).back(lambda x, y: np.minimum(f(x, y) - .006, hw * .62 - x), WHITE)
    for hu in ([B - .18, (B + ub) / 2 + .18] if doors == 4 else [B - .18]): c.handle(hu, belt - .10, CHROME, .16)
    c.mirror(uc + .36, belt + .05, CHROME, .62).plate(gc + .17 if bumper else gc + .22, hd - .32, .24); c.wiper(hb + .07, .08, .45) if q == 0 else None
    if wagon and q < 2: pass
    c.wheels(rim, STEEL if rim == 'disc' else ALU); return c

def fender(pts, x0, x1, q, lab=OWN, dome=.07, skirt=.14):
    """A wing swept along (u, y) points, seen from above and below."""
    n = (26, 13, 7)[q]; P = np.array(pts, float); t = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]; f, g = curve(np.c_[t, P[:, 0]], .12), curve(np.c_[t, P[:, 1]], .12); s = np.linspace(0, t[-1], n); u, y = f(s), g(s); du, dy = np.gradient(u), np.gradient(y); l = np.hypot(du, dy); nu, ny = -dy / l, du / l; w = x1 - x0; S = [(0, 0), (.15, .55), (.40, 1), (.62, 1), (.82, .72), (.95, .1), (1.0, -.7), (1.0, -1.0 * skirt / dome)]; G = []
    for i in range(n): G.append([(x0 + a * w, y[i] + ny[i] * b * dome, -(u[i] + nu[i] * b * dome)) for a, b in S])
    o = sheet(G, lab); m = o.A.mean(1); o.A[..., 3:6] *= 1 if (o.A[..., 4].mean() + o.A[..., 3].mean()) > 0 else -1; b = Soup(o.A[:, ::-1].copy(), BLACK); b.A[..., :3] -= b.A[..., 3:6] * .012; b.A[..., 3:6] *= -1; return o + b
def vintage(q, L, *, bu, bw, hb, uc, H, ue, ww=.20, r=.36, wb=2.9, fo=.55, cw=1.42, belt=1.12, rim='wire', rimlab=ALU, lab=OWN, flat_=False, windows=((.0, .45), (.55, 1.0)), roof=None, tailu=None, bright=CHROME, rake=.10, W=1.72, kc=.10, spare=True, slope=.35, cargo=None, high=.0):
    """Motor cars with a narrow bonnet, separate wings and running boards. The bonnet runs from bu to uc, the cabin to ue."""
    Z = L / 2; hw = cw / 2; zf, zr = Z - fo, Z - fo - wb; tailu = tailu or ue + .25; gc = .42 + high
    def core(x, y, z):
        x = np.abs(x); u = Z - z; w = np.interp(u, [bu, uc - .15, uc + .25, ue - .5, tailu], [bw * .82, bw * 1.02, hw, hw, hw * .86]); t = ss(uc - .05, uc + .20, u); side = w - .05 * ((y - .7) / .5) ** 2 * (1 - t) - .05 * np.clip((y - belt) / (H - belt), 0, 1) * t - x
        top = np.interp(u, [bu, uc], [hb - .07, hb]) - .16 * (x / max(bw, .1)) ** 2 * .8 - y; bon = smin(.07, top, side, u - bu, uc + .3 - u)
        a = (H - belt); scr = (u - uc - rake * (y - hb) / a * 2 + .03 * 0) ; bk = (tailu - slope * np.clip((y - .7) / (H - .7), 0, 1.2) ** 1.6 - u) / np.sqrt(1 + (slope * 1.2) ** 2); cb = smin(kc, H - .05 * (x / hw) ** 2 - y, side, scr, bk); return smin(.03, np.maximum(bon, cb), y - gc)
    b = nets(core, (0, gc - .1, -Z - .2), (max(hw, W / 2) + .1, H + .12, Z + .1), (.055, .115, .23)[q]); c = Soup(); g1 = lambda m: m[:, 3] > .5; U = lambda v: Z - v[:, 2]; w0, w1 = uc + .18, tailu - slope * .55
    if roof: b.paint(lambda v: v[:, 1] - H + .13, roof, lambda m: m[:, 2] < Z - uc)
    for a, e in windows: f = poly([(w0 + a * (w1 - w0), belt + .03), (w0 + a * (w1 - w0) + (rake if a == 0 else 0), H - .17), (w0 + e * (w1 - w0) - (.04 if e == 1 else 0), H - .17), (w0 + e * (w1 - w0), belt + .03)], .05); b.paint(lambda v: f(U(v), v[:, 1]) + .018, bright if bright != CHROME else CHROME, g1).paint(lambda v: f(U(v), v[:, 1]), WIN, g1)
    if q == 0:
        for a, e in windows[:3]: f = poly([(w0 + a * (w1 - w0) - .05, gc + .08), (w0 + e * (w1 - w0) + .04, gc + .08), (w0 + e * (w1 - w0) + .04, H - .10), (w0 + a * (w1 - w0) - .05, H - .10)], .05); b.line(lambda v: f(U(v), v[:, 1]), .010, BLACK, g1)
        b.slats(2, [Z - uc + .22 + i * .055 for i in range(9)], .016, BLACK, OWN, lambda m: g1(m) & (m[:, 1] > .78 + high) & (m[:, 1] < hb - .24))
        b.line(lambda v: U(v) - uc + .05, .010, BLACK, lambda m: (m[:, 1] > .5) & (m[:, 2] > Z - uc - .1))
    b.paint(lambda v: smin(.03, hw - .17 - np.abs(v[:, 0]), H - .15 - v[:, 1], v[:, 1] - hb - .06), WIN, lambda m: (m[:, 5] > .5) & (m[:, 1] > hb)).paint(lambda v: smin(.05, .30 - np.abs(v[:, 0]), H - .22 - v[:, 1], v[:, 1] - belt - .12), WIN, lambda m: (m[:, 5] < -.3) & (m[:, 1] > belt))
    b.paint(lambda v: belt - .01 - v[:, 1] if False else np.minimum(v[:, 1] - belt + .035, belt - .005 - v[:, 1]), bright if bright == BRASS else OWN, g1)
    # Radiator with its bright shell, lamps, wings, boards, bumpers.
    gr = poly([(-1, .55 + high), (bw * .74, .55 + high), (bw * .80, hb - .30), (bw * .55, hb - .16), (-1, hb - .13)], .05); gt = lambda m: (m[:, 5] > .5) & (m[:, 2] > Z - bu - .2); b.paint(lambda v: gr(np.abs(v[:, 0]), v[:, 1]) + .05, bright, gt).paint(lambda v: gr(np.abs(v[:, 0]), v[:, 1]), BLACK, gt)
    if q < 2: b.slats(0, np.arange(0, bw, .034), .011, bright, BLACK, lambda m: gt(m) & (gr(m[:, 0], m[:, 1]) > .004))
    n = (24, 12, 8)[q]; lx, ly, lz = bw + .11, hb - .20, Z - bu - .12; c.add(lathe([(-.20, 0), (-.17, .05), (-.08, .095), (.03, .108), (.05, .105), (.05, .092)], n, bright, 'z', (lx, ly, lz), sharp=False)).add(lathe([(.045, .092), (.065, .05), (.07, 0)], n, LENS, 'z', (lx, ly, lz))).add(lathe([(.071, .035), (.075, 0)], n, HEAD, 'z', (lx, ly, lz))); c.add(tube([(0, ly - .11, lz - .04), (lx, ly - .11, lz - .04), (lx, ly - .06, lz - .04)], .018, bright, 6))
    x0, x1 = bw * .9, W / 2; fy = r * 2; uf, ur = fo, fo + wb; rb = .36 + high
    if flat_: fr = [(uf - r - .14, fy * .72), (uf - r * .55, fy + .02), (uf, fy + .09), (uf + r * .7, fy - .04), (uf + r + .18, rb + .10), (uf + r + .42, rb)]; rr = [(ur - r - .36, rb), (ur - r - .14, rb + .12), (ur - r * .6, fy), (ur, fy + .09), (ur + r * .7, fy + .01), (ur + r + .12, fy * .70)]; dm, sk = .018, .03
    else: fr = [(uf - r - .20, r * 1.0), (uf - r * .9, fy * .93), (uf - .05, fy + .15), (uf + r, fy - .06), (uf + r + .45, rb + .10), (uf + r + .78, rb)]; rr = [(ur - r - .36, rb), (ur - r - .10, fy * .72), (ur - r * .35, fy + .08), (ur + .05, fy + .13), (ur + r * .9, fy - .10), (ur + r + .22, r * .95)]; dm, sk = .065, .12
    for p, xx in ((fr, x0), (rr, hw - .10)): c.add(fender(p, xx, x1, q, OWN if not flat_ or lab == OWN else lab, dm, sk).move(z=Z))
    c.add(box(hw - .08, x1, rb - .04, rb, Z - ur + r + .30, Z - uf - r - .35, BLACK, .012)); c.add(box(0, .42, .36 + high, .50 + high, -Z + .3, Z - bu, BLACK)); c.add(tube([(0, r, zf), (x1 - .1, r, zf)], .035, BLACK, 6)).add(tube([(0, r, zr), (x1 - .1, r, zr)], .05, BLACK, 6))
    for zz, sg in ((Z - .03, 1), (-Z + .04, -1)): c.add(tube([(0, .50, zz), (W / 2 - .25, .50, zz - sg * .01), (W / 2 - .04, .50, zz - sg * .10)], .028 if flat_ else .042, bright if bright != BRASS else BLACK, 8 if q == 0 else 5)) if not (flat_ and sg > 0 and bright == BRASS) else None
    for z in (zf, zr): c.add(wheel(x1 - .05, z, r, ww if ww < .2 else .17, rim, q, rimlab).moves(3, 0, r, z))
    if spare and q < 2: c.add(wheel(0, 0, r * .95, .16, rim, max(q, 1), rimlab).move(yaw=np.pi / 2, y=.42, z=Z - tailu - .15, x=0).pick(slice(None)))
    c.add(ball((W / 2 - .18, fy * .98, Z - ur - r * 1.02 - .02), (.035, .045, .03), REDLENS, 8, 5)).add(box(.0, .18, .44, .54, Z - .035, Z - .02, PLATE))
    o = b + c
    if cargo: cargo(o, q, Z)
    return o.both()

# ------------------------------------------------------------------ the range
CARS = {}
def make(f, q, o): Soup.fine = (.045, .11, .4)[q]; c = f(q, **o); return c if isinstance(c, Soup) else c.done()
def add(name, f, **o): CARS[name] = (lambda q: make(f, q, o))
S = dict(L=4.72, W=1.83, H=1.45, wb=2.80, fo=.86, r=.335, uc=1.32, ut=2.22, ur=3.45, ub=4.22, hb=.94, hn=.75, hd=1.04, belt=.92, hr=1.37)
def M(**o): d = dict(S); d.update(o); return d
add('saloon', modern, **M(rim='twin'))
add('compact', modern, **M(L=4.55, W=1.79, H=1.44, wb=2.68, fo=.88, uc=1.20, ut=2.12, ur=3.35, ub=4.10, style='wide', lamp='big', taillamp='block', rim='ten', light=.3))
add('limousine', modern, **M(L=5.15, W=1.90, H=1.50, wb=3.08, fo=.90, r=.35, uc=1.52, ut=2.45, ur=3.85, ub=4.68, hb=.99, hn=.84, hd=1.10, belt=.96, hr=1.42, style='tall', light=1.0, rim='ten', taillamp='bar', rimlab=CHROME))
add('sports', modern, **M(L=4.42, W=1.87, H=1.26, wb=2.52, fo=.92, r=.345, uc=1.32, ut=2.22, ur=2.85, ub=3.95, hb=.86, hn=.66, hd=.93, belt=.84, hr=1.19, gc=.12, doors=2, style='hex', rim='five', tum=.20, rimlab=DKMETAL, taillamp='round', flare=.026))
add('coupe', modern, **M(L=4.68, W=1.85, H=1.38, wb=2.78, fo=.80, uc=1.48, ut=2.42, ur=3.15, ub=4.22, hb=.94, hn=.74, hd=1.02, belt=.91, hr=1.30, doors=2, style='twin', rim='twin', tum=.19))
add('hatch', modern, **M(L=4.25, W=1.80, H=1.48, wb=2.62, fo=.84, uc=1.08, ut=1.98, ur=3.70, ub=4.12, hb=.98, hn=.80, hd=1.0, belt=.95, hr=1.40, wagon=True, rim='five', lamp='big', taillamp='block', style='wide'))
add('city', modern, **M(L=3.58, W=1.63, H=1.50, wb=2.32, fo=.62, r=.295, uc=.78, ut=1.58, ur=3.12, ub=3.46, hb=.99, hn=.84, hd=1.0, belt=.95, hr=1.42, wagon=True, rim='cover', lamp='round', taillamp='round', style='slim', roof=GLOSS, doors=2, tum=.15))
add('estate', modern, **M(L=4.80, W=1.83, H=1.48, wb=2.84, fo=.87, uc=1.32, ut=2.22, ur=4.28, ub=4.68, wagon=True, rails=True, rim='ten', hr=1.42, style='hex', light=.3, taillamp='block'))
add('crossover', modern, **M(L=4.52, W=1.85, H=1.64, wb=2.68, fo=.87, r=.365, uc=1.20, ut=2.06, ur=3.90, ub=4.38, hb=1.10, hn=.94, hd=1.10, belt=1.06, hr=1.55, gc=.21, wagon=True, clad=True, rails=True, rim='five', style='hex', roof=GLOSS))
add('suv', modern, **M(L=5.0, W=1.97, H=1.80, wb=2.98, fo=.88, r=.395, uc=1.38, ut=2.20, ur=4.42, ub=4.90, hb=1.20, hn=1.05, hd=1.2, belt=1.15, hr=1.72, gc=.23, wagon=True, rails=True, rim='twin', style='tall', lamp='square', light=.5, taillamp='block', kc=.07))
add('offroad', modern, **M(L=4.62, W=1.90, H=1.90, wb=2.66, fo=.74, r=.41, uc=1.50, ut=1.78, ur=4.38, ub=4.54, hb=1.22, hn=1.14, hd=1.2, belt=1.18, hr=1.87, gc=.29, wagon=True, clad=True, rim='six', rimlab=DKMETAL, style='twin', lamp='round', taillamp='tall', k=.045, kc=.045, tum=.07, bow=(.06, .04)))
add('minivan', modern, **M(L=4.92, W=1.92, H=1.78, wb=3.02, fo=.93, r=.345, uc=.98, ut=2.12, ur=4.42, ub=4.82, hb=1.08, hn=.86, hd=1.06, belt=1.02, hr=1.70, wagon=True, rim='ten', style='slim', lamp='slim', taillamp='tall'))
add('supercar', modern, **M(L=4.55, W=1.98, H=1.16, wb=2.66, fo=1.02, r=.355, uc=.98, ut=2.08, ur=2.55, ub=3.75, hb=.82, hn=.62, hd=.92, belt=.83, hr=1.10, gc=.10, wing=.10, stop=.13, doors=2, style='none', rim='five', rimlab=DKMETAL, tum=.24, flare=.035, taillamp='bar', nose=[(0, .0), (.10, .0), (.20, .01), (.45, .10), (.7, .30)], dlo=None, crown=.02))
add('electric', modern, **M(L=4.76, W=1.89, H=1.44, wb=2.90, fo=.84, r=.35, uc=1.10, ut=2.22, ur=3.30, ub=4.42, hb=.92, hn=.70, hd=1.06, belt=.92, hr=1.36, style='none', rim='cover', glassroof=True, taillamp='bar', bow=(.26, .14)))
add('pod', modern, **M(L=4.35, W=1.88, H=1.62, wb=2.96, fo=.66, r=.37, uc=.42, ut=1.72, ur=3.35, ub=4.12, hb=.92, hn=.74, hd=1.02, belt=.90, hr=1.50, style='none', rim='turbine', glassroof=True, lamp='slim', taillamp='bar', bow=(.34, .22), k=.14, kc=.16, flare=.022, tum=.22))
def taxi(c): z = c.L / 2 - 2.55; c.x.add(box(0, .30, c.H - .01, c.H + .15, z - .09, z + .09, pal(EMIS, (1, .72, .15), 1.2), .04)); stripe(c, .66, .76, BLACK, WHITE, .95, 4.2)
def police(c): lightbar(c, 2.5, c.H - .005); stripe(c, .58, .80, pal(CAR, (.02, .06, .32)), pal(CAR, (.75, .76, .78)), .95, 4.25)
add('taxi', modern, **M(extra=taxi, style='wide', lamp='big', taillamp='block', rim='ten')); add('police', modern, **M(extra=police, style='wide', lamp='slim', taillamp='block', rim='five', rimlab=DKMETAL))
def pickup(q):
    c = modern(q, **M(L=5.35, W=1.93, H=1.82, wb=3.18, fo=.92, r=.395, uc=1.42, ut=2.18, ur=3.30, ub=3.62, hb=1.20, hn=1.08, hd=1.16, belt=1.14, hr=1.77, gc=.27, clad=True, rim='six', style='wide', lamp='square', taillamp='tall', k=.06, kc=.06, tum=.13, light=.4, dlo=[(1.72, 1.17), (2.24, 1.68), (3.26, 1.68), (3.40, 1.17)])); pick_bed(c, 3.72, 5.24, .72, 1.12); return c
add('pickup', pickup)
def van(q, high=0, kind=None):
    H = 1.98 + high; L = 4.95 + high * 1.0; c = modern(q, **M(L=L, W=1.94 + high * .1, H=H, wb=L - 1.95, fo=.94, r=.335, uc=.82, ut=1.72, ur=L - .28, ub=L - .05, hb=1.20, hn=.96, hd=1.15, belt=1.12, hr=H - .05, wagon=True, rim='disc', rimlab=STEEL, style='wide', lamp='big', taillamp='tall', k=.07, kc=.08, tum=.10, bow=(.20, .03), doors=2, dlo=[(1.10, 1.17), (1.66, 1.72), (2.18, 1.72), (2.18, 1.17)])); Z = L / 2
    c.sideline(poly([(2.34, .42), (3.52, .42), (3.52, H - .16), (2.34, H - .16)], .05)); c.b.line(lambda v: np.abs(v[:, 0]) - .006, .012, BLACK, lambda m: (m[:, 5] < -.4) & (m[:, 1] > .5)) if q == 0 else None; c.strip([(2.3, 1.08), (L - .2, 1.08)], .05, PLASTIC)
    if kind == 'ambulance':
        red = pal(CAR, (.62, .03, .02)); stripe(c, .74, .98, red, pal(CAR, (.75, .62, .05)), .9, L - .15); lightbar(c, 1.95, H - .01, .74); lightbar(c, L - .5, H - .01, .74)
        for a, b in ((.24, .08), (.08, .24)): c.side(lambda u, y: np.minimum(a - np.abs(u - 2.95), b - np.abs(y - 1.52)), red)
    if kind == 'mini':
        for a, e in ((2.34, 3.40), (3.50, L - .35)): f = poly([(a, 1.17), (a, H - .32), (e, H - .32), (e, 1.17)], .05); c.side(f, WIN)
    return c
add('van', van); add('panelvan', van, high=.55); add('ambulance', van, high=.62, kind='ambulance'); add('minibus', van, high=.50, kind='mini')

# ---- chrome years
add('finned', classic, L=5.35, W=1.98, H=1.50, wb=3.0, fo=.95, r=.355, uc=1.62, ut=2.30, ur=3.45, ub=4.05, hb=1.02, hn=.90, hd=.98, belt=.97, fins=.20, roof=CREAM, lamps=2, lamp=.085, grille='wide', taill='fin', strips=((.74, .07), (.50, .04)), bow=(.10, .05), ltone=None)
add('cruiser', classic, L=5.0, W=1.90, H=1.58, wb=2.92, fo=.88, r=.36, uc=1.55, ut=2.12, ur=3.40, ub=4.08, hb=1.06, hn=.95, hd=1.02, belt=1.02, roof=WHITE, lamps=1, lamp=.10, grille='wide', strips=((.78, .06),), k=.11, kc=.12, crown=.08, wing=.03)
add('beetle', classic, L=4.05, W=1.56, H=1.50, wb=2.40, fo=.76, r=.325, uc=1.22, ut=1.62, ur=2.55, ub=3.62, hb=.98, hn=.66, hd=.72, belt=.98, hr=1.40, doors=2, k=.17, kc=.17, crown=.14, grille='none', lamp=.088, rear0=1.10, cabk=.10, dlo=[(1.44, 1.02), (1.66, 1.35), (2.45, 1.34), (2.78, 1.02)], strips=(), bow=(.24, .24), nose=[(0, .10), (.3, .0), (.5, .02), (.75, .16), (.95, .42)], tail=[(0, .1), (.3, .0), (.55, .03), (.8, .2), (1.0, .5)], rim='white', plan=[(-.2, .72), (.25, .84), (.8, .97), (2, 1), (3.2, .97), (3.8, .84), (4.3, .7)])
add('bubble', classic, L=3.05, W=1.36, H=1.34, wb=1.86, fo=.55, r=.265, uc=.78, ut=1.18, ur=2.15, ub=2.82, hb=.90, hn=.72, hd=.82, belt=.86, hr=1.26, doors=2, k=.12, kc=.13, crown=.09, grille='none', lamp=.078, strips=((.66, .03),), bow=(.14, .12), bumper=.8, rim='disc', gc=.17)
add('mini', classic, L=3.10, W=1.42, H=1.35, wb=2.04, fo=.52, r=.255, uc=.82, ut=1.18, ur=2.70, ub=2.96, hb=.90, hn=.78, hd=.86, belt=.85, hr=1.28, doors=2, k=.07, kc=.07, grille='egg', lamp=.085, strips=((.28, .03),), roof=WHITE, bumper=.75, rim='disc', gc=.16, bow=(.08, .03))
add('sixties', classic, L=4.55, W=1.68, H=1.44, wb=2.58, fo=.80, r=.32, uc=1.42, ut=1.98, ur=3.18, ub=3.68, hb=.93, hn=.80, hd=.92, belt=.89, k=.055, kc=.06, lamps=2, lamp=.075, grille='bars', strips=((.72, .035),), rim='disc', taill='bar', bow=(.05, .04))
add('eighties', classic, L=4.60, W=1.72, H=1.41, wb=2.68, fo=.84, r=.315, uc=1.42, ut=2.08, ur=3.30, ub=3.78, hb=.91, hn=.76, hd=.95, belt=.89, k=.035, kc=.045, square=True, lamp=.09, grille='wide', strips=((.60, .05),), rim='disc', taill='bar', bow=(.04, .03), bumper=.85, crown=.02)
add('roadster', classic, L=3.95, W=1.55, H=1.22, wb=2.30, fo=.72, r=.32, uc=1.50, ut=1.78, ur=2.35, ub=2.85, hb=.86, hn=.74, hd=.84, belt=.80, doors=2, k=.10, kc=.07, crown=.07, grille='egg', lamp=.088, roof=CANVAS, strips=(), rim='wire', bow=(.12, .10), bumper=.7, gc=.16)
add('wagon50', classic, L=4.95, W=1.88, H=1.60, wb=2.90, fo=.88, r=.355, uc=1.52, ut=2.10, ur=4.40, ub=4.82, hb=1.04, hn=.92, hd=1.0, belt=1.0, hr=1.53, roof=CREAM, lamps=1, lamp=.10, grille='wide', strips=((.76, .06),), k=.08, kc=.08)

# ---- early motoring
add('oldCar', vintage, L=4.55, bu=.42, bw=.40, hb=1.20, uc=1.68, H=1.72, ue=3.85, tailu=4.25, slope=.50, belt=1.18)
add('oldLimo', vintage, L=5.3, bu=.45, bw=.42, hb=1.26, uc=2.00, H=1.80, ue=4.6, tailu=4.95, slope=.40, belt=1.24, wb=3.45, fo=.62, r=.38, windows=((0, .30), (.36, .64), (.70, 1)), roof=GLOSS)
add('oldCoupe', vintage, L=4.35, bu=.40, bw=.40, hb=1.16, uc=1.75, H=1.60, ue=3.3, tailu=4.05, slope=1.25, belt=1.13, windows=((0, .95),), wb=2.75)
add('firstCar', vintage, L=3.55, bu=.38, bw=.31, hb=1.22, uc=1.10, H=2.02, ue=2.7, tailu=2.95, slope=.03, belt=1.28, wb=2.54, fo=.48, r=.39, ww=.09, rim='wire', rimlab=WOOD, flat_=True, bright=BRASS, rake=.02, kc=.05, W=1.66, cw=1.30, roof=CANVAS, spare=False, windows=((0, .44), (.52, 1)))
def tourer(q):
    r = .40; o = vintage(q, L=3.9, bu=.40, bw=.32, hb=1.16, uc=1.28, H=1.24, ue=2.9, tailu=3.35, slope=.10, belt=1.22, wb=2.72, fo=.50, r=r, ww=.09, rimlab=WOOD, flat_=True, bright=BRASS, rake=.0, kc=.06, W=1.68, cw=1.26, spare=False, windows=()); m = o.A.mean(1); Z = 1.95; hw = .56
    o.paint(lambda v: smin(.03, hw - np.abs(v[:, 0]), v[:, 2] - (Z - 3.18), Z - 1.50 - v[:, 2]), INSIDE, lambda m: (m[:, 4] > .5) & (m[:, 1] > 1.1))
    a = Soup()
    for u in (2.05, 2.95): a.add(box(0, .54, 1.12, 1.30, Z - u - .02, Z - u + .36, LEATHER, .06)).add(box(0, .55, 1.2, 1.66, Z - u - .12, Z - u + .04, LEATHER, .06))
    for x in (.58,): a.add(tube([(x, 1.15, Z - 1.35), (x, 1.78, Z - 1.42)], .016, BRASS, 6)).add(tube([(x, 1.1, Z - 2.2), (x, 2.0, Z - 2.15)], .016, BLACK, 6)).add(tube([(x, 1.1, Z - 3.1), (x, 1.97, Z - 3.2)], .016, BLACK, 6))
    a.add(tube([(0, 1.78, Z - 1.42), (.58, 1.78, Z - 1.42)], .014, BRASS, 6)); g = flat([(0, 1.2, Z - 1.37), (.57, 1.2, Z - 1.37), (.57, 1.77, Z - 1.42), (0, 1.77, Z - 1.42)], WINL); a.add(g); g2 = Soup(g.A[:, ::-1].copy(), WINL); g2.A[..., 3:6] *= -1; a.add(g2)
    G = [[(-.0 + x * .66, 2.04 - .07 * x ** 4 - .05 * abs(u - 2.3) ** 2, Z - u) for x in np.linspace(0, 1, 7)] for u in np.linspace(1.40, 3.30, 9)]; t = sheet(G, CANVAS); t.A[..., 3:6] *= np.sign(t.A[..., 4].mean()); b = Soup(t.A.copy(), CANVAS); b.A[..., 3:6] *= -1; b.A[..., 1] -= .015; a.add(t).add(b); a = a.both()
    a.add(lathe([(0, .19), (.012, .205), (0, .22), (-.012, .205), (0, .19)], 20, WOOD, 'z').move(pitch=-.9, y=1.42, z=Z - 1.72, x=-.28)).add(tube([(-.28, 1.15, Z - 1.35), (-.28, 1.42, Z - 1.72)], .018, BRASS, 6)); return o + a
add('tourer', tourer)
def planks(o, q, Z, u0, u1, y=.95, w=.98, h=.50, load=True):
    o.add(box(0, w, y - .09, y, Z - u1, Z - u0, WOOD, .01)); o.add(box(.30, .42, .55, y - .09, Z - u1 + .1, Z - u0, BLACK))
    for k in range(3): yy = y + .02 + k * h / 3; o.add(box(w - .04, w, yy, yy + h / 3 - .025, Z - u1, Z - u0, WOOD)); o.add(box(0, w, yy, yy + h / 3 - .025, Z - u1, Z - u1 + .04, WOOD)); o.add(box(0, w, yy, yy + h / 3 - .025, Z - u0 - .04, Z - u0, WOOD))
    for u in np.linspace(u0 + .1, u1 - .1, 4): o.add(box(w, w + .03, y - .1, y + h, Z - u - .03, Z - u + .03, BLACK))
    if load and q < 2:
        for i, (x, zz, s) in enumerate(((.25, .5, .5), (.62, .45, .42), (.3, 1.2, .6), (.3, 2.0, .48), (.68, 1.9, .4))): z = Z - u0 - zz; o.add(box(x - s / 2 if x > .3 else 0, x + s / 2, y, y + s, z - s / 2, z + s / 2, WOOD if i % 2 else pal(PLANKS, (.36, .25, .14)), .01))
add('oldLorry', vintage, L=5.9, bu=.35, bw=.40, hb=1.38, uc=1.50, H=2.08, ue=2.45, tailu=2.72, slope=.03, belt=1.36, wb=3.55, fo=.62, r=.44, ww=.19, rim='disc', rimlab=STEEL, W=1.96, cw=1.52, windows=((0, .95),), spare=False, kc=.07, high=.08, cargo=lambda o, q, Z: planks(o, q, Z, 2.85, 5.85))
def oldvan(o, q, Z): o.add(loft([[(0, .78, z), (.92, .78, z), (.94, 1.0, z), (.94, 1.85, z), (.86, 2.08, z), (.5, 2.18, z), (0, 2.2, z)] for z in (Z - 2.75, Z - 4.95)], OWN, closed=False)); o.add(box(0, .80, 1.25, 1.62, Z - 4.97, Z - 4.94, CREAM)).add(box(.935, .955, 1.25, 1.62, Z - 4.5, Z - 3.1, CREAM)).add(box(.945, .958, 1.38, 1.50, Z - 4.3, Z - 3.3, pal(PAINT, (.05, .07, .03))))
add('oldVan', vintage, L=5.05, bu=.35, bw=.38, hb=1.24, uc=1.45, H=1.90, ue=2.45, tailu=2.72, slope=.03, belt=1.22, wb=3.05, fo=.58, r=.38, rim='disc', rimlab=STEEL, W=1.84, cw=1.46, windows=((0, .95),), spare=False, kc=.07, cargo=oldvan)
add('oldBus', vintage, L=7.6, bu=.32, bw=.44, hb=1.42, uc=1.42, H=2.72, ue=7.0, tailu=7.35, slope=.12, belt=1.50, wb=4.6, fo=.70, r=.47, ww=.2, rim='disc', rimlab=STEEL, W=2.20, cw=2.06, windows=tuple((i / 7 + .012, (i + 1) / 7 - .012) for i in range(7)), spare=False, roof=CREAM, kc=.14, high=.06)

# ------------------------------------------------------------------ big vehicles
def coachwork(q, L, W, H, wheels, r, *, k=.12, gc=.30, tum=.05, bow=(.18, .05), lean=.10, grid=.11, back=.02, crown=.04, trim=None):
    hw = W / 2; fo, wb = wheels; c = Body(q, L, W, H, wb, fo, r, gc, [(-.5, H - .02), (0, H - .01), (.8, H), (L - .8, H), (L + .5, H - .02)], None, [(0, .06), (gc, .03), (.7, .0), (1.1, .01), (H, lean + .05), (H + .3, lean + .1)], [(0, .08), (gc, .02), (1, 0), (H, back), (H + .3, back)], [(0, hw - .06), (gc, hw - .04), (gc + .2, hw), (1.2, hw), (H - .3, hw - tum), (H, hw - tum - .02), (H + .4, hw - tum - .05)], [(-.2, .985), (.4, 1), (L, 1)], k=k, bow=bow, grid=grid, crown=crown, tyre=.28); return c
def bigface(c, H, y0, y1, lamps='slim', sign=None, grille=None):
    hw = c.W / 2; f = rect(-1, hw - .10, y0, y1, .10); c.front(lambda x, y: f(x, y) + .05, GLOSS, 1.2).front(f, WIN, 1.2); c.back(rect(-1, hw - .30, y0 + .25, y1 - .1, .1), WIN, .5) if sign else None
    l = poly([(hw * .62, .86), (hw * .98, .92), (hw * .98, .72), (hw * .66, .68)], .03); c.front(lambda x, y: l(x, y) + .02, GLOSS).front(l, LENS).front(ell(hw * .74, .79, .055, .05), HEAD).front(ell(hw * .88, .81, .05, .045), HEAD).front(rect(hw * .66, hw * .96, .70, .715, 0), DRL); g = grille or rect(-1, hw * .70, .42, .60, .03); c.front(g, BLACK)
    t = rect(hw * .86, hw * .97, .75, 1.35, .02); c.back(lambda x, y: t(x, y) + .012, GLOSS).back(t, REDLENS).back(rect(hw * .88, hw * .95, 1.18, 1.32, .01), TAIL).back(rect(hw * .88, hw * .95, 1.0, 1.1, .01), AMBER); c.back(rect(-1, hw * .7, .5, 1.05, .03), PLASTIC); c.b.slats(1, np.arange(.55, 1, .06), .025, BLACK, PLASTIC, lambda m: m[:, 2] < .3 - c.L / 2) if c.q == 0 else None
    if sign: s = rect(-1, sign[2], sign[0], sign[1], .02); c.front(lambda x, y: s(x, y) + .03, BLACK, 1.3).front(rect(-1, sign[2] - .05, sign[0] + .05, sign[1] - .05, .01), pal(EMIS, (1, .5, .06), 1.2), 1.3)
def busglass(c, bays, y0, y1, doors=(), lower=.0, k=.06):
    """Windows joined by a dark band, from bay to bay; doors are glass to the floor."""
    a, b = bays[0], bays[-1]; f = poly([(a, y0 - .02), (b, y0 - .02), (b, y1 + .02), (a, y1 + .02)], .08); c.side(f, GLOSS)
    for p, r in zip(bays[:-1], bays[1:]): w = poly([(p + .05, y0 + .02), (r - .05, y0 + .02), (r - .05, y1 - .02), (p + .05, y1 - .02)], k); c.side(w, WINL if c.q < 2 else WIN); c.side(lambda u, y: np.minimum(w(u, y), .012 - np.abs(y - y1 + .32)), GLOSS) if c.q == 0 else None
def dooron(o, c, u0, u1, y1, side=1):
    for p, r in ((u0, (u0 + u1) / 2), ((u0 + u1) / 2, u1)):
        f = poly([(p, .36), (r, .36), (r, y1), (p, y1)], .05); g = poly([(p + .06, .50), (r - .06, .50), (r - .06, y1 - .08), (p + .06, y1 - .08)], .05)
        gate = lambda m: (m[:, 3] * side > .6); o.paint(lambda v: f(c.u(v[:, 2]), v[:, 1]), GLOSS, gate).paint(lambda v: g(c.u(v[:, 2]), v[:, 1]), WINL, gate)
def bus(q, L=12.0, H=3.05, kind='city', lab2=None):
    hw = 1.275; dd = kind == 'double'; co = kind == 'coach'; H = 4.35 if dd else 3.65 if co else H; r = .48; c = coachwork(q, L, 2.55, H, (2.65, L - 5.85 if not dd else L - 5.0), r, lean=.28 if co else .10, bow=(.28 if co else .20, .06), k=.16); y0, y1 = (1.72, 2.95) if co else (1.15, 2.42) if dd else (1.12, 2.55); n = int((L - 1.5) / 1.45); bays = list(np.linspace(.95, L - .5, n + 1)); bigface(c, H, .98 if not co else 1.15, 2.35 if dd else 2.55 if not co else 3.1, sign=(2.66, 2.90, .85) if not (co or dd) else (2.52, 2.80, .80) if dd else (3.2, 3.42, .5))
    busglass(c, bays, y0, y1)
    if dd: busglass(c, [.75] + bays[1:], 2.95, 3.92); f = rect(-1, 1.12, 2.98, 3.92, .1); c.front(lambda x, y: f(x, y) + .04, GLOSS, 1.3).front(f, WIN, 1.3); c.back(rect(-1, .95, 3.0, 3.85, .1), WIN)
    c.side(lambda u, y: .46 - y, PLASTIC)
    if co: f = curve([(0, .5), (4, .75), (8, 1.35), (L, 1.6)]); c.side(lambda u, y: np.minimum(f(u) - y, y - .46), GREY); [c.sideline(rect(u, u + 1.35, .5, 1.5, .03)) for u in (4.0, 5.4, 6.8)]
    else: c.side(lambda u, y: np.minimum(y - .62, .78 - y), WHITE)
    if q < 2: Z = L / 2; c.x.add(box(0, .85, H - .02, H + .22, Z - 5.4, Z - 2.6, WHITE, .10)).add(box(0, .8, H - .02, H + .16, Z - L + 1.2, Z - L + 3, WHITE, .08)) if not dd else None; x = hw + .02; c.x.add(tube([(hw - .1, 2.5 if not co else 3.1, Z - .25), (hw + .10, 2.55 if not co else 3.1, Z + .12), (hw + .16, 2.4 if not co else 2.9, Z + .18)], .025, BLACK, 6)).add(box(hw + .05, hw + .27, 1.85 if not co else 2.35, 2.4 if not co else 2.9, Z + .12, Z + .22, BLACK, .04))
    c.wheels('truck', w=.30).plate(.62, .62); o = c.done(); dooron(o, c, .78, 2.0, 2.45 if not co else 2.6); dooron(o, c, L / 2 - .4, L / 2 + .9, 2.42) if not co else None; return o
add('bus', bus); add('bendybus', bus, L=10.6); add('doubledecker', bus, L=10.9, kind='double'); add('coach', bus, L=13.0, kind='coach')
def axle(o, z, r, q, double=True, x=1.25):
    o.add(wheel(x, z, r, .28, 'truck', q).moves(3, 0, r, z)); o.add(lathe([(-.60, r), (-.32, r), (-.32, 0)], (24, 14, 8)[q], RUBBER, 'x').move(x, r, z)) if double else None; o.add(tube([(0, r, z), (x - .1, r, z)], .07, BLACK, 6))
def cab(q, L, high=3.0, d=2.15, tractor=True, lab=None):
    """A flat-fronted lorry cab at the head of a vehicle of length L; returns (half model, Z)."""
    W = 2.48; hw = W / 2; r = .50; c = coachwork(q, d, W, high, (1.35, 9), r, k=.15, lean=.26, bow=(.24, .0), grid=.085, gc=.42, tum=.07, crown=.05); ys = 1.62; f = poly([(-1, ys), (hw - .12, ys), (hw - .17, min(high - .45, 2.55)), (-1, min(high - .42, 2.58))], .08); c.front(lambda x, y: f(x, y) + .05, GLOSS, 1.0).front(f, WIN, 1.0)
    g = poly([(-1, .78), (hw * .66, .78), (hw * .74, 1.40), (-1, 1.46)], .05); c.front(g, BLACK); c.b.slats(1, np.arange(.84, 1.45, .10), .045, PLASTIC if lab is None else CHROME, BLACK, lambda m: (m[:, 2] > d / 2 - .4) & (g(m[:, 0], m[:, 1]) > .02)); l = poly([(hw * .66, .58), (hw * 1.1, .62), (hw * 1.1, .86), (hw * .72, .80)], .03); c.front(lambda x, y: l(x, y) + .02, GLOSS, .4).front(l, LENS, .4).front(ell(hw * .78, .70, .06, .055), HEAD).front(ell(hw * .90, .72, .05, .05), HEAD); c.front(rect(-1, hw * .55, .46, .66, .03), PLASTIC)
    if high > 3.2: s = rect(-1, .8, high - .36, high - .22, .03); c.front(s, GLOSS, 1.1); c.front(rect(.72, .80, high - .33, high - .25, .01), AMBER, 1.1)
    w = poly([(.45, ys), (.62, 2.45), (1.42, 2.45), (1.42, ys - .1), (.9, ys - .1)], .05); c.side(lambda u, y: w(u, y) + .03, GLOSS).side(w, WINL); c.sideline(poly([(.36, 1.05), (.50, 2.55), (1.55, 2.55), (1.55, 1.0)], .06)); c.side(lambda u, y: .74 - y, PLASTIC); c.handle(1.40, 1.36, BLACK)
    Z = d / 2; x = hw + .02; c.x.add(box(x + .06, x + .30, 1.75, 2.45, Z - .30, Z - .18, BLACK, .05)).add(tube([(x - .08, 2.4, Z - .45), (x + .18, 2.4, Z - .26)], .03, BLACK, 6)).add(tube([(x - .08, 1.8, Z - .45), (x + .18, 1.8, Z - .26)], .03, BLACK, 6)).add(box(hw - .32, hw - .02, .45, .52, Z - .78, Z - .50, STEEL)).add(box(hw - .32, hw - .02, .78, .84, Z - .78, Z - .52, STEEL))
    c.wheels('truck', w=.30); c.plate(.56, None); c.b.paint(lambda v: -v[:, 4] - .55, BLACK, lambda m: m[:, 1] < .75); o = (c.b + c.x).move(z=L / 2 - d / 2); k = part(3, 0, r, L / 2 - 1.35); o.U[o.U > 0] = k; o.add(box(.30, .44, .72, .98, -L / 2 + .15, L / 2 - 1.2, BLACK)); o.add(box(0, .9, .55, 1.0, L / 2 - d, L / 2 - 1.0, BLACK)); return o, L / 2
def tailend(o, z, y=.72, w=1.20): o.add(box(0, w, y - .06, y + .06, z - .02, z + .05, BLACK, .01)).add(box(w - .36, w - .04, y - .05, y + .05, z - .04, z, REDLENS)).add(box(w - .5, w - .38, y - .05, y + .05, z - .04, z, AMBER)).add(box(0, .26, y - .05, y + .05, z - .035, z - .01, PLATE)); return o
def panels(o, y0, y1, z0, z1, w=1.26, lab=WHITE, ribs=0, r=.03, trim=ALU):
    o.add(box(0, w, y0, y1, z0, z1, lab, r))
    for z in (z0 + .03, z1 - .03): o.add(box(w - .05, w + .012, y0, y1, z - .04, z + .04, trim))
    o.add(box(w - .05, w + .014, y0, y0 + .10, z0, z1, trim)).add(box(w - .05, w + .012, y1 - .08, y1, z0, z1, trim)); o.add(box(.004, .012, y0 + .1, y1 - .08, z0 - .012, z0, BLACK)); [o.add(tube([(x, y0 + .05, z0 - .03), (x, y1 - .05, z0 - .03)], .018, ALU, 5)) for x in (.35, .85)]
    for i in range(ribs): z = z0 + (i + .5) * (z1 - z0) / ribs; o.add(box(w, w + .03, y0 + .1, y1 - .08, z - .05, z + .05, lab, .012))
def guard(o, z0, z1, w=1.2): [o.add(box(w - .03, w, y, y + .11, z0, z1, ALU)) for y in (.55, .78)]; o.add(box(w - .5, w - .05, .55, .95, z0 + .1, z0 + .1 + (z1 - z0) * .4, DKMETAL, .1))
def lorry(q, L=8.4, high=2.75, kind='box'):
    o, Z = cab(q, L, high, 1.95 if kind != 'fire' else 2.9); axle(o, -Z + 1.75, .5, q); guard(o, -Z + 2.5, Z - 2.4); tailend(o, -Z + .05)
    if kind == 'box': panels(o, 1.06, 3.55, -Z, Z - 2.1, lab=WHITE); o.add(box(1.262, 1.27, 1.9, 2.75, -Z + 1.0, Z - 3.1, OWN)); o.add(loft([[(x, 2.72, Z - 1.7), (x, 2.9, Z - 1.25), (x, 3.45, Z - 1.95), (x, 2.72, Z - 1.95)] for x in (0, 1.05)], OWN))
    if kind == 'tipper':
        axle(o, -Z + 3.1, .5, q); a, b, w = -Z - .05, Z - 2.1, 1.25; lab = OWN; o.add(loft([[(0, 1.12, z), (1.05, 1.12, z), (w, 1.35, z), (w, 2.45, z), (w - .07, 2.45, z), (w - .10, 1.45, z), (0, 1.3, z)] for z in (a + .05, b)], lab)).add(box(0, w, 1.12, 2.5, a, a + .06, lab, .02)).add(box(0, w, 1.12, 2.65, b - .06, b, lab, .02)).add(box(0, 1.15, 2.6, 2.66, b, b + 1.0, lab, .02)); [o.add(box(w, w + .05, 1.3, 2.45, z - .05, z + .05, lab, .015)) for z in np.linspace(a + .4, b - .4, 6)]
        G = [[(x, 2.1 + .42 * np.cos(x * 1.2) * np.sin((i + .5) / 7 * np.pi) + .05 * np.sin(i * 2.3 + x * 9), a + .06 + (b - a - .12) * i / 7) for x in np.linspace(0, 1.17, 7)] for i in range(8)]; s = sheet(G, pal(PAINT, (.16, .125, .085))); s.A[..., 3:6] *= np.sign(s.A[..., 4].mean()); o.add(s)
    if kind == 'mixer':
        axle(o, -Z + 3.1, .5, q); dr = lathe([(-2.9, 0), (-2.9, .5), (-2.85, .62), (-2.2, .78), (-.9, 1.16), (.3, 1.16), (1.35, .55), (1.4, 0)], (32, 18, 10)[q], WHITE, 'z', sharp=False, a0=-np.pi / 2, a1=np.pi / 2); dr.paint(lambda v: .16 - np.abs((v[:, 2] * .55 + np.arctan2(v[:, 1], v[:, 0]) / (2 * np.pi) + 9) % 1 - .5), OWN, lambda m: m[:, 2] < 1.1); o.add(dr.move(pitch=-.20, y=2.35, z=-Z + 3.55, scale=(1, 1, 1.2))); o.add(box(0, 1.1, 1.05, 1.2, -Z + .2, Z - 2.1, BLACK)).add(box(0, .5, 1.2, 2.7, -Z + .35, -Z + .55, OWN)).add(box(0, .5, 1.2, 2.0, Z - 2.45, Z - 2.2, OWN)); o.add(loft([[(0, 1.9, -Z + .35), (.25, 1.95, -Z + .35), (.28, 2.1, -Z + .35)], [(0, 1.15, -Z - .55), (.2, 1.2, -Z - .55), (.22, 1.32, -Z - .55)]], STEEL))
    if kind == 'dust':
        axle(o, -Z + 3.1, .5, q); panels(o, 1.06, 3.3, -Z + 1.3, Z - 2.1, lab=OWN, ribs=5, trim=OWN); o.add(loft([[(x, .75, -Z + 1.32), (x, .7, -Z + .35), (x, 1.35, -Z - .05), (x, 2.5, -Z + .1), (x, 3.3, -Z + .75), (x, 3.3, -Z + 1.32)] for x in (0, 1.22)], OWN)); o.add(loft([[(x, .95, -Z + .12), (x, 1.45, -Z - .07), (x, 2.3, -Z + .05), (x, 2.3, -Z + .2), (x, 1.0, -Z + .3)] for x in (0, 1.0)], BLACK)); o.add(box(.9, 1.1, 3.3, 3.42, -Z + 1.0, -Z + 1.2, AMBER))
    if kind == 'tank':
        axle(o, -Z + 3.1, .5, q); E = lambda z, k: [(1.22 * k * np.sin(a), 1.95 + .88 * k * np.cos(a), z) for a in np.linspace(0, np.pi, 17)]; o.add(loft([E(-Z + .02, .7), E(-Z + .1, .96), E(-Z + .3, 1), E(Z - 2.4, 1), E(Z - 2.2, .96), E(Z - 2.1, .7)], ALU, closed=False)); o.add(box(0, .25, 2.82, 2.9, -Z + .5, Z - 2.6, STEEL)); [o.add(loft([[(x * 1.008, 1.95 + (y - 1.95) * 1.008, zz + d) for x, y, zz in E(z, 1)] for d in (-.05, .05)], OWN, closed=False, caps=False)) for z in np.linspace(-Z + .7, Z - 2.8, 4)]
    if kind == 'fire':
        a, b = -Z, Z - 3.0; sil = pal(METAL, (.40, .41, .42)); o.add(box(0, 1.25, .75, 3.0, a, b, OWN, .04)); [o.add(box(1.24, 1.265, 1.05, 2.5, a + .2 + i * (b - a - .3) / 4, a + .1 + (i + 1) * (b - a - .3) / 4, sil)) for i in range(4)]; [o.add(box(1.262, 1.275, 1.1 + j * .13, 1.13 + j * .13, a + .2, b - .2, DKMETAL)) for j in range(11)] if q == 0 else None; o.add(box(0, 1.256, .78, .95, a, b, pal(CAR, (.75, .62, .05)))); o.add(box(.2, 1.05, 2.68, 2.84, Z - 1.55, Z - 1.25, BLUEL, .05)).add(box(.9, 1.2, 3.0, 3.15, a + .1, a + .3, BLUEL, .04))
        for x in (.28, .78): o.add(box(x - .03, x + .03, 3.16, 3.26, a - .5, Z - 2.2, ALU))
        [o.add(tube([(.28, 3.21, z), (.78, 3.21, z)], .018, ALU, 5)) for z in np.arange(a - .4, Z - 2.3, .32)] if q < 2 else None
    return o.both()
add('boxlorry', lorry); add('tipper', lorry, L=8.2, kind='tipper'); add('mixer', lorry, L=7.8, kind='mixer'); add('dustcart', lorry, L=8.9, kind='dust'); add('tanker', lorry, L=9.2, kind='tank'); add('fireengine', lorry, L=8.3, high=2.7, kind='fire')
def artic(q, kind='box'):
    L = 16.2; o, Z = cab(q, L, 3.55, 2.3, lab=CHROME); o = o.pick(~((o.A[..., 2].min(1) < Z - 6.3) & (o.A[..., 1].max(1) < 1.0) & (o.A[..., 0].max(1) < .5))); o.add(loft([[(x, 3.5, Z - .55), (x, 3.98, Z - 1.6), (x, 3.98, Z - 2.0), (x, 3.4, Z - 2.1)] for x in (0, 1.12)], OWN)); o.add(box(.3, .44, .7, .98, Z - 6.3, Z - 1.5, BLACK)); axle(o, Z - 5.2, .5, q); [axle(o, -Z + 2.0 + i * 1.32, .5, q, False) for i in range(3)]; o.add(box(.9, 1.2, .5, 1.0, Z - 3.9, Z - 2.9, ALU, .12)); guard(o, -Z + 5.6, Z - 7.2); [o.add(box(.75, .9, .1, 1.1, Z - 7.2, Z - 7.05, DKMETAL))]; tailend(o, -Z + .05)
    if kind == 'box': panels(o, 1.12, 4.0, -Z, Z - 2.75, lab=WHITE); o.add(box(1.262, 1.271, 1.9, 3.2, -Z + 2, Z - 5.5, OWN))
    else: o.add(box(0, 1.22, 1.0, 1.2, -Z, Z - 2.9, BLACK)); panels(o, 1.2, 3.8, -Z + .05, Z - 3.0, lab=OWN, ribs=0, trim=OWN); [o.add(box(1.26, 1.285, 1.33, 3.68, z - .07, z + .07, OWN, .01)) for z in np.arange(-Z + .3, Z - 3.15, .28 if q < 2 else .8)]
    return o.both()
add('artic', artic); add('container', artic, kind='cont')
