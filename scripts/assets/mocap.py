"""Recorded movements from the CMU Graphics Lab Motion Capture Database (free for any use) in BVH form.

`Take` reads a stretch of one as a loop: the turn of every bone from a T-pose and the places of the
joints, hips at the origin, facing +Z, in leg lengths of 0.81 m.
"""
import numpy as np

def read(path, step=4):
    T = open(path, errors='replace').read().split('MOTION'); tok = T[0].split(); J, par, off, ch, st, i = [], [], [], [], [], 0
    while i < len(tok):
        t = tok[i]
        if t in ('ROOT', 'JOINT'): J.append(tok[i + 1]); par.append(st[-1] if st else -1); ch.append([]); off.append(None); i += 2; cur = len(J) - 1
        elif t == 'End': J.append(J[st[-1]] + '_end'); par.append(st[-1]); ch.append([]); off.append(None); cur = len(J) - 1; i += 2
        elif t == '{': st.append(cur); i += 1
        elif t == '}': st.pop(); i += 1
        elif t == 'OFFSET': off[cur] = [float(x) for x in tok[i + 1:i + 4]]; i += 4
        elif t == 'CHANNELS': n = int(tok[i + 1]); ch[cur] = tok[i + 2:i + 2 + n]; i += 2 + n
        else: i += 1
    L = T[1].strip().split('\n'); dt = float(L[1].split(':')[1]); D = np.array([[float(x) for x in l.split()] for l in L[2:][::step]]); F = len(D); off = np.array(off); k = 0; R = np.zeros((F, len(J), 3, 3)); P = np.zeros((F, len(J), 3))
    def ax(a, d): c, s = np.cos(np.radians(d)), np.sin(np.radians(d)); M = np.zeros((F, 3, 3)); i = 'XYZ'.index(a); j, l = (i + 1) % 3, (i + 2) % 3; M[:, i, i] = 1; M[:, j, j] = c; M[:, l, l] = c; M[:, j, l] = -s; M[:, l, j] = s; return M
    for n in range(len(J)):
        r = np.broadcast_to(np.eye(3), (F, 3, 3)).copy(); t = np.broadcast_to(off[n], (F, 3)).copy()
        for c in ch[n]:
            if 'rot' in c: r = r @ ax(c[0], D[:, k])
            else: a = 'XYZ'.index(c[0]); t[:, a] = D[:, k] + (0 if par[n] < 0 else off[n][a])
            k += 1
        p = par[n]
        if p < 0: R[:, n], P[:, n] = r, t
        else: R[:, n] = R[:, p] @ r; P[:, n] = P[:, p] + np.einsum('fij,j->fi', R[:, p], off[n])
    leg = np.linalg.norm(off[J.index('LeftLeg')]) + np.linalg.norm(off[J.index('LeftFoot')]); return J, P, R, dt * step, leg

def smooth(A, n):
    """Takes the tremble out of a track."""
    if n < 1: return A
    k = np.exp(-.5 * (np.arange(-3 * n, 3 * n + 1) / n) ** 2); k /= k.sum(); pad = np.concatenate([np.repeat(A[:1], 3 * n, 0), A, np.repeat(A[-1:], 3 * n, 0)]); return np.stack([np.tensordot(k, pad[i:i + len(k)], 1) for i in range(len(A))])
def pure(m): u, _, v = np.linalg.svd(m); return u @ v

class Take:
    def __init__(s, path, a, b, mirror=False, fade=0.25, calm=1, face=0.0):
        """Seconds `a` to `b`, the last `fade` of them melting into what came before `a`."""
        J, P, R, s.dt, leg = read(path); s.a, s.b, s.fade = a, b, fade; i, j = int(a / s.dt), int(b / s.dt) + 1; ix = {n: q for q, n in enumerate(J)}
        if mirror: P = P * [-1, 1, 1]; R = R * np.array([[1, -1, -1], [-1, 1, 1], [-1, 1, 1]]); ix = {(n.replace('Left', 'Right') if 'Left' in n else n.replace('Right', 'Left')): q for n, q in ix.items()}
        k = 0.81 / leg; mid = (P[:, ix['LeftUpLeg']] + P[:, ix['RightUpLeg']]) / 2; c = mid[i:j].mean(0); h = (P[i:j, ix['LeftUpLeg']] - P[i:j, ix['RightUpLeg']]).mean(0); q = np.arctan2(h[2], h[0]) + face; H = np.array([[np.cos(q), 0, np.sin(q)], [0, 1, 0], [-np.sin(q), 0, np.cos(q)]])
        feet = P[i:j][:, [ix['LeftFoot'], ix['RightFoot']], 1]; c = np.array([c[0], np.percentile(feet, 10), c[2]]); s.P = {n: smooth((P[:, q] - c) @ H.T * k, calm) for n, q in ix.items()}; s.R = {n: smooth(H @ R[:, q], calm) for n, q in ix.items()}; s.hip = smooth((mid - c) @ H.T * k, calm)
        s.flat = {S: (lambda t, low: float(np.median(np.arctan2(-t[low, 1], np.hypot(t[low, 0], t[low, 2])))))(s.P[S + 'ToeBase'] - s.P[S + 'Foot'], s.P[S + 'Foot'][:, 1] < 0.03) for S in ('Left', 'Right')}      # how a standing foot points
    def _raw(s, t):
        f = np.clip(t / s.dt, 1, len(s.hip) - 1.001); i = int(f); w = f - i; return {n: p[i] * (1 - w) + p[i + 1] * w for n, p in s.P.items()}, {n: r[i] * (1 - w) + r[i + 1] * w for n, r in s.R.items()}, s.hip[i] * (1 - w) + s.hip[i + 1] * w
    def at(s, t):
        """Places, turns and the middle of the hips at second `t` of the recording."""
        t = s.a + (t - s.a) % (s.b - s.a); P, R, h = s._raw(t)
        if t > s.b - s.fade:
            w = (t - s.b + s.fade) / s.fade; w = w * w * (3 - 2 * w); Q, S, g = s._raw(t - (s.b - s.a)); P = {n: P[n] * (1 - w) + Q[n] * w for n in P}; R = {n: R[n] * (1 - w) + S[n] * w for n in R}; h = h * (1 - w) + g * w
        return P, {n: pure(r) for n, r in R.items()}, h
