"""Keeps hands out of the body in the working motions.

  python clear_hands.py <City folder>

Reads bodies.bin and every People/*.wsw. Where a hand would sink into the chest or the belly, the tool and both hands
are moved forward together until they are clear, and both arms are solved again. Where a forearm or an elbow would sink in,
the elbow is swung round the line from shoulder to hand, which leaves the hand where it is. Running it twice changes nothing more.
"""
import struct, json, glob, os, sys
import numpy as np

R = sys.argv[1].rstrip('/') + '/'
b = open(R + 'bodies.bin', 'rb').read(); n = struct.unpack('<I', b[4:8])[0]; HEAD = json.loads(b[8:8 + n])
DT = [('p', '<f4', 3), ('n', '<i2', 4), ('uv', '<f4', 2), ('j', 'u1', 4), ('w', 'u1', 4)]
REC = 12 + 80 * 8 + 56


def mats(q):
    x, y, z, w = q.T; return np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], 1).reshape(-1, 3, 3)


def mul(a, b):
    x, y, z, w = a; X, Y, Z, W = b; return np.array([w * X + x * W + y * Z - z * Y, w * Y - x * Z + y * W + z * X, w * Z + x * Y - y * X + z * W, w * W - x * X - y * Y - z * Z])


def swing(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); q = np.r_[np.cross(a, b), 1 + a @ b]; return q / np.linalg.norm(q)


class Figure:
    def __init__(s, sex):
        q = HEAD[sex][2]; v = np.frombuffer(b, dtype=DT, count=q['verts'], offset=8 + n + q['v']); P, N, J, W = v['p'].astype(float), v['n'][:, :3] / 32767.0, v['j'].astype(int), v['w'] / 255.0
        arm = (((J >= 35) & (J <= 71) & (J != 53)) * W).sum(1); hand = ((((J >= 37) & (J <= 52)) | ((J >= 56) & (J <= 71))) * W).sum(1) > 0.9; trunk = (arm < 0.05) & (P[:, 1] > 0.92) & (P[:, 1] < 1.46)
        s.h = P[hand], J[hand], W[hand]; s.t = P[trunk], J[trunk], W[trunk]; s.n = N[trunk]
    def pose(s, part, M, at, rest): P, J, W = part; return sum(W[:, k, None] * (np.einsum('nij,nj->ni', M[J[:, k]], P - rest[J[:, k]]) + at[J[:, k]]) for k in range(4))
    def depth(s, A, B, Nn):
        D = ((A[:, None] - B[None]) ** 2).sum(2); i = D.argmin(1); d = -((A - B[i]) * Nn[i]).sum(1); d[D.min(1) > 0.012] = 0; return max(0, d.max())


FIG = {s: Figure(s) for s in ('male', 'female')}; done = {}
for path in sorted(glob.glob(R + 'People/*.wsw')):
    d = bytearray(open(path, 'rb').read()); m = struct.unpack('<I', d[4:8])[0]; w = json.loads(d[8:8 + m]); rest = np.array(w['rest']).reshape(-1, 3); up = w['parents']; fig = FIG['female' if 'Female' in path else 'male']; said = []
    for c in w['clips']:
        if c['name'] not in ('Dig', 'Sweep', 'Rod', 'Hoe', 'Strike', 'Stir', 'Staff'): continue
        F = range(c['start'], c['start'] + c['frames']); state = []; key = (w['rest'].__repr__(), c['name'], bytes(d[8 + m + c['start'] * REC:8 + m + (c['start'] + 1) * REC]))
        for f in F:
            o = 8 + m + f * REC; root = np.frombuffer(d, '<f4', 3, o).astype(float); q = np.frombuffer(d, '<i2', 320, o + 12).reshape(80, 4).astype(float); q /= np.linalg.norm(q, axis=1)[:, None]; M = mats(q); at = np.zeros((80, 3))
            for i in range(80): at[i] = root if up[i] < 0 else at[up[i]] + M[up[i]] @ (rest[i] - rest[up[i]])
            fwd = M[3] @ np.array([0, 0, 1.0]); fwd[1] *= 0.3; state.append((o, q, M, at, fwd / np.linalg.norm(fwd)))
        if key not in done:
            need = []
            for o, q, M, at, fwd in state:
                A = fig.pose(fig.h, M, at, rest); B = fig.pose(fig.t, M, at, rest); Nn = np.einsum('nij,nj->ni', M[fig.t[1][:, 0]], fig.n); a = 0.0
                while a < 0.20 and fig.depth(A + fwd * a, B, Nn) > 0.003: a += 0.01
                need.append(a)
            a = np.array(need); raw = a.max(); a = np.maximum.reduce([np.roll(a, k) for k in (-2, -1, 0, 1, 2)]); a = sum(np.roll(a, k) * g for k, g in ((-2, 0.1), (-1, 0.2), (0, 0.4), (1, 0.2), (2, 0.1))); done[key] = (a, raw)
        a, raw = done[key]
        if raw <= 0.011: continue
        said.append(f"{c['name']} {raw * 100:.0f} cm")
        for (o, q, M, at, fwd), x in zip(state, a):
            for u in (35, 54):
                s_, e, h = at[u], at[u + 1], at[u + 2]; g = h + fwd * x; l1, l2 = np.linalg.norm(e - s_), np.linalg.norm(h - e); v = g - s_; L = min(np.linalg.norm(v), (l1 + l2) * 0.998); v = v / np.linalg.norm(v)
                k = (l1 * l1 - l2 * l2 + L * L) / (2 * L); p = (e - s_) - v * ((e - s_) @ v); p /= np.linalg.norm(p); e2 = s_ + v * k + p * np.sqrt(max(0, l1 * l1 - k * k)); g = s_ + v * L
                for bone, r in ((u, swing(e - s_, e2 - s_)), (u + 1, swing(h - e, g - e2))): z = mul(r, q[bone]); struct.pack_into('<4h', d, o + 12 + bone * 8, *[int(round(t * 32767)) for t in z / np.linalg.norm(z)])
            for slot in range(2):
                i = o + 12 + 80 * 8 + slot * 28; t = np.array(struct.unpack_from('<7f', d, i))
                if (t[3:] ** 2).sum() > 0.5: struct.pack_into('<3f', d, i, *(t[:3] + fwd * x))
    for c in w['clips']:
        key = (w['rest'].__repr__(), c['name'], bytes(d[8 + m + c['start'] * REC:8 + m + (c['start'] + 1) * REC]), 'elbow'); state = []
        for f in range(c['start'], c['start'] + c['frames']):
            o = 8 + m + f * REC; root = np.frombuffer(d, '<f4', 3, o).astype(float); q = np.frombuffer(d, '<i2', 320, o + 12).reshape(80, 4).astype(float); q /= np.linalg.norm(q, axis=1)[:, None]; M = mats(q); at = np.zeros((80, 3))
            for i in range(80): at[i] = root if up[i] < 0 else at[up[i]] + M[up[i]] @ (rest[i] - rest[up[i]])
            state.append((o, q, M, at))
        def round_(at, u, a):      # where the elbow comes to when it is swung by an angle
            v = at[u + 2] - at[u]; v = v / np.linalg.norm(v); r = at[u + 1] - at[u]; return at[u] + r * np.cos(a) + np.cross(v, r) * np.sin(a) + v * (v @ r) * (1 - np.cos(a))
        if key not in done:
            turn = {}; worst = 0
            for u in (35, 54):
                want = {1: [], -1: []}; first = []
                for o, q, M, at in state:
                    B = fig.pose(fig.t, M, at, rest)[::3]; Nn = np.einsum('nij,nj->ni', M[fig.t[1][::3, 0]], fig.n[::3])
                    def deep(a):
                        e = round_(at, u, a); A = np.array([at[u] + (e - at[u]) * t for t in (0.75, 0.9)] + [e + (at[u + 2] - e) * t for t in (0, 0.15, 0.3, 0.45, 0.6, 0.75, 0.9)]); D = ((A[:, None] - B[None]) ** 2).sum(2); i = D.argmin(1); return max(0, (0.036 - ((A - B[i]) * Nn[i]).sum(1)).max())
                    d0 = deep(0); first.append(d0)
                    for sign in want:
                        best, a = (d0, 0.0), 0.0
                        while best[0] > 0.012 and a < 1.75:
                            a += 0.07; x = deep(sign * a)
                            if x < best[0] - 0.001: best = (x, a)
                        want[sign].append(best)
                if max(first) < 0.022: continue
                sign = min(want, key=lambda s: sum(x[0] * 20 + x[1] * 0.3 for x in want[s])); a = np.array([x[1] for x in want[sign]]); loop = [np.roll(a, k) for k in (-2, -1, 0, 1, 2)]; a = np.maximum.reduce(loop)
                a = sum(np.roll(a, k) * g for k, g in ((-2, 0.15), (-1, 0.2), (0, 0.3), (1, 0.2), (2, 0.15))); turn[u] = (a * sign, max(first), max(x[0] for x in want[sign]))
            done[key] = turn
        for u, (a, was, now) in done[key].items():
            said.append(f"{c['name']} elbow {was * 100:.0f}->{now * 100:.0f} cm")
            for (o, q, M, at), x in zip(state, a):
                e, e2, s_, h = at[u + 1], round_(at, u, x), at[u], at[u + 2]
                for bone, r in ((u, swing(e - s_, e2 - s_)), (u + 1, swing(h - e, h - e2))): z = mul(r, q[bone]); struct.pack_into('<4h', d, o + 12 + bone * 8, *[int(round(t * 32767)) for t in z / np.linalg.norm(z)])
    if said: open(path, 'wb').write(d)
    print(os.path.basename(path), ', '.join(said) or 'clear')
