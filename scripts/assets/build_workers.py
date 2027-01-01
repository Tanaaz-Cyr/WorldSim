"""Builds the working motions of WorldSim's townspeople from Microsoft Rocketbox (MIT).

  python build_workers.py <rocketbox dir> <out dir> <cmu bvh dir> <avatar> [<avatar> ...]      -> .wsw

Bench and upright work are motion capture from Rocketbox; chopping, digging, hoeing, raking,
sweeping, hauling, fishing, sewing, scraping and stirring take the movement of the body from
recordings of the CMU motion capture database (see mocap.py), and the hands are solved on to the
tool, so that it meets the log or the soil. All of it is fitted to each person's own proportions. A .wsw holds "WSW1", u32 JSON length, JSON
header, then per frame the position of the first bone (3 floats), every bone's turn from
its rest pose (quaternion, 4 x int16), and two item tracks (right hand, left hand or
load) as position and quaternion (7 floats each, all zero = empty hand).
"""
import sys
ARGS = sys.argv[1:]; sys.argv = [sys.argv[0], ARGS[0], ARGS[1], 'none']
from build_soldiers import *
from mocap import Take

CMU, NAMES = ARGS[2], ARGS[3:]
X, Y, Z = np.eye(3)
TAU = 2 * math.pi


def quat(R):
    """x, y, z, w"""
    q = Matrix(R.tolist()).to_quaternion(); return np.array([q.x, q.y, q.z, q.w])

class Worker(Builder):
    def __init__(s, g, clips): s.g = g; s.meta, s.n, s.poses, s.items = [], 0, [], []; s.clips = clips; s.idle, _ = clips['idle'].poses(g); s.k = g.leg / 0.81; s.take = TAKES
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

    # ---- recorded bodies ----
    def body_of(s, take, t, bend=0.0, low=0.0, back=0.0, yaw=0.0, side=0.0, wide=1.0, arms=True, head=0.0):
        """Somebody moving as in a recording, bent, lowered or turned further; feet stay where the recording has them."""
        T, R, hip = take.at(t); g = s.g; k = s.k; P = s.idle[0].copy(); Q = lambda f: rot(Y, yaw * f) @ rot(X, bend * f)
        for b, src, f in (('Pelvis', 'Hips', 0.5), ('Spine', 'LowerBack', 0.62), ('Spine1', 'Spine', 0.8), ('Spine2', 'Spine1', 1.0), ('Neck', 'Neck1', 0.9), ('Head', 'Head', 0.75)):
            if B + b in g.ix: D = Q(f) @ R[src]; P.turn(B + b, D @ P.delta(B + b).T)
        if head: P.turn(B + 'Head', rot(X, head))
        m = (P.at(B + 'L Thigh') + P.at(B + 'R Thigh')) / 2; P.move(hip * k + [side, g.ankle - low, -back] - m); foot, turn, up = [], [], []
        for S in ('Left', 'Right'): a, toe = T[S + 'Foot'] * k, T[S + 'ToeBase'] - T[S + 'Foot']; rise = max(0.0, a[1] - 0.012); foot.append((a[0] * wide, rise, a[2])); turn.append(math.atan2(toe[0], toe[2])); up.append(min(0.9, rise * 5))
        g.feet(P, foot[0], foot[1], yaw=turn, lift=up); hands = {}
        for S, x in (('L', 1), ('R', -1)):
            W = {'L': 'Left', 'R': 'Right'}[S]; C = R['Spine1'].T @ R[W + 'Shoulder']; D = P.delta(B + 'Spine2'); P.turn(f'{B}{S} Clavicle', D @ C @ D.T)
            d1, d2 = (unit(Q(1) @ (T[b] - T[a])) for a, b in ((W + 'Arm', W + 'ForeArm'), (W + 'ForeArm', W + 'Hand'))); o = P.at(f'{B}{S} UpperArm'); l1 = np.linalg.norm(P.at(f'{B}{S} Forearm') - o); l2 = np.linalg.norm(P.at(f'{B}{S} Hand') - P.at(f'{B}{S} Forearm')); e = o + d1 * l1 + d2 * l2; pole = d1 - unit(e - o) * (d1 @ unit(e - o)); pole = pole if np.linalg.norm(pole) > 0.12 else np.array([x * 0.5, -0.8, -0.4])
            if arms: P.limb(f'{B}{S} UpperArm', f'{B}{S} Forearm', f'{B}{S} Hand', e, pole); s.g.fist(P, S, 0.35)
            hands[S] = e + d2 * 0.085
        return P, hands['R'], hands['L']
    def near(s, P, W, holds):
        """Carries a tool towards the body until every hand that holds it can: `holds` are (side, place along the haft)."""
        a, R = np.asarray(W[0], float).copy(), W[1]
        for _ in range(8):
            for S, at in holds:
                o = P.at(f'{B}{S} UpperArm'); most = 0.97 * (np.linalg.norm(P.at(f'{B}{S} Forearm') - o) + np.linalg.norm(P.at(f'{B}{S} Hand') - P.at(f'{B}{S} Forearm'))) + 0.06; v = a + R[:, 1] * at - o; far = np.linalg.norm(v)
                if far > most: a -= v / far * (far - most)
        return a, R
    def both(s, P, W, r=0.0, l=-0.36, rf=(0.4, -0.3, 1), lf=(-0.4, -0.3, 1), rp=(-1, -0.5, -0.3), lp=(1, -0.6, -0.3)):
        """A tool in both hands, each at its own place along the haft."""
        W = s.near(P, W, (('R', r), ('L', l))); a, R = W; s.g.grip(P, 'R', a + R[:, 1] * r, R[:, 1], rf, rp); s.g.grip(P, 'L', a + R[:, 1] * l, R[:, 1], lf, lp); return W
    def reach(s, tip, hand, long, z=None, turn=0.0):
        """A tool whose far end, `long` from the grip, is exactly at `tip` while it points there from `hand`."""
        tip = np.asarray(tip, float); d = unit(tip - np.asarray(hand, float)); z = np.cross(X, d) if z is None else z; return tip - d * long, frame(d, z) @ rot(Y, turn)

    # ---- with the axe ----
    def chop(s, u):
        """Splitting wood on a block: up over the head, right hand sliding, the whole back coming down behind the blade."""
        f = u * 3; i = int(f) % 3; p = f - int(f); t = s.hits[i] + (s.hits[i + 1] - s.hits[i]) * ease(p, (0, 0), (0.22, 0.07), (0.66, 0.74), (0.78, 0.82), (1, 1, 1.5)); var = (0.0, 0.03, -0.02)[i]
        a = ease(p, (0, 1), (0.16, 0.92), (0.44, 0.10), (0.78, 0), (1, 1, 1.7)); P, r, l = s.body_of(s.take['chop'], t, bend=0.42 * a, low=0.03 + 0.10 * a, back=0.05 * a, arms=False, head=0.10 * (1 - a)); mid = (r + l) / 2
        th = math.radians(ease(p, (0, -19), (0.05, -17), (0.18, -12), (0.46, 60), (0.66, 132), (0.79, 152), (0.91, 84, 1.6), (1, -19, 'on'))); d = np.array([0.0, math.sin(th), math.cos(th)]); hit = np.array([var, 0.45, 1.20]); L = hit - d * 0.86
        over = P.at(B + 'Neck') + np.array([0, 0.24, 0.12]); low = P.at(B + 'Neck') + np.array([0, -0.36, 0.36]); w = ease(p, (0, 0), (0.20, 0), (0.48, 0.5), (0.68, 1), (0.80, 1), (0.92, 0.45, 1.5), (1, 0, 'on')); up = low * (1 - w) + over * w; c = ease(p, (0, 1), (0.10, 1), (0.34, 0), (0.88, 0), (1, 1, 1.4)); L = L * c + up * (1 - c)
        lie = ease(p, (0, 0), (0.2, 0), (0.45, 1), (0.66, 1), (0.88, 0), (1, 0)); d = unit(d + [-0.24 * lie, 0, 0]); W = (L + d * 0.28, frame(d, np.cross(X, d)))
        slide = ease(p, (0, -0.14), (0.14, -0.14), (0.38, 0.34), (0.62, 0.24), (0.84, -0.10), (1, -0.14)); q = min(1.0, max(0.0, (th - 0.5) / 1.2)); return P, s.both(P, W, slide, -0.28, rf=(0.3, 0.2 + 0.8 * q, 1 - 0.8 * q), lf=(-0.3, 0.2 + 0.8 * q, 1 - 0.8 * q), rp=(-1, -0.25, 0.1), lp=(1, -0.25, 0.1)), None
    def fell(s, u):
        """At the foot of a tree: the axe drawn back over the right shoulder and swung round into the cut."""
        f = u * 2; i = int(f) % 2; p = f - int(f); m = s.cuts; t = m[i] + (m[i + 1] - m[i]) * ease(p, (0, 0), (0.24, 0.12), (0.66, 0.78), (0.78, 0.86), (1, 1, 1.5)); a = ease(p, (0, 1), (0.18, 0.95), (0.55, 0), (0.78, 0), (1, 1, 1.7))
        P, r, l = s.body_of(s.take['fell'], t, bend=-0.22 * a - 0.04, low=0.05 + 0.05 * a, yaw=ease(p, (0, 0.30), (0.18, 0.26), (0.62, -0.72), (0.78, -0.80), (1, 0.30, 1.5)), arms=False); n0 = P.at(B + 'Neck')
        hit = np.array([-0.02, 0.84 + 0.05 * i, 0.80]); d0 = unit((0.34, -0.10, 0.90)); d1 = unit((-0.25, 0.62, -0.72)); dm = unit((-0.80, 0.35, 0.42)); w = ease(p, (0, 0), (0.14, 0), (0.60, 1), (0.80, 1), (0.92, 0.45, 1.5), (1, 0, 'on')); d = unit(d0 * (1 - w) ** 2 + dm * 2 * w * (1 - w) + d1 * w * w); back = n0 + [-0.22, -0.04, 0.20]; L = (hit - d0 * 0.86) * (1 - w) + back * w + np.array([-0.12, -0.06, 0.16]) * math.sin(math.pi * w)
        z = unit(np.array([0.90, -0.30, 0.10]) * (1 - w) + np.array([0.5, 0.8, 0.3]) * w); W = (L + d * 0.28, frame(d, z)); slide = ease(p, (0, -0.14), (0.16, -0.14), (0.5, 0.28), (0.78, 0.14), (0.94, -0.14), (1, -0.14)); return P, s.both(P, W, slide, -0.28, rf=(0.5, 0.1, 1), lf=(-0.2, 0.1, 1), rp=(-1, -0.4, -0.2), lp=(0.6, -1, 0.2)), None

    # ---- on the land ----
    def hoe(s, u):
        """Raised to the head, dropped into the soil ahead, the clod dragged back and broken; three unequal strokes."""
        f = u * 3; i = int(f) % 3; p = f - int(f); t = s.hits[i] + (s.hits[i + 1] - s.hits[i]) * ease(p, (0, 0), (0.34, 0.08), (0.70, 0.60), (0.80, 0.68), (1, 1, 1.5)); high = (1.0, 0.72, 0.88)[i]
        a = ease(p, (0, 1), (0.34, 0.85), (0.70, 0), (0.80, 0), (1, 1, 1.6)); P, r, l = s.body_of(s.take['chop'], t, bend=0.02 * a + 0.12 + 0.10 * (1 - high), low=0.03 + 0.09 * a, back=0.05 * a, arms=False); n = P.at(B + 'Neck')
        x = (-0.10, -0.02, -0.16)[i]; x1 = (-0.02, -0.16, -0.10)[i]; tip = np.array([ease(p, (0, x), (0.34, x), (0.8, x1), (1, x1)), ease(p, (0, -0.03), (0.10, -0.02), (0.34, 0.0), (0.42, 0.16), (0.70, 1.74 * high), (0.80, 1.82 * high), (1, -0.03, 1.7)), ease(p, (0, 1.06), (0.08, 1.05), (0.34, 0.74), (0.44, 0.78), (0.72, 0.98), (1, 1.06))])
        hand = n + ease(p, (0, (-0.12, -0.58, 0.10)), (0.34, (-0.14, -0.56, 0.04)), (0.48, (-0.13, -0.50, 0.26)), (0.72, (-0.12, -0.26, 0.38)), (0.80, (-0.12, -0.22, 0.38)), (1, (-0.12, -0.58, 0.10), 1.5)); W = s.reach(tip, hand, 1.03, turn=0.0); return P, s.both(P, W, 0.08, -0.28, rf=(0.5, -0.2, 1), lf=(-0.5, -0.2, 1)), None
    def rake(s, u):
        """Thrown out to arm's length and pulled back with the whole trunk, two pulls."""
        t = 5.05 + 1.38 * u; P, r, l = s.body_of(s.take['rake'], t, bend=0.16, low=0.03, arms=False); k = s.far['rake'](t); v = s.far['rake'](t + 0.03) - s.far['rake'](t - 0.03); up = sm(0.02, 0.10, v); tip = np.array([-0.16 + 0.05 * math.sin(TAU * u), 0.045 + 0.17 * up, 0.92 + 0.62 * k])
        W = s.reach(tip, r + [0, 0.02, 0.02], 1.24); W = (W[0], W[1] @ rot(Y, math.pi)); return P, s.both(P, W, 0.14, -0.26, rf=(0.4, -0.4, 1), lf=(-0.4, -0.4, 1)), None
    def dig(s, u):
        """Two spadefuls: pushed down with the weight of the body, levered up, and turned over to the side."""
        t = 3.05 + 2.95 * u; f = u * 2; i = int(f) % 2; p = f - int(f); q = ease(p, (0, 0), (0.18, 0.05), (0.38, 1), (0.60, 0.8), (0.85, 0), (1, 0)); P, r, l = s.body_of(s.take['dig'], t, bend=0.30 * q - 0.30 * (1 - q), low=0.04 + 0.08 * (1 - q), yaw=-0.10, arms=False); n = P.at(B + 'Neck'); j = (1.0, 0.8)[i]
        tip = ease(p, (0, (-0.04, -0.16, 0.86)), (0.10, (-0.04, -0.13, 0.92)), (0.28, (-0.06, 0.28, 1.08)), (0.42, (-0.50 * j, 0.44, 1.00)), (0.54, (-0.46 * j, 0.34, 1.02)), (0.72, (-0.05, 0.30, 0.90)), (0.84, (-0.04, 0.0, 0.84)), (1, (-0.04, -0.16, 0.86)))
        hand = n + ease(p, (0, (-0.06, -0.52, 0.28)), (0.10, (-0.06, -0.62, 0.24)), (0.28, (-0.10, -0.50, 0.34)), (0.46, (-0.16, -0.46, 0.38)), (0.72, (-0.06, -0.42, 0.34)), (1, (-0.06, -0.52, 0.28))); W = s.reach(tip, hand, 0.96, z=(0, 0.35, 1), turn=ease(p, (0, 0), (0.28, 0), (0.42, 1.5 * j), (0.54, 1.3 * j), (0.72, 0), (1, 0)))
        slide = ease(p, (0, 0.10), (0.14, 0.20), (0.46, 0.22), (0.72, 0.10), (1, 0.10)); return P, s.both(P, W, slide, -0.32, rf=(0.5, 0, 0.8), lf=(-0.6, 0, 0.8)), None
    def sweep(s, u):
        """A broom: short strokes across the body, the last one longer, lifted on the way back."""
        t = ease(u, (0, 2.46), (0.17, 3.04, 1.2), (0.33, 2.62), (0.48, 3.05, 1.2), (0.62, 2.56), (0.80, 3.06, 1.2), (1, 2.46)); v = ease(u, (0, 0), (0.16, 0), (0.24, 1), (0.34, 0), (0.47, 0), (0.55, 1), (0.63, 0), (0.79, 0), (0.90, 1), (1, 0)); P, r, l = s.body_of(s.take['sweep'], t, bend=-0.22, low=0.03, arms=False, yaw=0.12); k = (t - 2.46) / 0.60
        tip = np.array([0.40 - 1.05 * k, 0.03 + 0.09 * v, 0.92 + 0.10 * math.sin(math.pi * k)]); W = s.reach(tip, r + [0.03, 0.12, 0.05], 1.30, z=(0, 0.5, 1)); return P, s.both(P, W, 0.26, -0.10, rf=(0.6, -0.1, 0.8), lf=(-0.5, -0.1, 1)), None
    def mow(s, u):
        """A scythe: the trunk winds up to the right, the blade runs round close to the ground and comes back a little higher."""
        k = ease(u, (0, 0), (0.10, 0.02), (0.46, 1, 1.15), (0.56, 1), (1, 0)); P, r, l = s.body_of(s.take['sweep'], 3.04 - 0.56 * k, bend=-0.16, low=0.06 + 0.02 * math.sin(math.pi * k), arms=False, yaw=-0.55 + 0.72 * k, side=-0.05 + 0.10 * k, wide=1.25); y = -0.85 + 1.60 * k; Q = rot(Y, y); lift = ease(u, (0, 0.10), (0.12, 0), (0.50, 0), (0.64, 0.10), (1, 0.10))
        hand = np.array([0, 0.90 + lift * 0.5, 0.02]) + Q @ np.array([-0.06, 0, 0.44]); d = unit(Q @ np.array([0.10, -0.80 + lift, 0.78])); return P, s.both(P, (hand, frame(d, Q @ np.array([0, 0.5, 1]))), 0.0, -0.42, rp=(-1, -0.4, -0.3)), None
    def stooped(s, u, bend=-0.74, low=0.15, back=0.08):
        """Picking things off the ground: down, up at 0.30, down, half up at 0.80, down."""
        return s.body_of(s.take['stoop'], 7.0 + 3.38 * u, bend=bend, low=low, back=back, arms=False)
    def reap(s, u):
        """Doubled over: the left hand gathers, the right draws the blade through and lays the bundle down."""
        P, _, _ = s.stooped(u); f = u * 2; i = int(f) % 2; p = f - int(f); n = P.at(B + 'Neck'); g0 = lambda v: np.array([v[0], v[1], n[2] + v[2]]); side = (1, 0.8)[i]
        r = g0(ease(p, (0, (-0.32, 0.30, 0.20)), (0.22, (-0.24, 0.27, 0.34)), (0.40, (0.02, 0.28, 0.16), 1.5), (0.66, (-0.20, 0.50, 0.14)), (1, (-0.32, 0.30, 0.20)))); l = g0(ease(p, (0, (0.04, 0.36, 0.32)), (0.20, (0.02, 0.36, 0.30)), (0.40, (0.06, 0.40, 0.22)), (0.66, (0.40 * side, 0.34, 0.10)), (0.74, (0.40 * side, 0.28, 0.10)), (1, (0.04, 0.36, 0.32))))
        W = s.near(P, (r, frame(unit((0.55, -0.05, 0.85)), (1, 0.1, -0.5))), (('R', 0),)); hold(s.g, P, W, rf=(0.5, -0.8, 0.2), rp=(-1, 0.1, -0.4)); O = s.near(P, (l, frame((0.1 + 0.3 * sm(0.4, 0.66, p) * (1 - sm(0.8, 1, p)), 1, 0.15), (0, 0, 1))), (('L', 0),)); s.g.grip(P, 'L', O[0], (0, 1, 0.2), (-0.5, -0.3, 1), (1, 0.1, -0.4), 0.8); return P, W, O
    def gather(s, u):
        """Stooping with a basket on the arm; the right hand goes to the ground, here and there, and back to the basket."""
        P, _, _ = s.stooped(u, bend=-0.80, low=0.14); n = P.at(B + 'Neck'); basket = np.array([0.27, max(0.02, n[1] - 0.80), n[2] + 0.02]); O = s.near(P, (basket, np.eye(3)), ()); s.g.grip(P, 'L', basket + [0, 0.40, 0], Z, (0, -1, 0.1), (1, 0.2, -0.5), 1.0); top = basket + [-0.05, 0.42, 0.04]
        a = ease(u, (0, 1), (0.10, 1), (0.28, 0), (0.34, 0), (0.48, 1), (0.60, 1), (0.77, 0), (0.83, 0), (0.96, 1), (1, 1)); at = ease(u, (0, (-0.10, 0.14, 0.16)), (0.05, (-0.13, 0.12, 0.18)), (0.3, (-0.22, 0.14, 0.10)), (0.54, (-0.20, 0.12, 0.09)), (0.8, (-0.10, 0.14, 0.16)), (1, (-0.10, 0.14, 0.16))) + [0, 0, n[2]]
        r = at * a + top * (1 - a) + np.array([0, 0.10, 0.06]) * math.sin(math.pi * a); s.g.grip(P, 'R', s.near(P, (r, np.eye(3)), (('R', 0),))[0], (0.6, 0.2, 0.5), (0.2, -1, 0.35), (-1, 0.1, -0.4), 0.55); return P, None, O
    def pick(s, u):
        """Reaching into the branches: a hand goes up, the heel leaves the ground, the fruit comes away with a tug."""
        a = ease(u, (0, 0), (0.18, 1), (0.28, 0.94), (0.34, 0.62, 1.4), (0.50, 0), (1, 0)); b = ease(u, (0, 0), (0.46, 0), (0.64, 1), (0.74, 0.95), (0.80, 0.60, 1.4), (0.96, 0), (1, 0)); up = max(a, b); P = s.body(bend=-0.05 - 0.07 * up, low=-0.035 * up, yaw=0.22 * a - 0.20 * b, roll=0.07 * (b - a), side=0.03 * (b - a), l=(0.13, 0.03 * b, 0.08), r=(-0.13, 0.03 * a, -0.06)); n = P.at(B + 'Neck')
        put = lambda S, h, x: n + np.array([x * (0.55 + 0.6 * h), -0.30 + 0.72 * h, 0.30 + 0.08 * math.sin(math.pi * h)]); s.g.grip(P, 'R', put('R', a, -0.20), (0.5, 0.2, 0.7), (0.1, 1, 0.5), (-1, -0.5, 0), 0.35 + 0.35 * sm(0.18, 0.28, u) * (1 - sm(0.45, 0.6, u))); s.g.grip(P, 'L', put('L', b, 0.20), (-0.5, 0.2, 0.7), (-0.1, 1, 0.5), (1, -0.5, 0), 0.35 + 0.35 * sm(0.64, 0.74, u) * (1 - sm(0.9, 1, u)))
        P.turn(B + 'Head', rot(Y, 0.18 * (b - a)) @ rot(X, -0.34 * up - 0.02)); return P, None, None
    def sow(s, u, P):
        """Broadcasting seed from a bag at the hip, one cast for every two steps."""
        k = lambda *a: key(u, *a); o = P.at(B + 'Neck').copy(); s.g.grip(P, 'L', o + [0.17, -0.45, 0.20], (-1, 0.1, 0.2), (0, -0.4, 1), (1, -0.8, -0.3), 0.8)
        r = o + k((0, (0.10, -0.42, 0.26)), (0.18, (0.08, -0.46, 0.28)), (0.40, (-0.10, -0.24, 0.52)), (0.60, (-0.58, -0.26, 0.26)), (0.75, (-0.50, -0.42, 0.10)), (1, (0.10, -0.42, 0.26))); s.g.grip(P, 'R', r, (0, 1, 0.3), unit(r - P.at(B + 'R UpperArm')) + np.array([0, -0.1, 0.1]), (-1, -0.6, -0.4), 0.5)
        return P, None, (o + np.array([0.16, -0.58, 0.20]), np.eye(3))


    # ---- at the bench, the block and the fire ----
    def strike(s, u):
        """A hammer on an anvil or a bench: three blows from the shoulder, each rebounding, then two taps while the work is turned."""
        a = ease(u, (0, 0), (0.035, 0.16), (0.07, 0.10), (0.17, 1), (0.20, 1), (0.25, 0, 1.8), (0.285, 0.16), (0.32, 0.10), (0.42, 0.90), (0.45, 0.90), (0.50, 0, 1.8), (0.535, 0.16), (0.57, 0.1), (0.67, 1.06), (0.70, 1.06), (0.75, 0, 1.8), (0.78, 0.14), (0.83, 0.24), (0.87, 0, 1.6), (0.90, 0.22), (0.94, 0, 1.6), (0.97, 0.10), (1, 0, 1.6)); w = s.lag(a)
        P = s.body(bend=0.40 - 0.16 * a, low=0.06 - 0.02 * a, yaw=-0.26 * a + 0.03, roll=-0.05 * a, l=(0.16, 0, 0.18), r=(-0.17, 0, -0.10)); o = P.at(B + 'Neck'); hit = np.array([-0.10, 0.88, 0.36]); up = o + np.array([-0.27, 0.14, 0.10]); r = hit + (up - hit) * a + np.array([-0.05, 0, 0.07]) * math.sin(math.pi * min(a, 1))
        W = s.near(P, (r, frame(unit((0.30 - 0.1 * w, 0.06 + 1.1 * w, 1.0 - 1.15 * w)), (0, -1, 0.1 + 0.9 * w))), (('R', 0),)); hold(s.g, P, W, rf=(0.6, -0.3 + 0.7 * a, 0.6), rp=(-1, -0.3 + 0.15 * a, -0.5)); turn = ease(u, (0, 0), (0.76, 0), (0.86, 1), (0.94, 1), (1, 0)); O = (np.array([0.20 + 0.02 * turn, 0.90 + 0.01 * turn, 0.36]), frame(unit((-0.62, -0.13, 0.55)), Y) @ rot(Y, 0.9 * turn)); s.g.grip(P, 'L', O[0], O[1][:, 1], (-0.7, -0.2, 0.7), (1, -0.5, -0.3)); P.turn(B + 'Head', rot(X, 0.16)); return P, W, O
    @staticmethod
    def lag(a): return min(1.0, max(0.0, a)) ** 0.8
    def tap(s, u):
        """Seated with the work between the knees: some blows, then the piece is lifted, turned over and looked at."""
        a = ease(u, (0, 0), (0.03, 0.2), (0.12, 1), (0.17, 0, 1.7), (0.20, 0.2), (0.28, 0.8), (0.33, 0, 1.7), (0.36, 0.2), (0.45, 1.05), (0.50, 0, 1.7), (0.56, 0.35), (0.80, 0.45), (0.93, 0.9), (1, 0, 1.7)); look = ease(u, (0, 0), (0.52, 0), (0.64, 1), (0.78, 1), (0.90, 0), (1, 0)); P = s.seated(lean=0.44 - 0.10 * look - 0.03 * a, yaw=-0.05 * a); P.turn(B + 'Head', rot(X, 0.10 * (1 - look)))
        hit = np.array([-0.05, 0.64, 0.34]); r = hit + np.array([-0.15, 0.26, 0.02]) * a + np.array([-0.07, 0, 0]) * look; W = (r, frame(unit((0.60, 0.10 + 0.8 * a, 0.45 - 0.2 * a)), (0.3, -1, 0.2))); hold(s.g, P, W, rf=(0.7, -0.5, 0.5), rp=(-1, -0.1, -0.4))
        O = (np.array([0.09 - 0.03 * look, 0.57 + 0.15 * look, 0.36 - 0.03 * look]), rot(Z, 0.9 * look * math.sin(5 * u + 0.5)) @ rot(Y, 1.4 * look)); s.g.grip(P, 'L', O[0], (0, 0.35, 1), (-0.8, 0.0, 0.5), (1, -0.1, -0.4), 0.7); return P, W, O
    def craft(s, u):
        """Seated, the hands as in somebody sewing: weaving a basket, mending, turning a pot, milking."""
        t = 0.9 + 7.9 * u; T, R, h = s.take['sew'].at(t); r, l = ((T[S + 'Hand'] - s.still[S]) for S in ('Right', 'Left')); k = R['Spine1'] @ s.still['R'].T; P = s.seated(lean=0.42 + 0.8 * math.asin(max(-1, min(1, k[2, 1]))), yaw=0.7 * math.atan2(k[0, 2], k[2, 2])); c = np.array([0, 0.66, 0.38])
        s.g.grip(P, 'R', c + [-0.10, 0, 0] + np.clip(r * [0.55, 0.60, 0.9], -0.13, 0.13), (0.15, 1, 0.2), (0.8, -0.2, 0.7), (-1, -0.2, -0.4), 0.55); s.g.grip(P, 'L', c + [0.10, 0, 0] + np.clip(l * 0.7, -0.05, 0.05), (-0.15, 1, 0.2), (-0.8, -0.2, 0.7), (1, -0.2, -0.4), 0.55); P.turn(B + 'Head', rot(X, 0.05)); return P, None, (c, np.eye(3))
    def scrape(s, u, flat=False):
        """Leaning over a beam and pushing down it with the weight of the trunk: hides, planks, dough."""
        t = 0.95 + 2.10 * u; a = s.far['row'](t); P, _, _ = s.body_of(s.take['row'], t, bend=0.52, low=0.06 + 0.04 * a, back=0.06 - 0.06 * a, arms=False); c = np.array([0, 0.90 - 0.02 * a if flat else 0.98 - 0.17 * a, 0.40 + 0.26 * a]); W = s.near(P, (c, frame(X, (0, 0 if flat else -0.55, 1))), (('R', -0.17), ('L', 0.17))); c = W[0]; s.g.grip(P, 'R', c + [-0.17, 0, 0], X, (0, -0.6, 1), (-1, 0.1, -0.3)); s.g.grip(P, 'L', c + [0.17, 0, 0], -X, (0, -0.6, 1), (1, 0.1, -0.3)); return P, W, None
    def grind(s, u):
        """On the knees, rubbing to and fro with the whole back: a quern, washing at the water, a skin on the ground."""
        t = 0.95 + 2.10 * u; a = s.far['row'](t); P = s.kneeling(lean=0.74 + 0.38 * a, reach=0.01 + 0.06 * a, h=0.36 + 0.02 * a); w = 0.03 * math.sin(TAU * u); c = np.array([w, 0.30 - 0.03 * a, 0.50 + 0.20 * a]); s.g.grip(P, 'R', c + [-0.09, 0, 0], X, (0.1, -0.5, 1), (-1, 0.2, -0.3), 0.8); s.g.grip(P, 'L', c + [0.09, 0, 0], -X, (-0.1, -0.5, 1), (1, 0.2, -0.3), 0.8); return P, (c, np.eye(3)), None
    def stir(s, u):
        """Both hands on a paddle going round in a vat or a pot, leaning into the far side."""
        f = TAU * 2 * u + 0.35 * math.sin(TAU * 2 * u); m = 1 + 0.15 * math.sin(TAU * u); a, b = math.cos(f) * m, math.sin(f) * m; P, _, _ = s.body_of(s.take['stir'], 1.2 + 2.8 * u, bend=0.20 + 0.10 * b, low=0.03, yaw=0.14 * a - 0.08, side=0.03 * a, wide=0.8, arms=False); hand = np.array([-0.06 + 0.11 * a, 1.16 + 0.02 * b, 0.42 + 0.10 * b]); tip = np.array([0.02 + 0.17 * a, 0.42, 0.74 + 0.15 * b])
        d = unit(tip - hand); W = s.near(P, (hand, frame(d, (0, 0.2, 1))), (('L', 0), ('R', 0.26))); hand = W[0]; s.g.grip(P, 'L', hand, -d, (-0.5, -0.1, 1), (1, -0.4, -0.3)); s.g.grip(P, 'R', hand + d * 0.26, -d, (0.5, -0.1, 1), (-1, -0.4, -0.3)); return P, W, None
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
        """Pulling a rope or a net in: the arms go out, the legs and the back do the pulling."""
        t = 0.95 + 2.10 * u; a = s.far['row'](t); P, r, l = s.body_of(s.take['row'], t, bend=0.14, low=0.06, arms=False, wide=1.1); q = rot(Y, 0.12 * math.sin(TAU * u)); c = np.array([0, 0.96 - 0.04 * a, 0.22 + 0.42 * a]); d = unit((0, -0.34, 1)); W = s.near(P, (c, frame(d, Y)), (('R', 0), ('L', -0.13))); c = W[0]
        s.g.grip(P, 'R', c, d, (0.6, -0.5, 0.2), (-1, -0.3, -0.5)); s.g.grip(P, 'L', c - d * 0.13, d, (-0.6, -0.5, 0.2), (1, -0.3, -0.5)); return P, W, None
    def rod(s, u):
        """Fishing: a long wait with the rod over the water, then drawn back and cast again."""
        t = ease(u, (0, 7.5), (0.34, 9.25, 1.0), (0.36, 9.3, 1.0), (0.70, 11.1, 1.0), (0.86, 12.05, 1.0), (1, 13.3, 1.0)); t = 3.5 + (t - 3.5) % 5.8; P, r, l = s.body_of(s.take['rod'], t, bend=0.02, arms=False); d = unit(ease(t, (3.5, (0.03, 0.36, 1)), (5.2, (0.03, 0.34, 1)), (5.45, (0.02, 0.22, 1)), (5.80, (-0.18, 1.0, 0.25)), (6.08, (-0.22, 1.0, -0.15)), (6.40, (0.0, 0.50, 1), 1.5), (6.72, (0.02, 0.30, 1)), (7.4, (0.03, 0.34, 1)), (9.3, (0.03, 0.36, 1))))
        W = (r * [0.7, 1, 1] + [0, -0.03, 0.02], frame(d, Y if abs(d[1]) < 0.9 else -Z)); return P, s.both(P, W, 0.0, -0.26, rf=(0.4, -0.1, 1), lf=(-0.4, -0.1, 1)), None
    def drive(s, u):
        """On the seat of a cart or a tractor, hands on the reins or the wheel."""
        P = s.seated(h=0.52, lean=0.12, fwd=0.42, wide=0.14, turn=0.2); a = 0.05 * math.sin(TAU * u); s.g.grip(P, 'R', (-0.17, 0.92 + a, 0.44), (0.3, 0.9, 0.3), (0.3, 0.1, 1), (-1, -0.8, -0.3)); s.g.grip(P, 'L', (0.17, 0.92 - a, 0.44), (-0.3, 0.9, 0.3), (-0.3, 0.1, 1), (1, -0.8, -0.3)); return P, None, None

    # ---- the hunt ----
    def low(s, u, bow=False):
        """Crouched in the grass, watching the game, weapon ready."""
        b = math.sin(TAU * u); P = s.body(bend=0.52 + 0.015 * b, low=0.24 + 0.006 * b, back=0.04, yaw=0.10, l=(0.15, 0, 0.30), r=(-0.17, 0, -0.26), feet=(0.15, -0.5)); P.turn(B + 'Head', rot(Y, -0.06 + 0.12 * math.sin(TAU * u + 1)) @ rot(X, -0.30)); return s.bowlow(P) if bow else s.spearlow(P)
    def spearlow(s, P):
        o = P.at(B + 'Neck').copy(); W = (o + np.array([-0.25, -0.28, 0.20]), frame(unit((0.10, 0.04, 1)), (0, -1, 0))); hold(s.g, P, W, rf=(0.5, 0.8, 0.2), rp=(-1, -0.2, -0.3)); s.g.grip(P, 'L', o + [0.14, -0.30, 0.34], (0, 0.6, 1), (-0.5, -0.2, 1), (1, -0.6, -0.2), 0.4); return P, W, None
    def archer(s, P, up, d, off=0.0):
        """Bow in the left hand, an arrow on the string in the right: `up` from held low to aimed, `d` how far it is drawn, `off` the hand gone back after the shot."""
        o = P.at(B + 'Neck').copy(); aim = unit((0.03, -0.55 * (1 - up) + 0.03 * up, 1)); R = frame(unit((0.75 * (1 - up) + 0.10 * up, 1, 0.2 * (1 - up))), aim); z = R[:, 2]; c = o + np.array([0.10 * (1 - up) + 0.09 * up, -0.42 * (1 - up) - 0.03 * up, 0]) + z * (0.34 * (1 - up) + 0.60 * up); O = (c, R); at = c - z * (0.22 + 0.42 * d)
        s.g.grip(P, 'L', c, R[:, 1], z, (1, -0.6, 0), 1.0); s.g.grip(P, 'R', at - z * (0.03 + 0.16 * off) + np.array([-0.06, 0.03, 0]) * off, R[:, 1], z, (-1, 0.25 * up - 0.5 * (1 - up), -0.6), 0.8 - 0.4 * off); return P, (at, frame(z, R[:, 1])), O
    def bowlow(s, P): return s.archer(P, 0, 0)
    def hurl(s, u):
        """The hunting spear: up from the crouch, drawn back to the ear, a long step, and thrown with the whole body."""
        k = lambda *a: ease(u, *a); yaw = k((0, 0.10), (0.34, -0.85), (0.44, -0.80), (0.56, 0.42, 1.6), (0.68, 0.60), (1, 0.15)); hips = k((0, 0), (0.34, -0.30), (0.50, 0.25, 1.5), (0.68, 0.30), (1, 0.05)); fwd = k((0, 0), (0.38, -0.10), (0.55, 0.17, 1.5), (0.72, 0.18), (1, 0.10)); st = math.sin(math.pi * sm(0.36, 0.52, u))
        P = s.stance(lean=k((0, 0.42), (0.34, -0.20), (0.44, -0.20), (0.57, 0.28, 1.6), (0.70, 0.46), (1, 0.12)), low=k((0, 0.22), (0.34, 0.08), (0.56, 0.12), (0.72, 0.13), (1, 0.05)), fwd=fwd, yaw=yaw, hips=hips, l=(0.14, 0.08 * st, 0.28 + 0.8 * max(fwd, 0)), r=(-0.16, 0, -0.26), lift=(0.2 * st, 0.7 * sm(0.50, 0.62, u) * (1 - sm(0.80, 0.98, u))))
        o = P.at(B + 'Neck').copy(); pos = o + k((0, (-0.25, -0.28, 0.20)), (0.18, (-0.36, -0.06, 0.02)), (0.36, (-0.34, 0.14, -0.38)), (0.45, (-0.35, 0.16, -0.40)), (0.51, (-0.33, 0.24, -0.06), 1.7), (0.57, (-0.24, 0.26, 0.42), 'on'), (0.72, (0.08, -0.42, 0.42)), (1, (-0.24, -0.50, 0.10))); y = k((0, (0.10, 0.04, 1)), (0.18, (0.0, 0.22, 1)), (0.36, (0.05, 0.22, 1)), (0.57, (0, 0.10, 1)), (0.72, (0.1, -0.5, 1)), (1, (0, -0.3, 1)))
        W = (pos, frame(y, (0, 1, 0))); hold(s.g, P, W, rf=(0.3, 0.9, 0.2), rp=(-1, 0.1, -0.3)); s.g.grip(P, 'L', o + k((0, (0.14, -0.30, 0.34)), (0.34, (0.16, 0.02, 0.56)), (0.45, (0.16, 0.04, 0.57)), (0.60, (0.40, -0.34, 0.02)), (0.74, (0.42, -0.40, -0.12)), (1, (0.28, -0.50, 0.10))), (0.2, 1, 0.3), (-0.2, 0.1, 1), (1, -0.5, -0.2), 0.3); P.turn(B + 'Head', rot(Y, -0.35 * yaw)); return P, (W if u < 0.575 else None), None
    def shoot(s, u):
        """Out of the crouch, the bow raised and drawn to the cheek, held while aiming, loosed, and the arm kept out until it strikes."""
        up = ease(u, (0, 0), (0.08, 0), (0.34, 1), (0.84, 1), (1, 0.25)); d = ease(u, (0, 0), (0.22, 0), (0.44, 1), (0.645, 1.03), (0.655, 0, 'on'), (1, 0)); off = ease(u, (0, 0), (0.645, 0), (0.69, 1, 0.6), (0.85, 1), (1, 0.3))
        P = s.stance(lean=0.42 - 0.40 * up, low=0.22 - 0.18 * up, yaw=-1.10 * up + 0.10 * (1 - up), l=(0.12, 0, 0.28), r=(-0.17, 0, -0.24)); P.turn(B + 'Head', rot(Y, 0.55 * up)); P, W, O = s.archer(P, up, d, off); return P, (W if u < 0.65 else None), O
    def standing(s): return np.array([0.36, 0.955, 0.34]), frame((0.0, 1, 0.0), Z)
    def left(s, P):
        """A spear or a bow kept upright in the left hand."""
        O = s.standing(); s.g.grip(P, 'L', O[0], O[1][:, 1], (-0.25, 0, 1), (1, -0.6, -0.4), 1.0); return O
    def dress(s, u):
        """Down beside the fallen deer: the spear is drawn out, handed to the left, and the free hand goes over the flank."""
        k = lambda *a: ease(u, *a); P = s.kneeling(lean=k((0, 0.35), (0.10, 0.62), (0.20, 0.40), (0.36, 0.25), (0.50, 0.85), (0.90, 0.92), (1, 0.85)), h=0.37); O = s.left(P); w = unit((0, 1, -0.22)); tip = np.array([0, 0.20, 0.74])
        if u < 0.36:
            pull = ease(u, (0, 0), (0.10, 0), (0.20, 0.30, 1.5), (0.36, 0.30)); a = ease(u, (0, 0), (0.18, 0), (0.36, 1)); th = -math.pi / 2 + 0.22 + (math.pi - 0.22) * a; y = np.array([0, math.sin(th), math.cos(th)]); at = 0.64 * (1 - a); hand = (tip + w * (0.70 + pull)) * (1 - a) + O[0] * a + np.array([-0.16, 0.0, 0.06]) * math.sin(math.pi * a); W = s.near(P, (hand - y * at, frame(y, X)), (('R', at),)); s.g.grip(P, 'R', W[0] + y * at, y, (0.6, 0, 0.8), (-1, -0.2, -0.3), 1.0); return P, W, O
        f = TAU * 2 * (u - 0.36) / 0.64; r = np.array([-0.16 + 0.20 * math.sin(f), 0.38 + 0.05 * math.cos(2 * f), 0.66 + 0.08 * math.cos(f)]); q = sm(0.36, 0.48, u); r = O[0] * (1 - q) + r * q; s.g.grip(P, 'R', s.near(P, (r, np.eye(3)), (('R', 0),))[0], (1, 0, 0.3), (0.1, -0.7, 0.8), (-1, 0, -0.3), 0.3); return P, None, O
    def onback(s, P): o = P.at(B + 'R UpperArm').copy(); return o + np.array([0.03, -0.20, 0.30]), frame(unit((0.10, 0.62, -0.80)), (0, 1, 0.6))
    def hoist(s, u):
        """The deer taken by the legs and swung up on to the right shoulder, the left hand pushing up on the spear."""
        a = ease(u, (0, 0), (0.18, 0.03), (0.78, 1), (1, 1)); K, Q = s.kneeling(lean=1.10 - 0.6 * a, h=0.37), s.body(bend=0.95 * (1 - a) + 0.02, low=0.34 * (1 - a) + 0.01, back=0.12 * (1 - a), l=(0.15, 0, 0.16), r=(-0.15, 0, -0.12)); P = s.blend(K, Q, ease(u, (0, 0), (0.06, 0), (0.44, 1), (1, 1))); P.move([0, max(0.0, 0.02 - min(P.at(f'{B}{S} {x}')[1] for S in 'LR' for x in ('Toe0', 'Foot', 'Calf'))), 0]); b = ease(u, (0, 0), (0.16, 0), (0.72, 1), (1, 1)); S = s.onback(P); g = np.array([0.40, 0.17, 0.97]); y0 = np.array([-1.0, 0, 0]); mid = unit((-0.75, 0.75, 0.10))
        y = unit(y0 * (1 - b) ** 2 + mid * 2 * b * (1 - b) + S[1][:, 1] * b * b); z = unit(np.array([0, 0.0, -1]) * (1 - b) + S[1][:, 2] * b + np.array([0, 0.6, 0]) * math.sin(math.pi * b)); c = g * (1 - b) + S[0] * b + np.array([-0.05, 0.10, 0.18]) * math.sin(math.pi * b); W = (c, frame(y, z)); O = s.left(P); r = c + (W[1][:, 1] * 0.48 + W[1][:, 2] * 0.40) * (1 - b); s.g.grip(P, 'R', s.near(P, (r, W[1]), (('R', 0),))[0], W[1][:, 1], (0.5, 0.3, 0.7), (-1, -0.7, -0.1), 0.9); return P, W, O
    def blend(s, P, Q, t):
        """Between two poses, bone by bone."""
        if t <= 0: return P
        if t >= 1: return Q
        g = s.g; L = []
        for j, p in enumerate(g.par): A = P.R[j] if p < 0 else P.R[p].T @ P.R[j]; C = Q.R[j] if p < 0 else Q.R[p].T @ Q.R[j]; q0, q1 = Matrix(A.tolist()).to_quaternion(), Matrix(C.tolist()).to_quaternion(); L.append(np.array(q0.slerp(q1, float(t)).to_matrix()))
        return Pose(g, L, P.p[0] + (Q.p[0] - P.p[0]) * t)
    def pluck(s, u):
        """A spear that missed, drawn out of the ground and set upright."""
        k = lambda *a: ease(u, *a); a = k((0, 0), (0.45, 0), (0.90, 1), (1, 1)); pull = k((0, 0), (0.28, 0), (0.48, 0.34, 1.5), (1, 0.34)); P = s.body(bend=k((0, 0.12), (0.24, 0.42), (0.46, 0.16), (1, 0.04)), low=k((0, 0.02), (0.24, 0.10), (0.5, 0.03), (1, 0)), l=(0.14, 0, 0.16), r=(-0.15, 0, -0.14)); w = unit((0, 0.62, -0.78)); tip = np.array([-0.16, -0.06, 1.40]); end = np.array([-0.36, 1.10, 0.26])
        th = math.atan2(-0.62, 0.78); th = th + (math.pi / 2 - th) * a; y = np.array([0, math.sin(th), math.cos(th)]); c = (tip + w * (1.34 + pull)) * (1 - a) + end * a; W = (c, frame(y, X if a < 1 else Z)); q = k((0, 0), (0.24, 1), (1, 1)); r = np.array([-0.30, 0.80, 0.10]) * (1 - q) + c * q; s.g.grip(P, 'R', s.near(P, (r, W[1]), (('R', 0),))[0], y, (0.3, 0, 1), (-1, -0.4, -0.4), 1.0); s.hang(P, 'L'); return P, W, None
    def game(s, u, P, bare=False):
        """A deer on the right shoulder, the weapon upright in the left hand."""
        W = None
        if not bare: s.g.spine(P, pitch=0.10); W = s.onback(P); hold(s.g, P, W, rf=(0.5, 0.5, 0.6), rp=(-1, -0.9, -0.1))
        a = math.sin(TAU * u); O = (np.array([0.36, 1.00 + 0.05 * max(0, -math.cos(TAU * u)), 0.30 - 0.10 * a]), frame(unit((0, 1, 0.14 * a)), Z)); s.g.grip(P, 'L', O[0], O[1][:, 1], (-0.3, 0, 1), (1, -0.6, -0.4), 1.0); return P, W, O
    def dash(s, u, P, bow=False):
        """Running after it: the arms pump, the left one round the bow if there is one."""
        if not bow: return P, None, None
        o = P.at(B + 'Neck').copy(); a = math.sin(TAU * u); O = (o + np.array([0.30, -0.46, 0.16 + 0.10 * a]), frame(unit((0.05, 0.35, 1)), (0, -1, 0.35))); s.g.grip(P, 'L', O[0], O[1][:, 1], (-0.2, -0.6, 0.3), (1, -0.5, -0.6), 1.0); return P, None, O

    def all(s, female):
        w = s.clips['walk']; Ps, stride = w.poses(s.g); n = len(Ps); step = lambda fn, k=1: (lambda u: fn(u * k % 1, Ps[int(round(u * n * k)) % n].copy()))
        s.loop('Chop', 4.8, s.chop, 24); s.loop('Fell', 3.4, s.fell, 24); s.loop('Hoe', 6.6, s.hoe, 14); s.loop('Rake', 3.2, s.rake, 14); s.loop('Dig', 5.4, s.dig, 12); s.loop('Sweep', 4.2, s.sweep, 14); s.loop('Mow', 3.0, s.mow, 15)
        s.loop('Reap', 5.6, s.reap, 11); s.loop('Gather', 6.0, s.gather, 10); s.loop('Pick', 4.8, s.pick, 10); s.loop('Strike', 4.8, s.strike, 20); s.loop('Tap', 5.0, s.tap, 16); s.loop('Craft', 9.0, s.craft, 8); s.loop('Scrape', 2.8, s.scrape, 12); s.loop('Plane', 2.8, lambda u: s.scrape(u, True), 12); s.loop('Grind', 2.6, s.grind, 12); s.loop('Stir', 5.4, s.stir, 10)
        c = s.clips['table']; k = 76; a = round(c.n * 0.16); s.loop('Bench', k / 10, s.capture(c, a, a + min(round((k + 8) / 10 * FPS), round(c.n * 0.68)), k), n=k); c = s.clips['mid']; a = round(c.n * 0.18); s.loop('Upright', k / 10, s.capture(c, a, a + min(round((k + 8) / 10 * FPS), round(c.n * 0.64)), k), n=k)
        s.loop('Staff', 6.0, s.staff, 4); s.loop('Write', 4.5, s.write, 9); s.loop('Haul', 3.0, s.haul, 12); s.loop('Rod', 13.0, s.rod, 10); s.loop('Drive', 2.0, s.drive, 5)
        for name, fn in (('WalkCarry', s.carry), ('WalkShoulder', s.shoulder), ('WalkHead', s.head), ('WalkStaff', s.staffwalk), ('WalkPush', s.push), ('WalkLead', s.lead), ('WalkStalk', s.stalk)): s.loop(name, w.seconds, step(fn), n=n, stride=stride)
        s.loop('Lurk', 5.0, s.low, 5); s.loop('LurkBow', 5.0, lambda u: s.low(u, True), 5); s.loop('Hurl', 2.2, s.hurl, 24); s.loop('Shoot', 3.2, s.shoot, 20); s.loop('Dress', 5.5, s.dress, 12); s.loop('Hoist', 2.8, s.hoist, 16); s.loop('Pluck', 2.0, s.pluck, 14)
        def creep(u, P): s.g.spine(P, pitch=0.42); return s.bowlow(P)
        s.loop('WalkStalkBow', w.seconds, step(creep), n=n, stride=stride); s.loop('WalkGame', w.seconds, step(s.game), n=n, stride=stride); s.loop('WalkStaffLeft', w.seconds, step(lambda u, P: s.game(u, P, True)), n=n, stride=stride)
        r = s.clips['run']; Rs, far = r.poses(s.g); m = len(Rs); q = max(14, min(m, round(r.seconds * 20))); pace = lambda bow: (lambda u: s.dash(u, Rs[int(round(u * m)) % m].copy(), bow)); s.loop('WalkChase', r.seconds, pace(False), n=q, stride=far); s.loop('WalkChaseBow', r.seconds, pace(True), n=q, stride=far)
        s.loop('WalkSow', w.seconds * 2, lambda u: s.sow(u, Ps[int(round(u * n * 2)) % n].copy()), n=2 * n, stride=stride * 2)

def write(name, g, b):
    os.makedirs(OUT, exist_ok=True); rec = np.zeros(b.n, dtype=[('p', '<f4', 3), ('q', '<i2', (len(g.bones), 4)), ('i', '<f4', (2, 7))])
    for k, ((p, q), it) in enumerate(zip(b.poses, b.items)): rec[k] = (p, np.round(np.array(q) * 32767).astype(int), it)
    j = json.dumps(dict(name=name, bones=len(g.bones), frames=b.n, parents=[int(x) for x in g.par], rest=[round(float(x), 5) for x in g.p0.ravel()], clips=b.meta), separators=(',', ':')).encode(); j += b' ' * (-(8 + len(j)) % 16)
    with open(f"{OUT}/{name}.wsw", 'wb') as f: f.write(b'WSW1' + np.uint32(len(j)).tobytes() + j + rec.tobytes())
    print('OK', name, b.n, 'frames', os.path.getsize(f"{OUT}/{name}.wsw") // 1024, 'KB', flush=True)

bvh = lambda n, *a, **k: Take(f'{CMU}/{n}.bvh', *a, **k)
TAKES = dict(chop=bvh('80_71', 4.40, 7.20), fell=bvh('79_01', 1.15, 2.95, fade=0.2), rake=bvh('80_34', 5.05, 6.43, fade=0.15), dig=bvh('80_05', 3.05, 6.0, mirror=True), sweep=bvh('79_55', 1.2, 4.5, mirror=True), stoop=bvh('80_09', 7.0, 10.38), sew=bvh('80_04', 0.9, 8.8, fade=0.6), row=bvh('79_95', 0.95, 3.05, fade=0.2), stir=bvh('79_13', 1.2, 4.0, fade=0.5), rod=bvh('79_35', 3.5, 9.3, fade=0.4))
def lowest(take, near):
    """The moments the hands are at their lowest: the strokes."""
    y = (take.P['LeftHand'][:, 1] + take.P['RightHand'][:, 1]) / 2; return [(lambda i, j: (i + int(np.argmin(y[i:j]))) * take.dt)(int((t - 0.16) / take.dt), int((t + 0.16) / take.dt)) for t in near]
def outward(take):
    """How far the hands are stretched out in front at a moment, from 0 to 1."""
    z = lambda t: (lambda P: (P['LeftHand'][2] + P['RightHand'][2]) / 2)(take.at(t)[0]); a = np.array([z(t) for t in np.linspace(take.a, take.b, 90)]); lo, hi = a.min(), a.max(); return lambda t: float(min(1, max(0, (z(t) - lo) / (hi - lo))))
Worker.hits = lowest(TAKES['chop'], (4.42, 5.35, 6.27, 7.22)); Worker.cuts = [1.15, 2.05, 2.95]; TAKES['chop'].a, TAKES['chop'].b = Worker.hits[0], Worker.hits[3]; Worker.far = {k: outward(TAKES[k]) for k in ('rake', 'row')}
Worker.still = (lambda L: {**{S: np.mean([a[0][S + 'Hand'] for a in L], 0) for S in ('Left', 'Right')}, 'R': np.linalg.svd(np.mean([a[1]['Spine1'] for a in L], 0))})([TAKES['sew'].at(t) for t in np.linspace(0.9, 8.3, 40)]); Worker.still['R'] = Worker.still['R'][0] @ Worker.still['R'][2]
sets = {}
for name in NAMES:
    f = 'Female' in name
    if f not in sets: q = 'f' if f else 'm'; sets[f] = {k: Clip(f'{q}_{v}') for k, v in (('idle', 'idle_neutral_01'), ('walk', 'walk_neutral_01'), ('table', 'work_table'), ('mid', 'work_mid'))}; sets[f]['run'] = Clip('m_run_neutral_01')
    g = Person(load(f"{SRC}/{name}/{name}.fbx")); b = Worker(g, sets[f]); b.all(f); write(name, g, b)
