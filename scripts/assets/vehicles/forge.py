"""Small modelling kit: smooth surfaces whose windows, doors, lamps and gaps are cut in exactly along implicit curves."""
import numpy as np

PAL, PALI = [], {}
def pal(mat, c, a=0.0):
    k = (mat, round(c[0], 4), round(c[1], 4), round(c[2], 4), round(a, 3))
    if k not in PALI: PALI[k] = len(PAL); PAL.append(k)
    return PALI[k]
GLASS, EMIS, PAINT, METAL, CAR, LINEN, PLANKS, CONC = 64, 65, 68, 69, 73, 36, 21, 9
OWN = pal(CAR, (1, 1, 1), -2); BLACK = pal(PAINT, (.014, .014, .015)); RUBBER = pal(PAINT, (.020, .020, .021)); PLASTIC = pal(PAINT, (.035, .036, .038)); GLOSS = pal(CAR, (.012, .012, .013))
WIN = pal(GLASS, (.035, .042, .046)); WINL = pal(GLASS, (.06, .07, .075), .5); CHROME = pal(METAL, (.66, .67, .68)); ALU = pal(METAL, (.46, .47, .48)); STEEL = pal(METAL, (.27, .28, .29)); DKMETAL = pal(METAL, (.10, .10, .11))
HEAD = pal(EMIS, (1, .96, .88), 5); DRL = pal(EMIS, (.92, .96, 1), 7); TAIL = pal(EMIS, (.62, .016, .012), 1.5); AMBER = pal(EMIS, (.85, .30, .02), .8); LENS = pal(GLASS, (.30, .31, .32)); REDLENS = pal(CAR, (.22, .008, .008)); PLATE = pal(PAINT, (.66, .66, .62)); WHITE = pal(CAR, (.70, .71, .71)); CREAM = pal(CAR, (.62, .57, .44)); GREY = pal(CAR, (.34, .35, .36)); INSIDE = pal(PAINT, (.05, .05, .052)); LEATHER = pal(PAINT, (.16, .07, .035)); WOOD = pal(PLANKS, (.28, .18, .09)); CANVAS = pal(LINEN, (.10, .09, .075)); BRASS = pal(METAL, (.55, .38, .12)); YELLOW = pal(CAR, (.72, .42, .02)); RED = pal(CAR, (.42, .018, .012)); BLUEL = pal(EMIS, (.05, .15, 1), 5); REDL = pal(EMIS, (1, .03, .02), 5)

def curve(pts, sm=0.0):
    """Smooth curve through points that never overshoots them; `sm` rounds it off further."""
    x = np.array([p[0] for p in pts], float); y = np.array([p[1] for p in pts], float); h = np.diff(x); d = np.diff(y) / h; m = np.zeros(len(x))
    if len(x) > 2:
        w1, w2 = 2 * h[1:] + h[:-1], h[1:] + 2 * h[:-1]; ok = d[:-1] * d[1:] > 0; m[1:-1][ok] = ((w1 + w2)[ok]) / (w1[ok] / d[:-1][ok] + w2[ok] / d[1:][ok]); m[0], m[-1] = d[0], d[-1]
    else: m[:] = d[0]
    def f(q):
        q = np.clip(np.asarray(q, float), x[0], x[-1]); i = np.clip(np.searchsorted(x, q, side='right') - 1, 0, len(x) - 2); t = (q - x[i]) / h[i]
        return (1 + 2 * t) * (1 - t) ** 2 * y[i] + t * (1 - t) ** 2 * h[i] * m[i] + t * t * (3 - 2 * t) * y[i + 1] + t * t * (t - 1) * h[i] * m[i + 1]
    if not sm: return f
    X = np.linspace(x[0], x[-1], int((x[-1] - x[0]) / (sm / 4)) + 2); k = np.arange(-12, 13); g = np.exp(-.5 * (k / 4) ** 2); g /= g.sum(); Y = f(X); pad = np.r_[2 * Y[0] - Y[12:0:-1], Y, 2 * Y[-1] - Y[-2:-14:-1]]; Y2 = np.convolve(pad, g, 'valid')
    return lambda q: np.interp(q, X, Y2)
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))
def smin(k, *f):
    """Smallest of several fields with rounded corners of about k."""
    r = f[0]
    for g in f[1:]: h = np.clip(.5 + .5 * (g - r) / k, 0, 1); r = g * (1 - h) + r * h - k * h * (1 - h)
    return r
def poly(pts, r=0.0):
    """Distance into a polygon (positive inside) with corners rounded by r."""
    P = np.array(pts, float); Q = np.roll(P, -1, 0)
    def f(u, v):
        d = np.full(np.shape(u), 1e9); ins = np.zeros(np.shape(u), bool)
        for a, b in zip(P, Q):
            e = b - a; wx, wy = u - a[0], v - a[1]; t = np.clip((wx * e[0] + wy * e[1]) / (e @ e), 0, 1); d = np.minimum(d, np.hypot(wx - e[0] * t, wy - e[1] * t)); c = (a[1] > v) != (b[1] > v); ins ^= c & (u < (b[0] - a[0]) * (v - a[1]) / (b[1] - a[1] + 1e-12) + a[0])
        return np.where(ins, d, -d) + r
    if r:      # shrink first, then grow back
        c = P.mean(0); n = []
        for a, b in zip(P, Q): e = b - a; m = np.array([e[1], -e[0]]) / np.hypot(*e); n.append(m if m @ (c - a) > 0 else -m)
        S = []
        for i in range(len(P)): a, b = n[i - 1], n[i]; S.append(P[i] + (a + b) * r / max(.2, 1 + a @ b))
        P = np.array(S); Q = np.roll(P, -1, 0)
    return f
def ell(cx, cy, a, b): return lambda u, v: (1 - np.hypot((u - cx) / a, (v - cy) / b)) * min(a, b)

PARTS = [(0, 0, 0, 0)]; PARTI = {}
def part(kind, x=0., y=0., z=0.):
    """A moving part: 1 landing gear, 2 turning about its own fore-and-aft axle, 3 rolling on a cross axle."""
    k = (kind, round(float(x), 3), round(float(y), 3), round(float(z), 3))
    if k not in PARTI: PARTI[k] = len(PARTS); PARTS.append(k)
    return PARTI[k]
class Soup:
    fine = .03
    def refine(s, field, size):
        """Smaller triangles where an edge of the field runs, so that small shapes come out true."""
        done = []; t = s
        for _ in range(5):
            A = t.A; 
            if not len(A): break
            e = np.linalg.norm(A[:, :, :3] - np.roll(A[:, :, :3], -1, 1), axis=2).max(1); f = field(A.reshape(-1, 7)).reshape(-1, 3); c = field(A.mean(1)); md = field(((A + np.roll(A, -1, 1)) / 2).reshape(-1, 7)).reshape(-1, 3); bent = np.maximum(np.abs(c - f.mean(1)), np.abs(md - (f + np.roll(f, -1, 1)) / 2).max(1)) > size * .11; m = (e > size) & bent & ((np.abs(c) < e * .55) | (f.min(1) * f.max(1) < 0))
            done.append(t.pick(~m)); t = t.pick(m)
            if not len(t.A): break
            a, b, c = t.A[:, 0], t.A[:, 1], t.A[:, 2]; ab, bc, ca = (a + b) / 2, (b + c) / 2, (c + a) / 2; t = Soup(np.concatenate([np.stack(k, 1) for k in ((a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca))]), np.tile(t.L, 4), np.tile(t.U, 4))
        o = t
        for d in done: o = d + o
        return o
    def slats(s, axis, at, w, label, over, gate=None):
        """Thin straight bars across whatever already carries the look `over`."""
        for p in at:
            m = s.L == over
            if gate is not None: m &= gate(s.A.mean(1))
            v = s.A[:, :, axis]; m &= (v.min(1) < p + w / 2) & (v.max(1) > p - w / 2); rest, t = s.pick(~m), s.pick(m)
            if not len(t.A): continue
            t, a = t.split(t.A[:, :, axis] - p + w / 2); o = t.pick(~a); u, b = t.pick(a).split(p + w / 2 - t.pick(a).A[:, :, axis]); u.L[b] = label; u = rest + o + u; s.A, s.L, s.U = u.A, u.L, u.U
        return s
    """Triangles with their own corners: place 0-2, normal 3-5, station 6; a palette entry and a moving part each."""
    def __init__(s, A=None, L=None, U=None):
        s.A = np.zeros((0, 3, 7)) if A is None else A; s.L = np.zeros(0, int) if L is None else np.broadcast_to(np.asarray(L, int), len(s.A)).copy(); s.U = np.zeros(len(s.A), int) if U is None else np.broadcast_to(np.asarray(U, int), len(s.A)).copy()
    def __add__(s, o): return Soup(np.r_[s.A, o.A], np.r_[s.L, o.L], np.r_[s.U, o.U])
    def add(s, o): s.A, s.L, s.U = np.r_[s.A, o.A], np.r_[s.L, o.L], np.r_[s.U, o.U]; return s
    def pick(s, m): return Soup(s.A[m], s.L[m], s.U[m])
    def split(s, g):
        """Cuts every triangle along g = 0. Returns soup and, for every triangle, whether g > 0."""
        g = np.where(np.abs(g) < 1e-6, 1e-6, g); pos = g > 0; c = pos.sum(1); whole = (c == 0) | (c == 3); A, L, U = s.A, s.L, s.U; outA, outL, outU, outS = [A[whole]], [L[whole]], [U[whole]], [c[whole] == 3]
        m = ~whole
        if m.any():
            a, gg, p = A[m], g[m], pos[m]; lone = np.where(c[m] == 1, np.argmax(p, 1), np.argmin(p, 1)); r = np.arange(len(a)); i0, i1, i2 = lone, (lone + 1) % 3, (lone + 2) % 3
            v0, v1, v2, g0, g1, g2 = a[r, i0], a[r, i1], a[r, i2], gg[r, i0], gg[r, i1], gg[r, i2]; t1, t2 = (g0 / (g0 - g1))[:, None], (g0 / (g0 - g2))[:, None]; q1, q2 = v0 + (v1 - v0) * t1, v0 + (v2 - v0) * t2; one = g0 > 0
            outA += [np.stack([v0, q1, q2], 1), np.stack([q1, v1, v2], 1), np.stack([q1, v2, q2], 1)]; outL += [L[m]] * 3; outU += [U[m]] * 3; outS += [one, ~one, ~one]
        return Soup(np.concatenate(outA), np.concatenate(outL), np.concatenate(outU)), np.concatenate(outS)
    def paint(s, field, label, gate=None):
        """Gives the part inside a field another look; `label` None takes it away. Fields and gates get x, y, z, station and normals."""
        if gate is not None: m = gate(s.A.mean(1)); rest, t = s.pick(~m), s.pick(m)
        else: rest, t = None, s
        if len(t.A) == 0: return s
        t = t.refine(field, s.fine); v = t.A.reshape(-1, 7); u, ins = t.split(field(v).reshape(-1, 3))
        if label is None: u = u.pick(~ins)
        else: u.L[ins] = label
        u = u if rest is None else rest + u; s.A, s.L, s.U = u.A, u.L, u.U; return s
    def line(s, field, w, label, gate=None):
        """A gap of width w along field = 0."""
        if gate is not None: m = gate(s.A.mean(1)); rest, t = s.pick(~m), s.pick(m)
        else: rest, t = None, s
        if len(t.A) == 0: return s
        u, a = t.split(field(t.A.reshape(-1, 7)).reshape(-1, 3) + w / 2); u2 = u.pick(a); o = u.pick(~a); u3, b = u2.split(field(u2.A.reshape(-1, 7)).reshape(-1, 3) - w / 2); u3.L[~b] = label
        u = o + u3; u = u if rest is None else rest + u; s.A, s.L, s.U = u.A, u.L, u.U; return s
    def move(s, x=0, y=0, z=0, yaw=0, pitch=0, roll=0, scale=1):
        A = s.A.copy(); R = np.eye(3)
        if roll: c, n = np.cos(roll), np.sin(roll); R = np.array([[c, -n, 0], [n, c, 0], [0, 0, 1]]) @ R
        if pitch: c, n = np.cos(pitch), np.sin(pitch); R = np.array([[1, 0, 0], [0, c, -n], [0, n, c]]) @ R
        if yaw: c, n = np.cos(yaw), np.sin(yaw); R = np.array([[c, 0, n], [0, 1, 0], [-n, 0, c]]) @ R
        sc = np.broadcast_to(np.asarray(scale, float), 3); A[..., :3] = (A[..., :3] * sc) @ R.T + np.array([x, y, z]); nn = (A[..., 3:6] / sc) @ R.T; A[..., 3:6] = nn / np.linalg.norm(nn, axis=-1, keepdims=True).clip(1e-9); return Soup(A, s.L, s.U)
    def mirror(s):
        A = s.A[:, ::-1].copy(); A[..., 0] *= -1; A[..., 3] *= -1; U = s.U.copy()
        for u in np.unique(U): k = PARTS[u]; U[s.U == u] = part(k[0], -k[1], *k[2:]) if u else 0
        return Soup(A, s.L, U)
    def moves(s, kind, x=0, y=0, z=0): s.U[:] = part(kind, x, y, z); return s
    def both(s): return s + s.mirror()

def sheet(G, label, st=None, closed=False, flip=False, N=None):
    """A smooth skin over a grid of points [rows, columns]; `closed` joins the last column to the first."""
    G = np.asarray(G, float); a, b = G.shape[:2]
    if N is None:
        dv = (np.roll(G, -1, 1) - np.roll(G, 1, 1)) if closed else np.gradient(G, axis=1); du = np.gradient(G, axis=0); N = np.cross(du, dv); l = np.linalg.norm(N, axis=-1, keepdims=True); N = np.where(l > 1e-9, N / l.clip(1e-9), 0)
        for _ in range(3):      # points where the grid pinches borrow from their neighbours
            bad = (np.linalg.norm(N, axis=-1) < .5)
            if not bad.any(): break
            M = np.roll(N, 1, 0) + np.roll(N, -1, 0) + np.roll(N, 1, 1) + np.roll(N, -1, 1); N[bad] = M[bad] / np.linalg.norm(M[bad], axis=-1, keepdims=True).clip(1e-9)
    if flip: N = -N
    st = np.zeros(a) if st is None else np.asarray(st); V = np.concatenate([G, N, np.broadcast_to(st.reshape(a, -1), (a, b))[..., None]], -1); J = np.arange(b if closed else b - 1); K = (J + 1) % b; I = np.arange(a - 1)[:, None]
    p, q, r, t = V[I, J], V[I, K], V[I + 1, K], V[I + 1, J]; A = np.r_[np.stack([p, q, r], 2).reshape(-1, 3, 7), np.stack([p, r, t], 2).reshape(-1, 3, 7)]; e = np.cross(A[:, 1, :3] - A[:, 0, :3], A[:, 2, :3] - A[:, 0, :3]); return Soup(A[np.linalg.norm(e, axis=1) > 1e-9], label)
def flat(P, label):
    """One flat face through the points, seen from the side its normal looks to."""
    P = np.asarray(P, float); n = np.zeros(3); c = P.mean(0)
    for i in range(len(P)): n += np.cross(P[i] - c, P[(i + 1) % len(P)] - c)
    n /= max(np.linalg.norm(n), 1e-9); A = np.zeros((len(P), 3, 7)); A[..., 3:6] = n
    for i in range(len(P)): A[i, 0, :3], A[i, 1, :3], A[i, 2, :3] = c, P[i], P[(i + 1) % len(P)]
    return Soup(A, label)
def box(x0, x1, y0, y1, z0, z1, label, r=0.0):
    """A box, its edges bevelled by r."""
    c = np.array([(x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2]); h = np.abs([x1 - x0, y1 - y0, z1 - z0]) / 2; o = Soup(); r = min(r, h.min() * .98)
    for k in range(3):
        i, j = (k + 1) % 3, (k + 2) % 3
        for sg in (-1, 1):
            q = []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)): v = np.zeros(3); v[k] = sg * h[k]; v[i] = a * (h[i] - r); v[j] = b * (h[j] - r); q.append(c + v)
            o.add(flat(q if sg > 0 else q[::-1], label))
            if r:
                for s2 in (-1, 1):
                    n = np.zeros(3); n[k] = sg; m = np.zeros(3); m[i] = s2; A = []
                    for b in (-1, 1): v = np.zeros(3); v[j] = b * (h[j] - r); p1 = v.copy(); p1[k] = sg * h[k]; p1[i] = s2 * (h[i] - r); p2 = v.copy(); p2[k] = sg * (h[k] - r); p2[i] = s2 * h[i]; A += [np.r_[c + p1, n, 0], np.r_[c + p2, m, 0]]
                    o.add(Soup(np.array([[A[0], A[1], A[3]], [A[0], A[3], A[2]]]), label))
    if r:
        for a in (-1, 1):
            for b in (-1, 1):
                for d in (-1, 1): e = np.array([a, b, d]); t = [np.r_[c + e * (h - r * (np.arange(3) != k)), (np.arange(3) == k) * e, 0] for k in range(3)]; o.add(Soup(np.array([t]), label))
    return o
def lathe(prof, n, label, axis='z', at=(0, 0, 0), a0=0, a1=2 * np.pi, labels=None, sharp=True):
    """A profile of (along, radius) turned round an axis; corners of more than 35 degrees stay sharp."""
    P = np.array(prof, float); o = Soup(); a = np.linspace(a0, a1, n + 1); c, s_ = np.cos(a), np.sin(a); E = np.diff(P, axis=0); E /= np.linalg.norm(E, axis=1, keepdims=True).clip(1e-9); M = np.stack([-E[:, 1], E[:, 0]], 1)
    def ring(p, m): return np.stack([c * p[1], s_ * p[1], np.full_like(c, p[0])], 1), np.stack([c * m[1], s_ * m[1], np.full_like(c, m[0])], 1)
    for i in range(len(E)):
        m0, m1 = M[i].copy(), M[i].copy()
        if i > 0 and (not sharp or M[i] @ M[i - 1] > .8): m0 = M[i] + M[i - 1]; m0 /= np.linalg.norm(m0)
        if i < len(E) - 1 and (not sharp or M[i] @ M[i + 1] > .8): m1 = M[i] + M[i + 1]; m1 /= np.linalg.norm(m1)
        (p, u), (q, v) = ring(P[i], m0), ring(P[i + 1], m1); o.add(sheet(np.stack([p, q]), label if labels is None else labels[i], N=np.stack([u, v])))
    A = o.A
    if axis == 'x': A[..., :6] = A[..., [2, 0, 1, 5, 3, 4]]
    if axis == 'y': A[..., :6] = A[..., [1, 2, 0, 4, 5, 3]]
    A[..., :3] += np.array(at); return o
def tube(pts, r, label, n=8, caps=True):
    """A round bar along points; r may differ at every point."""
    P = np.array(pts, float); R = np.broadcast_to(np.asarray(r, float), len(P)); T = np.gradient(P, axis=0) if len(P) > 2 else np.repeat(P[1:] - P[:1], 2, 0); T /= np.linalg.norm(T, axis=1, keepdims=True).clip(1e-9); up = np.array([0, 1., 0]) if abs(T[0][1]) < .9 else np.array([1., 0, 0]); a = np.linspace(0, 2 * np.pi, n, endpoint=False); G, N = [], []
    for p, t, q in zip(P, T, R): x = np.cross(up, t); x /= np.linalg.norm(x); y = np.cross(t, x); d = np.cos(a)[:, None] * x + np.sin(a)[:, None] * y; G.append(p + d * q); N.append(d); up = y if abs(y @ t) < .9 else up
    o = sheet(G, label, closed=True, N=np.array(N))
    if caps: o.add(flat(G[0][::-1], label)).add(flat(G[-1], label))
    return o
def ball(c, r, label, n=12, m=8):
    r = np.broadcast_to(np.asarray(r, float), 3); th = np.linspace(0, np.pi, m + 1)[:, None]; ph = np.linspace(0, 2 * np.pi, n, endpoint=False); D = np.stack([np.sin(th) * np.cos(ph), np.cos(th) * np.ones_like(ph), np.sin(th) * np.sin(ph)], -1); N = D / r; N /= np.linalg.norm(N, axis=-1, keepdims=True); return sheet(np.array(c) + D * r, label, closed=True, N=N)
def loft(rings, label, closed=True, caps=True, flip=False):
    G = np.array(rings, float)
    if len(G) == 2:      # a straight prism: flat faces, each looking out
        m = G.mean((0, 1)); o = Soup(); n = G.shape[1]; F = [[G[0][i], G[0][(i + 1) % n], G[1][(i + 1) % n], G[1][i]] for i in range(n if closed else n - 1)] + ([list(G[0]), list(G[1])] if caps else [])
        for k, f in enumerate(F):
            f = np.array(f); a = flat(f, label); nn = a.A[0, 0, 3:6]; g = G[0] if k < n else None; i = k; out = f.mean(0) - m
            if k < n and closed: e = G[0][(i + 1) % n] - G[0][i]; ax = G[1].mean(0) - G[0].mean(0); q = np.cross(e, ax); ar = sum(np.cross(G[0][j] - G[0][0], G[0][(j + 1) % n] - G[0][0]) for j in range(n)); out = q * np.sign(ar @ ax)
            o.add(a if nn @ out > 0 else flat(f[::-1], label))
        return o
    o = sheet(G, label, closed=closed, flip=flip); c = G.mean(1)
    # Look outwards.
    m = o.A.mean(1); i = np.argmin(((m[:, None, :3] - c[None]) ** 2).sum(-1), 1); out = ((m[:, :3] - c[i]) * m[:, 3:6]).sum(1).mean()
    if out < 0: o.A[..., 3:6] *= -1
    if caps:
        for g, d in ((G[0], c[0] - c[1]), (G[-1], c[-1] - c[-2])): f = flat(g, label); o.add(f if f.A[0, 0, 3:6] @ d > 0 else flat(g[::-1], label))
    return o
