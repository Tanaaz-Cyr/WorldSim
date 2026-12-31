"""Builds the working motions of WorldSim's townspeople from Microsoft Rocketbox (MIT).

  python build_workers.py <rocketbox dir> <out dir> <avatar> [<avatar> ...]      -> .wsw

Bench and upright work are motion capture; the rest is solved for each person's own
proportions, with hands closed round the tool. A .wsw holds "WSW1", u32 JSON length, JSON
header, then per frame the position of the first bone (3 floats), every bone's turn from
its rest pose (quaternion, 4 x int16), and two item tracks (right hand, left hand or
load) as position and quaternion (7 floats each, all zero = empty hand).
"""
import sys
ARGS = sys.argv[1:]; sys.argv = [sys.argv[0], ARGS[0], ARGS[1], 'none']
from build_soldiers import *

NAMES = ARGS[2:]
X, Y, Z = np.eye(3)
TAU = 2 * math.pi


def quat(R):
    """x, y, z, w"""
    q = Matrix(R.tolist()).to_quaternion(); return np.array([q.x, q.y, q.z, q.w])

class Worker(Builder):
    def __init__(s, g, clips): s.g = g; s.meta, s.n, s.poses, s.items = [], 0, [], []; s.clips = clips; s.idle, _ = clips['idle'].poses(g); s.k = g.leg / 0.81
    def loop(s, name, seconds, fn, fps=10, stride=0.0, n=None):
        n = n or max(6, round(seconds * fps))
        for i in range(n):
            P, W, O = fn(i / n); s.poses.append((P.p[0].copy(), [quat(P.R[b] @ s.g.R0[b].T) for b in range(len(s.g.bones))])); s.items.append([np.zeros(7) if w is None else np.r_[w[0], quat(np.asarray(w[1]))] for w in (W, O)])
        s.meta.append(dict(name=name, start=s.n, frames=n, seconds=round(seconds, 3), stride=round(float(stride), 3))); s.n += n

    # ---- bodies ----
    def body(s, bend=0.0, low=0.0, back=0.0, yaw=0.0, roll=0.0, l=(0.15, 0, 0.12), r=(-0.15, 0, -0.10), feet=(0.25, -0.35), hips=0.55, side=0.0):
        """Bends from the hips as well as the back, feet staying where they are."""
        P = s.idle[0].copy(); g = s.g; o = P.at(B + 'Pelvis').copy(); P.move([side - o[0], -low, -back - o[2]])
        P.turn(B + 'Pelvis', rot(Y, yaw * 0.35) @ rot(X, bend * hips)); g.feet(P, l, r, yaw=feet); g.spine(P, pitch=bend * (1 - hips), yaw=yaw * 0.65, roll=roll, head=False)
        P.turn(B + 'Neck', rot(X, -bend * 0.12)); P.turn(B + 'Head', rot(X, 0.10 - bend * 0.10)); return P
    def seated(s, h=0.42, lean=0.25, yaw=0.0, fwd=0.40, wide=0.16, turn=0.35):
        """On a low stool, block or the ground, knees in front."""
        P = s.idle[0].copy(); g = s.g; o = P.at(B + 'Pelvis').copy(); P.move([-o[0], h - o[1], -o[2]]); P.turn(B + 'Pelvis', rot(X, lean * 0.4)); g.feet(P, (wide, 0, fwd), (-wide, 0, fwd * 0.92), yaw=(turn, -turn))
        g.spine(P, pitch=lean * 0.6, yaw=yaw, head=False); P.turn(B + 'Head', rot(X, 0.22)); return P
    def kneeling(s, lean=0.5, h=0.36, reach=0.0):
        P = s.idle[0].copy(); g = s.g; o = P.at(B + 'Pelvis').copy(); P.move([-o[0], h * s.k - o[1], reach - o[2]]); P.turn(B + 'Pelvis', rot(X, lean * 0.6))
        for S, x in (('L', 1), ('R', -1)):
            P.limb(f'{B}{S} Thigh', f'{B}{S} Calf', f'{B}{S} Foot', (0.10 * x, 0.13, -0.30), (0.25 * x, -0.9, 1)); P.orient(f'{B}{S} Foot', rot(X, 1.15) @ g.R0[g.ix[f'{B}{S} Foot']])
        g.spine(P, pitch=lean * 0.4, head=False); P.turn(B + 'Head', rot(X, 0.05)); return P
    def walk(s, u, bend=0.0, yaw=0.0):
        Ps, _ = s.clips['walk'].poses(s.g); P = Ps[int(u * len(Ps)) % len(Ps)]; s.g.spine(P, pitch=bend, yaw=yaw) if bend or yaw else None; return P
    def hang(s, P, S, fwd=0.05, k=0.35):
        x = 1 if S == 'L' else -1; o = P.at(f'{B}{S} UpperArm'); P.limb(f'{B}{S} UpperArm', f'{B}{S} Forearm', f'{B}{S} Hand', o + np.array([0.10 * x, -0.50, fwd]), (x * 0.4, 0, -1)); s.g.fist(P, S, k)
    def palms(s, P, c, half, down=0.0, fist=0.35, poles=((-1, -0.7, -0.3), (1, -0.7, -0.3)), axis=(0, 0.25, 1)):
        """Both hands on the sides of something `half` metres wide round `c`."""
        c = np.asarray(c, float); s.g.grip(P, 'R', c + [-half, 0, 0], axis, (0.55, -down, 0.9), poles[0], fist); s.g.grip(P, 'L', c + [half, 0, 0], axis, (-0.55, -down, 0.9), poles[1], fist)
    def shaft(s, P, a, d, z, up, gap, rf=(0.4, -0.2, 1), lf=(-0.4, -0.2, 1), rp=(-1, -0.4, -0.3), lp=(1, -0.6, -0.3)):
        """A long tool in both hands: right at `a`, left `gap` further down it."""
        a = np.asarray(a, float); R = frame(d, z); W = (a, R); s.g.grip(P, 'R', a, R[:, 1], rf, rp); s.g.grip(P, 'L', a - R[:, 1] * gap, R[:, 1], lf, lp); return W

    # ---- on the land ----
    def hoe(s, u):
        """Lifted to the shoulder, brought down into the soil ahead, drawn back."""
        k = lambda *a: key(u, *a); a = float(k((0, 0.15), (0.34, 0), (0.52, 1), (0.74, 0.86), (1, 0.15)))      # 0 raised, 1 in the ground
        P = s.body(bend=0.30 + 0.52 * a, low=0.05 + 0.07 * a, back=0.06 * a, yaw=0.12, l=(0.16, 0, 0.26), r=(-0.17, 0, -0.18)); head = k((0, (0, 0.42, 0.98)), (0.34, (-0.10, 1.62, 0.62)), (0.52, (0, 0.02, 1.02)), (0.74, (0, 0.03, 0.78)), (1, (0, 0.42, 0.98)))
        o = P.at(B + 'Neck'); hand = o + k((0, (-0.12, -0.38, 0.42)), (0.34, (-0.14, -0.10, 0.36)), (0.52, (-0.10, -0.42, 0.38)), (0.74, (-0.10, -0.46, 0.30)), (1, (-0.12, -0.38, 0.42))); d = unit(np.array(head) - hand); return P, s.shaft(P, hand, d, (0, -1, 0.35) if a > 0.5 else (0, -0.4, 1), 1, 0.36), None
    def dig(s, u):
        """A spade or fork pushed down, levered up and tipped to the side."""
        k = lambda *a: key(u, *a); P = s.body(bend=float(k((0, 0.35), (0.25, 0.62), (0.5, 0.75), (0.72, 0.42), (1, 0.35))), low=float(k((0, 0.03), (0.3, 0.12), (0.5, 0.15), (0.75, 0.05), (1, 0.03))), yaw=float(k((0, 0), (0.5, 0.05), (0.76, 0.65), (1, 0))), l=(0.15, 0, 0.22), r=(-0.16, 0, -0.14))
        a = k((0, (-0.05, 0.86, 0.42)), (0.25, (-0.05, 0.68, 0.42)), (0.5, (-0.05, 0.62, 0.46)), (0.76, (0.22, 0.86, 0.46)), (1, (-0.05, 0.86, 0.42))); d = k((0, (0, -1, 0.25)), (0.25, (0, -1, 0.22)), (0.5, (0, -0.65, 0.8)), (0.76, (0.65, -0.35, 0.7)), (1, (0, -1, 0.25)))
        return P, s.shaft(P, a, d, (0, 0.25, 1), 1, 0.44, rf=(0.5, 0, 0.8), lf=(-0.6, 0, 0.8)), None
    def sweep(s, u):
        """Scythe, rake or broom: the whole trunk swings from right to left."""
        a = -math.cos(TAU * u); a = math.copysign(abs(a) ** 0.8, a); P = s.body(bend=0.36, low=0.07, yaw=0.62 * a, l=(0.20, 0, 0.12), r=(-0.20, 0, -0.04)); y = 0.62 * a; Q = rot(Y, y)
        hand = np.array([0, 0.92, 0]) + Q @ np.array([-0.08, 0, 0.46]); d = unit(Q @ np.array([0.10, -0.80, 0.78])); return P, s.shaft(P, hand, d, Q @ np.array([0, 0.5, 1]), 1, 0.42), None
    def reap(s, u):
        """Doubled over: the left hand gathers, the right draws the blade through and lays the bundle down."""
        k = lambda *a: key(u, *a); P = s.body(bend=float(k((0, 1.22), (0.4, 1.36), (0.62, 1.28), (0.82, 1.10), (1, 1.22))), low=0.24, back=0.20, hips=0.78, yaw=float(k((0, -0.12), (0.4, 0.10), (0.62, 0.20), (0.82, 0.42), (1, -0.12))), l=(0.17, 0, 0.18), r=(-0.18, 0, -0.10))
        r = k((0, (-0.34, 0.44, 0.44)), (0.30, (-0.22, 0.32, 0.54)), (0.50, (-0.02, 0.30, 0.38)), (0.82, (-0.16, 0.46, 0.38)), (1, (-0.34, 0.44, 0.44))); l = k((0, (0.10, 0.40, 0.52)), (0.25, (0.06, 0.38, 0.56)), (0.50, (0.10, 0.40, 0.50)), (0.82, (0.34, 0.32, 0.38)), (1, (0.10, 0.40, 0.52)))
        W = (r, frame(unit((0.55, -0.05, 0.85)), (1, 0.1, -0.5))); hold(s.g, P, W, rf=(0.5, -0.8, 0.2), rp=(-1, 0.1, -0.4)); O = (l, frame((0.1, 1, 0.15), (0, 0, 1))); s.g.grip(P, 'L', l, (0, 1, 0.2), (-0.5, -0.3, 1), (1, 0.1, -0.4), 0.8); return P, W, O
    def gather(s, u):
        """Stooping with a basket on the arm; the right hand goes to the ground and back to the basket."""
        k = lambda *a: key(u, *a); a = float(k((0, 1), (0.10, 1), (0.42, 0), (0.55, 0), (0.92, 1), (1, 1))); P = s.body(bend=0.72 + 0.50 * a, low=0.10 + 0.17 * a, back=0.10 + 0.10 * a, hips=0.75, yaw=0.16 * (1 - a), l=(0.17, 0, 0.18), r=(-0.17, 0, -0.10))
        n = P.at(B + 'Neck'); basket = np.array([0.27, max(0.02, n[1] - 0.80), n[2] + 0.04]); O = (basket, np.eye(3)); s.g.grip(P, 'L', basket + [0, 0.40, 0], Z, (0, -1, 0.1), (1, 0.2, -0.5), 1.0)
        r = np.array([-0.10, 0.17, n[2] + 0.14]) * a + (basket + [-0.04, 0.40, 0.03]) * (1 - a) + np.array([0, 0.10, 0.06]) * math.sin(math.pi * a); s.g.grip(P, 'R', r, (0.6, 0.2, 0.5), (0.2, -1, 0.35), (-1, 0.1, -0.4), 0.55); return P, None, O
    def pick(s, u):
        """Reaching into the branches with one hand after the other."""
        a = 0.5 - 0.5 * math.cos(TAU * u); P = s.body(bend=-0.10, low=0.0, yaw=0.16 * (a * 2 - 1), l=(0.13, 0, 0.08), r=(-0.13, 0, -0.06)); n = P.at(B + 'Neck'); up = lambda S, h, x: n + np.array([x, 0.02 + 0.38 * h, 0.36 - 0.03 * h])
        s.g.grip(P, 'R', up('R', 1 - a, -0.20), (0.5, 0.2, 0.7), (0.1, 1, 0.5), (-1, -0.2, 0), 0.5); s.g.grip(P, 'L', up('L', a, 0.20), (-0.5, 0.2, 0.7), (-0.1, 1, 0.5), (1, -0.2, 0), 0.5); P.turn(B + 'Head', rot(X, -0.40)); return P, None, None
    def sow(s, u, P):
        """Broadcasting seed from a bag at the hip, one cast for every two steps."""
        k = lambda *a: key(u, *a); o = P.at(B + 'Neck').copy(); s.g.grip(P, 'L', o + [0.17, -0.45, 0.20], (-1, 0.1, 0.2), (0, -0.4, 1), (1, -0.8, -0.3), 0.8)
        r = o + k((0, (0.10, -0.42, 0.26)), (0.18, (0.08, -0.46, 0.28)), (0.40, (-0.10, -0.24, 0.52)), (0.60, (-0.58, -0.26, 0.26)), (0.75, (-0.50, -0.42, 0.10)), (1, (0.10, -0.42, 0.26))); s.g.grip(P, 'R', r, (0, 1, 0.3), unit(r - P.at(B + 'R UpperArm')) + np.array([0, -0.1, 0.1]), (-1, -0.6, -0.4), 0.5)
        return P, None, (o + np.array([0.16, -0.58, 0.20]), np.eye(3))

    # ---- at the bench, the block and the fire ----
    def strike(s, u):
        """A hammer brought down on an anvil or a bench; the left hand holds the work."""
        k = lambda *a: key(u, *a); a = float(k((0, 0), (0.40, 1), (0.60, 0), (0.66, 0.10), (0.74, 0), (1, 0))); P = s.body(bend=0.36 - 0.10 * a, low=0.05, yaw=-0.16 * a, l=(0.16, 0, 0.18), r=(-0.17, 0, -0.10)); o = P.at(B + 'Neck')
        hit = np.array([-0.10, 0.90, 0.36]); up = o + np.array([-0.24, 0.10, 0.16]); r = hit + (up - hit) * a; W = (r, frame(unit((0.30, 0.10 + 1.0 * a, 1.0 - 0.75 * a)), (0, -1, 0.1 + 0.6 * a))); hold(s.g, P, W, rf=(0.6, -0.3 + 0.6 * a, 0.6), rp=(-1, -0.3, -0.5))
        O = (np.array([0.20, 0.90, 0.36]), frame(unit((-0.62, 0.0, 0.55)), Y)); s.g.grip(P, 'L', O[0], O[1][:, 1], (-0.7, -0.2, 0.7), (1, -0.5, -0.3)); return P, W, O
    def tap(s, u):
        """Seated with the work between the knees: knapping, cobbling, carving."""
        a = float(key(u, (0, 0), (0.45, 1), (0.62, 0), (0.70, 0.2), (0.80, 0), (1, 0))); P = s.seated(lean=0.42); hit = np.array([-0.05, 0.64, 0.34]); r = hit + np.array([-0.16, 0.24, 0.02]) * a; W = (r, frame(unit((0.60, 0.15 + 0.7 * a, 0.45)), (0.3, -1, 0.2)))
        hold(s.g, P, W, rf=(0.7, -0.5, 0.5), rp=(-1, -0.1, -0.4)); O = (np.array([0.09, 0.57, 0.36]), np.eye(3)); s.g.grip(P, 'L', O[0], (0, 0.35, 1), (-0.8, 0.0, 0.5), (1, -0.1, -0.4), 0.7); return P, W, O
    def craft(s, u):
        """Seated, both hands busy in front: weaving a basket, sewing, turning a pot, milking."""
        a, b = math.sin(TAU * u), math.sin(2 * TAU * u + 0.8); P = s.seated(lean=0.40 + 0.02 * a, yaw=0.05 * a); c = np.array([0, 0.66, 0.38]); s.g.grip(P, 'R', c + [-0.10 - 0.025 * b, 0.03 * a, 0.02 * a], (0.15, 1, 0.2), (0.8, -0.2, 0.7), (-1, -0.2, -0.4), 0.55)
        s.g.grip(P, 'L', c + [0.10 + 0.02 * a, -0.03 * b, -0.02 * a], (-0.15, 1, 0.2), (-0.8, -0.2, 0.7), (1, -0.2, -0.4), 0.55); return P, None, (c, np.eye(3))
    def scrape(s, u):
        """Leaning over a beam and pushing down it with both hands: hides, planks, dough."""
        a = 0.5 - 0.5 * math.cos(TAU * u); P = s.body(bend=0.62 + 0.24 * a, low=0.08 + 0.03 * a, back=0.10 - 0.08 * a, l=(0.15, 0, 0.24), r=(-0.16, 0, -0.26)); c = np.array([0, 0.98 - 0.17 * a, 0.40 + 0.26 * a]); W = (c, frame(X, (0, -0.55, 1))); s.g.grip(P, 'R', c + [-0.17, 0, 0], X, (0, -0.6, 1), (-1, 0.1, -0.3)); s.g.grip(P, 'L', c + [0.17, 0, 0], -X, (0, -0.6, 1), (1, 0.1, -0.3)); return P, W, None
    def grind(s, u):
        """On the knees, rubbing to and fro: a quern, washing at the water, a skin on the ground."""
        a = 0.5 - 0.5 * math.cos(TAU * u); P = s.kneeling(lean=0.80 + 0.26 * a, reach=0.02 + 0.03 * a); c = np.array([0, 0.30 - 0.03 * a, 0.52 + 0.17 * a]); s.g.grip(P, 'R', c + [-0.09, 0, 0], X, (0.1, -0.5, 1), (-1, 0.2, -0.3), 0.8); s.g.grip(P, 'L', c + [0.09, 0, 0], -X, (-0.1, -0.5, 1), (1, 0.2, -0.3), 0.8); return P, (c, np.eye(3)), None
    def stir(s, u):
        """Both hands on a paddle going round in a vat or a pot."""
        a, b = math.cos(TAU * u), math.sin(TAU * u); P = s.body(bend=0.34 + 0.05 * b, low=0.04, yaw=0.10 * a, l=(0.16, 0, 0.12), r=(-0.16, 0, -0.08)); hand = np.array([-0.06 + 0.10 * a, 1.16, 0.42 + 0.09 * b]); tip = np.array([0.02 + 0.17 * a, 0.42, 0.74 + 0.15 * b])
        d = unit(tip - hand); W = (hand, frame(d, (0, 0.2, 1))); s.g.grip(P, 'L', hand, -d, (-0.5, -0.1, 1), (1, -0.4, -0.3)); s.g.grip(P, 'R', hand + d * 0.26, -d, (0.5, -0.1, 1), (-1, -0.4, -0.3)); return P, W, None
    def capture(s, clip, a, b, n):
        """A stretch of motion capture, closed into a loop."""
        Ps, _ = clip.poses(s.g); m = 8; idx = np.linspace(a, b, n + m).round().astype(int); out = [Ps[i] for i in idx]
        def fn(u):
            i = round(u * n); P = out[i].copy()
            if i >= n - m:      # ease back to the pose before the loop starts
                t = sm(0, 1, (i - n + m + 1) / (m + 1)); Q = out[m] if False else out[0]; g = s.g; L = []
                for j, p in enumerate(g.par): A = P.R[j] if p < 0 else P.R[p].T @ P.R[j]; C = Q.R[j] if p < 0 else Q.R[p].T @ Q.R[j]; q0, q1 = Matrix(A.tolist()).to_quaternion(), Matrix(C.tolist()).to_quaternion(); L.append(np.array(q0.slerp(q1, float(t)).to_matrix()))
                P = Pose(g, L, P.p[0] + (Q.p[0] - P.p[0]) * t)
            return P, None, None
        return fn

    # ---- standing, carrying, pulling ----
    def staff(s, u):
        """Watching over a flock or a gate, a long staff upright in the right hand."""
        P = s.idle[int(u * len(s.idle)) % len(s.idle)].copy(); s.g.feet(P, (0.14, 0, 0.08), (-0.13, 0, -0.06)); W = (np.array([-0.36, 1.10 + 0.004 * math.sin(TAU * u), 0.26]), frame((0.02, 1, 0.01), Z)); hold(s.g, P, W, rf=(0.25, 0, 1)); s.hang(P, 'L'); return P, W, None
    def write(s, u):
        """Standing over a tablet, a ledger or a screen."""
        P = s.body(bend=0.10, yaw=0.04 * math.sin(TAU * u), l=(0.13, 0, 0.08), r=(-0.13, 0, -0.05)); P.turn(B + 'Head', rot(X, 0.26)); o = P.at(B + 'Neck'); O = (o + np.array([0.05, -0.36, 0.33]), frame(unit((0, 0.55, 0.80)), (0, 0.85, -0.50))); s.g.grip(P, 'L', O[0] + O[1] @ np.array([0.06, -0.08, -0.01]), (0.4, 0.3, 0.9), (-1, 0.35, 0.3), (1, -0.8, -0.2), 0.45)
        a = u * 3 % 1; w = (O[1] @ np.array([0.07 - 0.13 * a, 0.05 - 0.03 * int(u * 3) + 0.006 * math.sin(9 * TAU * u), 0.035])) + O[0]; d = unit(O[1] @ np.array([-0.25, 0.45, 0.85])); W = (w + d * 0.03, frame(-d, X)); s.g.grip(P, 'R', w + d * 0.05 + O[1] @ np.array([-0.03, -0.03, 0.02]), (0.3, 0.5, 0.7), (0.75, 0.4, 0.35), (-1, -0.7, -0.3), 0.6); return P, W, O
    def carry(s, u, P):
        """Something held against the chest with both arms."""
        o, D = s.chest(P); o = o.copy(); c = o + np.array([0, -0.36, 0.36]); s.g.spine(P, pitch=-0.05); s.palms(P, c + [0, -0.12, -0.04], 0.21, down=-0.3, fist=0.45); return P, None, (c, np.eye(3))
    def shoulder(s, u, P):
        """A tool, pole or gun over the right shoulder."""
        o = P.at(B + 'R UpperArm').copy(); W = (o + np.array([0.03, -0.20, 0.30]), frame(unit((0.10, 0.62, -0.80)), (0, 1, 0.6))); hold(s.g, P, W, rf=(0.5, 0.5, 0.6), rp=(-1, -0.9, -0.1)); return P, W, None
    def head(s, u, P):
        """A jar or basket on the head, steadied with one hand."""
        h = P.at(B + 'Head').copy(); top = h + np.array([0, 0.205 * s.g.leg / 0.81, 0.01]); s.g.grip(P, 'R', top + [-0.17, 0.12, 0.02], (0, 0.3, -1), (0.35, 1, 0.1), (-1, 0.1, 0.35), 0.35); return P, None, (top, np.eye(3))
    def staffwalk(s, u, P):
        o = P.at(B + 'Neck').copy(); a = math.sin(TAU * u); z = 0.30 + 0.12 * a; lift = 0.05 * max(0, math.cos(TAU * u)); W = (np.array([-0.36, 1.08 + lift, z]), frame(unit((0.02, 1, -0.16 * a + 0.02)), Z)); hold(s.g, P, W, rf=(0.3, 0, 1)); return P, W, None
    def push(s, u, P):
        """Both hands low in front on handles: a plough, a barrow, a trolley."""
        s.g.spine(P, pitch=0.16); s.g.grip(P, 'R', (-0.27, 0.86, 0.42), Z, (0.1, -1, 0.35), (-1, -0.2, -0.6)); s.g.grip(P, 'L', (0.27, 0.86, 0.42), Z, (-0.1, -1, 0.35), (1, -0.2, -0.6)); return P, None, (np.array([0, 0, 0.42]), np.eye(3))
    def lead(s, u, P):
        """A rope in the right hand, held out behind to an animal."""
        W = (np.array([-0.34, 0.92, 0.08]), frame((-0.1, 0.2, -1), Y)); hold(s.g, P, W, rf=(0.1, -0.6, -0.3), rp=(-0.6, -0.6, -0.8)); return P, W, None
    def stalk(s, u, P):
        """Creeping up on game, spear ready."""
        s.g.spine(P, pitch=0.42); o = P.at(B + 'Neck').copy(); W = (o + np.array([-0.25, -0.28, 0.20]), frame(unit((0.10, 0.04, 1)), (0, -1, 0))); hold(s.g, P, W, rf=(0.5, 0.8, 0.2), rp=(-1, -0.2, -0.3)); s.g.grip(P, 'L', o + [0.14, -0.30, 0.34], (0, 0.6, 1), (-0.5, -0.2, 1), (1, -0.6, -0.2), 0.4); return P, W, None
    def haul(s, u):
        """Pulling a rope or a net in, hand over hand."""
        a = 0.5 - 0.5 * math.cos(TAU * u); P = s.body(bend=0.42 - 0.06 * math.cos(2 * TAU * u), low=0.10, back=0.10, yaw=0.22 * (2 * a - 1), l=(0.16, 0, 0.32), r=(-0.17, 0, -0.24)); z = lambda k: np.array([0, 0.88 - 0.10 * k, 0.24 + 0.42 * k]); r, l = z(a), z(1 - a)
        d = unit((0, -0.34, 1)); W = (r + [-0.02, 0, 0], frame(d, Y)); s.g.grip(P, 'R', r + [-0.02, 0.05 * math.sin(TAU * u) ** 2, 0], d, (0.6, -0.5, 0.2), (-1, -0.2, -0.3)); s.g.grip(P, 'L', l + [0.02, 0, 0], d, (-0.6, -0.5, 0.2), (1, -0.2, -0.3)); return P, W, None
    def rod(s, u):
        """Fishing: a long rod out over the water, lifted now and then."""
        a = 0.03 * math.sin(TAU * u) + 0.16 * math.exp(-((u - 0.7) / 0.05) ** 2); P = s.body(bend=0.06 - 0.2 * a, low=0.01, yaw=-0.10, l=(0.15, 0, 0.14), r=(-0.15, 0, -0.10)); o = P.at(B + 'Neck'); d = unit((0.04, 0.36 + a, 1)); return P, s.shaft(P, o + np.array([-0.10, -0.40, 0.36]), d, (0, 1, 0), 1, 0.26), None
    def drive(s, u):
        """On the seat of a cart or a tractor, hands on the reins or the wheel."""
        P = s.seated(h=0.52, lean=0.12, fwd=0.42, wide=0.14, turn=0.2); a = 0.05 * math.sin(TAU * u); s.g.grip(P, 'R', (-0.17, 0.92 + a, 0.44), (0.3, 0.9, 0.3), (0.3, 0.1, 1), (-1, -0.8, -0.3)); s.g.grip(P, 'L', (0.17, 0.92 - a, 0.44), (-0.3, 0.9, 0.3), (-0.3, 0.1, 1), (1, -0.8, -0.3)); return P, None, None

    def all(s, female):
        w = s.clips['walk']; Ps, stride = w.poses(s.g); n = len(Ps); step = lambda fn, k=1: (lambda u: fn(u * k % 1, Ps[int(round(u * n * k)) % n].copy()))
        s.loop('Hoe', 2.6, s.hoe, 12); s.loop('Dig', 3.4, s.dig); s.loop('Sweep', 2.8, s.sweep); s.loop('Reap', 3.2, s.reap); s.loop('Gather', 3.6, s.gather); s.loop('Pick', 3.6, s.pick, 7)
        s.loop('Strike', 1.3, s.strike, 15); s.loop('Tap', 1.5, s.tap, 13); s.loop('Craft', 3.0, s.craft); s.loop('Scrape', 1.9, s.scrape); s.loop('Grind', 1.6, s.grind); s.loop('Stir', 2.8, s.stir)
        c = s.clips['table']; k = 76; a = round(c.n * 0.16); s.loop('Bench', k / 10, s.capture(c, a, a + min(round((k + 8) / 10 * FPS), round(c.n * 0.68)), k), n=k); c = s.clips['mid']; a = round(c.n * 0.18); s.loop('Upright', k / 10, s.capture(c, a, a + min(round((k + 8) / 10 * FPS), round(c.n * 0.64)), k), n=k)
        s.loop('Staff', 6.0, s.staff, 4); s.loop('Write', 4.5, s.write, 9); s.loop('Haul', 2.4, s.haul); s.loop('Rod', 6.0, s.rod, 7); s.loop('Drive', 2.0, s.drive, 5)
        for name, fn in (('WalkCarry', s.carry), ('WalkShoulder', s.shoulder), ('WalkHead', s.head), ('WalkStaff', s.staffwalk), ('WalkPush', s.push), ('WalkLead', s.lead), ('WalkStalk', s.stalk)): s.loop(name, w.seconds, step(fn), n=n, stride=stride)
        s.loop('WalkSow', w.seconds * 2, lambda u: s.sow(u, Ps[int(round(u * n * 2)) % n].copy()), n=2 * n, stride=stride * 2)

def write(name, g, b):
    os.makedirs(OUT, exist_ok=True); rec = np.zeros(b.n, dtype=[('p', '<f4', 3), ('q', '<i2', (len(g.bones), 4)), ('i', '<f4', (2, 7))])
    for k, ((p, q), it) in enumerate(zip(b.poses, b.items)): rec[k] = (p, np.round(np.array(q) * 32767).astype(int), it)
    j = json.dumps(dict(name=name, bones=len(g.bones), frames=b.n, parents=[int(x) for x in g.par], rest=[round(float(x), 5) for x in g.p0.ravel()], clips=b.meta), separators=(',', ':')).encode(); j += b' ' * (-(8 + len(j)) % 16)
    with open(f"{OUT}/{name}.wsw", 'wb') as f: f.write(b'WSW1' + np.uint32(len(j)).tobytes() + j + rec.tobytes())
    print('OK', name, b.n, 'frames', os.path.getsize(f"{OUT}/{name}.wsw") // 1024, 'KB', flush=True)

sets = {}
for name in NAMES:
    f = 'Female' in name
    if f not in sets: q = 'f' if f else 'm'; sets[f] = {k: Clip(f'{q}_{v}') for k, v in (('idle', 'idle_neutral_01'), ('walk', 'walk_neutral_01'), ('table', 'work_table'), ('mid', 'work_mid'))}
    g = Person(load(f"{SRC}/{name}/{name}.fbx")); b = Worker(g, sets[f]); b.all(f); write(name, g, b)
