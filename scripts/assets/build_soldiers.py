"""Builds WorldSim's soldiers and horses from Microsoft Rocketbox (MIT).

  python build_soldiers.py <rocketbox dir> <out dir> mesh   <Military_*|Horse_*> ...   -> .wsp + textures
  python build_soldiers.py <rocketbox dir> <out dir> motion:<cmu bvh dir> <avatar|horse> ...   -> .wsa combat motions

Falling on the back is a recording of the CMU motion capture database (see mocap.py).

Needs `bpy` (4.2), numpy and pillow. A .wsa holds "WSA1", u32 JSON length, JSON
header, bone palettes (frames x bones x 3x4 floats) and item tracks (frames x 5 x
3x4 floats): main hand, off hand, head, chest and hips, each mapping metres in the
item's own space to the figure's space (Y up, facing +Z, left is +X).
"""
import sys, os, json, math, glob
import numpy as np
import bpy
from mathutils import Matrix
from PIL import Image

SRC, OUT, (MODE, _, FALLS), NAMES = sys.argv[1], sys.argv[2], sys.argv[3].partition(':'), sys.argv[4:]
FPS = 15.0
C3 = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)      # Blender (Z up, facing -Y) -> WorldSim


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path)
    return next(o for o in bpy.data.objects if o.type == 'ARMATURE')

def unit(v): v = np.asarray(v, float); return v / max(np.linalg.norm(v), 1e-9)
def rot(axis, a):
    x, y, z = unit(axis); c, s = math.cos(a), math.sin(a); K = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + s * K + (1 - c) * K @ K
def between(a, b):
    a, b = unit(a), unit(b); c = float(a @ b); ax = np.cross(a, b)
    if np.linalg.norm(ax) < 1e-7: return np.eye(3) if c > 0 else rot(np.cross(a, [1, 0, 0.1]), math.pi)
    return rot(ax, math.acos(max(-1, min(1, c))))
def pure(m):
    u, _, v = np.linalg.svd(m); return u @ v
def frame(y, z):
    """Rotation whose columns are x, y, z with y kept exactly."""
    y = unit(y); z = unit(np.asarray(z, float) - y * (np.asarray(z, float) @ y)); return np.stack([np.cross(y, z), y, z], 1)
def sm(a, b, x): t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t)
def key(u, *ks):
    """Smooth interpolation through (time, value) keys."""
    if u <= ks[0][0]: return np.array(ks[0][1], float)
    for (a, x), (b, y) in zip(ks, ks[1:]):
        if u <= b: return np.array(x, float) + (np.array(y, float) - np.array(x, float)) * sm(a, b, u)
    return np.array(ks[-1][1], float)
def ease(u, *ks):
    """Interpolates (time, value[, how]) keys: softly by default, gathering speed with a power, 'on' without slowing down."""
    if u <= ks[0][0]: v = np.array(ks[0][1], float)
    else:
        v = np.array(ks[-1][1], float)
        for a, b in zip(ks, ks[1:]):
            if u <= b[0]: x = (u - a[0]) / (b[0] - a[0]); h = b[2] if len(b) > 2 else None; x = x * x * (3 - 2 * x) if h is None else x if h == 'on' else x ** h; v = np.array(a[1], float) + (np.array(b[1], float) - np.array(a[1], float)) * x; break
    return v if v.ndim else float(v)


class Rig:
    def __init__(s, arm):
        s.bones = [b.name for b in arm.data.bones]; s.ix = {n: i for i, n in enumerate(s.bones)}
        s.par = [s.ix[b.parent.name] if b.parent else -1 for b in arm.data.bones]
        M = [np.array(arm.matrix_world @ b.matrix_local) for b in arm.data.bones]
        s.R0 = np.array([C3 @ pure(m[:3, :3]) for m in M]); s.p0 = np.array([C3 @ m[:3, 3] for m in M])
        s.t = np.array([s.p0[i] if p < 0 else s.R0[p].T @ (s.p0[i] - s.p0[p]) for i, p in enumerate(s.par)])
        s.desc = [[] for _ in s.bones]
        for i in range(len(s.bones)):
            j = i
            while j >= 0: s.desc[j].append(i); j = s.par[j]

class Pose:
    def __init__(s, rig, L, root):
        """L: local rotations; root: position of the first bone."""
        s.g = rig; n = len(rig.bones); s.R = np.zeros((n, 3, 3)); s.p = np.zeros((n, 3))
        for i, q in enumerate(rig.par):
            if q < 0: s.R[i] = L[i]; s.p[i] = root
            else: s.R[i] = s.R[q] @ L[i]; s.p[i] = s.p[q] + s.R[q] @ rig.t[i]
    def copy(s): c = object.__new__(Pose); c.g, c.R, c.p = s.g, s.R.copy(), s.p.copy(); return c
    def i(s, n): return s.g.ix[n]
    def at(s, n): return s.p[s.g.ix[n]]
    def turn(s, n, Q):
        i = s.g.ix[n]; d = s.g.desc[i]; o = s.p[i].copy(); s.R[d] = Q @ s.R[d]; s.p[d] = o + (s.p[d] - o) @ Q.T
    def move(s, v): s.p += v
    def aim(s, n, child, d): s.turn(n, between(s.at(child) - s.at(n), d))
    def limb(s, up, lo, end, target, pole):
        a, b = np.linalg.norm(s.at(lo) - s.at(up)), np.linalg.norm(s.at(end) - s.at(lo)); o = s.at(up).copy(); v = np.asarray(target, float) - o
        d = min(max(np.linalg.norm(v), abs(a - b) + 0.01), (a + b) * 0.998); v = unit(v)
        x = (a * a - b * b + d * d) / (2 * d); h = math.sqrt(max(a * a - x * x, 0)); q = np.asarray(pole, float); q = unit(q - v * (q @ v))
        s.aim(up, lo, v * x + q * h); s.aim(lo, end, o + v * d - s.at(lo))
    def orient(s, n, R): s.turn(n, R @ s.R[s.g.ix[n]].T)
    def delta(s, n): i = s.g.ix[n]; return s.R[i] @ s.g.R0[i].T
    def palette(s):
        out = np.zeros((len(s.g.bones), 3, 4), '<f4')
        for i in range(len(s.g.bones)): D = s.R[i] @ s.g.R0[i].T; out[i, :, :3] = D; out[i, :, 3] = s.p[i] - D @ s.g.p0[i]
        return out
    def mount(s, n): m = np.zeros((3, 4), '<f4'); m[:, :3] = s.delta(n); m[:, 3] = s.at(n); return m


# ------------------------------------------------------------------ people
B = 'Bip01 '
class Person(Rig):
    def __init__(s, arm):
        super().__init__(arm); s.hand = {}
        for S in 'LR':
            h = s.ix[B + S + ' Hand']; P = lambda f: s.p0[s.ix[f'{B}{S} Finger{f}']]
            f = unit((P(1) + P(2) + P(3)) / 3 - s.p0[h]); g = unit(P(1) - P(4)); g = unit(g - f * (g @ f)); n = np.cross(f, g)
            curl = P('22') - P(2); curl = curl - f * (curl @ f)
            if curl @ n < 0: n = -n
            s.hand[S] = dict(f=f, g=g, n=n, R=np.stack([f, g, n], 1), reach=np.linalg.norm(P(2) - s.p0[h]))
        s.leg = sum(np.linalg.norm(s.p0[s.ix[B + 'L ' + b]] - s.p0[s.par[s.ix[B + 'L ' + b]]]) for b in ('Calf', 'Foot'))
        s.ankle = s.p0[s.ix[B + 'L Foot']][1]
    def grip(s, P, S, pos, axis, fdir, pole, fist=1.0):
        """Closes a hand round a shaft at `pos`; thumb side along `axis`, knuckles leading towards `fdir`."""
        h = s.hand[S]; g = unit(axis); f = unit(np.asarray(fdir, float) - g * (np.asarray(fdir, float) @ g)); n = np.cross(f, g) * (1 if np.cross(h['f'], h['g']) @ h['n'] > 0 else -1)
        W = np.stack([f, g, n], 1); D = W @ h['R'].T                  # turns rest directions into wanted ones
        wrist = np.asarray(pos, float) - f * (h['reach'] * 0.86) - n * 0.028
        far = wrist - P.at(f'{B}{S} UpperArm'); most = 0.985 * (np.linalg.norm(P.at(f'{B}{S} Forearm') - P.at(f'{B}{S} UpperArm')) + np.linalg.norm(P.at(f'{B}{S} Hand') - P.at(f'{B}{S} Forearm')))
        if np.linalg.norm(far) > most: P.turn(f'{B}{S} Clavicle', rot(np.cross(P.at(f'{B}{S} UpperArm') - P.at(f'{B}{S} Clavicle'), far), min(0.45, (np.linalg.norm(far) - most) * 3)))
        P.limb(f'{B}{S} UpperArm', f'{B}{S} Forearm', f'{B}{S} Hand', wrist, pole)
        P.orient(f'{B}{S} Hand', D @ s.R0[s.ix[f'{B}{S} Hand']]); s.fist(P, S, fist)
    def fist(s, P, S, k):
        h = s.hand[S]; D = P.delta(f'{B}{S} Hand'); ax = D @ np.cross(h['f'], h['n'])
        for f in '1234':
            for j, a in ((f, 1.05), (f + '1', 1.25), (f + '2', 0.8)):
                if f'{B}{S} Finger{j}' in s.ix: P.turn(f'{B}{S} Finger{j}', rot(ax, a * k))
        for j, a in (('0', 0.35), ('01', 0.5), ('02', 0.5)):
            if f'{B}{S} Finger{j}' in s.ix: P.turn(f'{B}{S} Finger{j}', rot(ax, a * k))
    def feet(s, P, l, r, yaw=(0.25, -0.45), lift=(0, 0)):
        for S, t, y, up, sg in (('L', l, yaw[0], lift[0], 1), ('R', r, yaw[1], lift[1], -1)):
            t = np.array(t, float); t[1] += s.ankle
            P.limb(f'{B}{S} Thigh', f'{B}{S} Calf', f'{B}{S} Foot', t, [math.sin(y) + 0.12 * sg, 0.1, math.cos(y)])
            P.orient(f'{B}{S} Foot', rot([0, 1, 0], y) @ rot([1, 0, 0], up) @ s.R0[s.ix[f'{B}{S} Foot']])
    def spine(s, P, pitch=0, yaw=0, roll=0, head=True):
        """Bends the back in two joints; the head keeps looking ahead."""
        h = P.R[s.desc[s.ix[B + 'Head']]].copy() if head else None
        for b in ('Spine1', 'Spine2'): P.turn(B + b, rot([0, 1, 0], yaw / 2) @ rot([1, 0, 0], pitch / 2) @ rot([0, 0, 1], roll / 2))
        if head:
            i = s.ix[B + 'Head']; P.turn(B + 'Neck', rot([0, 1, 0], -yaw * 0.4) @ rot([1, 0, 0], -pitch * 0.3)); P.turn(B + 'Head', pure(h[0] @ P.R[i].T * 0.8 + np.eye(3) * 0.2))


def read_clip(file):
    """Per frame: world rotation of the root, local rotations of the bones, root position."""
    arm = load(f"{SRC}/anim/{file}.max.fbx"); act = arm.animation_data.action; f0, f1 = act.frame_range; rate = bpy.context.scene.render.fps
    n = max(2, round((f1 - f0) / rate * FPS)); out = []
    for i in range(n + 1):
        t = f0 + (f1 - f0) * i / n; bpy.context.scene.frame_set(int(t), subframe=t - int(t)); W = {}
        for pb in arm.pose.bones: W[pb.name] = pure(np.array(pb.matrix)[:3, :3])
        loc = {pb.name: (W[pb.parent.name].T @ W[pb.name] if pb.parent else W[pb.name]) for pb in arm.pose.bones}
        m = np.array(arm.matrix_world); out.append((C3 @ pure(m[:3, :3]), loc, C3 @ m[:3, 3]))
    g = Rig(arm); leg = sum(np.linalg.norm(g.p0[g.ix[B + 'L ' + b]] - g.p0[g.par[g.ix[B + 'L ' + b]]]) for b in ('Calf', 'Foot'))
    return out, n, (f1 - f0) / rate, leg

class Clip:
    def __init__(s, file): s.fr, s.n, s.seconds, s.leg = read_clip(file)
    def poses(s, g, still=False):
        """The clip on this person's proportions, walking on the spot, heading +Z."""
        k = g.leg / s.leg; p0, p1 = s.fr[0][2], s.fr[-1][2]; drift = p1 - p0; drift[1] = 0; dist = np.linalg.norm(drift) * k
        moving = np.linalg.norm(drift) > 0.2; H = rot([0, 1, 0], -math.atan2(drift[0], drift[2])) if moving else np.eye(3); out = []
        for i in range(s.n):
            R, loc, p = s.fr[i]; q = p - p0 - (drift * i / s.n if moving else 0); q[1] = p[1]
            L = [loc.get(b, np.eye(3)) for b in g.bones]; L[0] = H @ R @ L[0]; out.append(Pose(g, L, H @ q * k))
        low = min(min(P.at(B + 'L Foot')[1], P.at(B + 'R Foot')[1]) for P in out)
        for P in out: P.move([0, g.ankle - low, 0])
        return out, dist


def hold(g, P, W, left=None, free=None, fist=1.0, rf=(0.35, 0.1, 1), rp=(-1, -0.6, -0.5), lp=(1, -0.8, -0.2)):
    """Puts the main item W = (pos, rotation) in the right hand; `left` is (pos, axis, fdir) of the other."""
    g.grip(P, 'R', W[0], W[1][:, 1], rf, rp, fist)
    if left is not None: g.grip(P, 'L', left[0], left[1], left[2], lp, 0.9)

def item(W):
    m = np.zeros((3, 4), '<f4')
    if W is None: return m                                    # collapses to nothing
    m[:, :3] = W[1]; m[:, 3] = W[0]; return m


class Builder:
    def __init__(s, g, clips):
        s.g = g; s.pal, s.trk, s.meta, s.n = [], [], [], 0; s.clips = clips
        s.idle, _ = clips['idle'].poses(g)
    def add(s, name, frames, seconds, stride=0.0, hit=0.0):
        g = s.g
        for P, W, O in frames:
            s.pal.append(P.palette()); s.trk.append(np.stack([item(W), item(O), P.mount(B + 'Head'), P.mount(B + 'Spine2'), P.mount(B + 'Pelvis')]))
        s.meta.append(dict(name=name, start=s.n, frames=len(frames), seconds=seconds, stride=stride, hit=hit)); s.n += len(frames)
    def chest(s, P): return P.at(B + 'Neck'), P.delta(B + 'Spine2')
    # Item in the chest's own space, so it moves with the body.
    def onchest(s, P, pos, y, z): o, D = s.chest(P); return (o + D @ np.array(pos, float), D @ frame(y, z))

    # ---- how each kind of soldier carries things ----
    def carry(s, P, style, how, u):
        g = s.g
        if style == 1:                                         # hand weapon and shield
            pos, y, z = {'stand': ((-0.30, -0.40, 0.20), (0.10, 0.80, 0.55), (0, -0.5, 1)), 'walk': ((-0.31, -0.46, 0.18), (0.05, 0.72, 0.70), (0, -0.6, 1)), 'run': ((-0.33, -0.22, 0.10), (-0.10, 0.95, -0.15), (0, 0.1, 1))}[how]
            W = s.onchest(P, pos, y, z); hold(g, P, W); O = s.shield(P, (0.13, -0.27, 0.33)); return W, O
        if style == 2:                                         # long shaft in both hands, or shouldered
            if how == 'stand':
                W = (np.array([-0.40, 1.12, 0.22]), frame([0, 1, 0.02], [0, 0, 1])); hold(g, P, W, rf=(0.2, 0, 1)); s.rest(P, 'L'); return W, None
            if how == 'walk':
                W = s.onchest(P, (-0.21, -0.27, 0.22), (0.06, 1, -0.38), (0, 0.3, 1)); hold(g, P, W, rf=(0.5, 0, 1)); return W, None
            W = s.onchest(P, (-0.24, -0.42, 0.02), (0.22, 0.12, 1), (0, 1, 0)); hold(g, P, W, (W[0] + W[1][:, 1] * 0.62, W[1][:, 1], (-0.6, 0.6, 0.1)), rf=(0.8, -0.4, 0.2)); return W, None
        if style == 3:                                         # bow in the left hand, arrow in the right
            O = s.onchest(P, {'stand': (0.30, -0.42, 0.18), 'walk': (0.31, -0.50, 0.14), 'run': (0.30, -0.32, 0.26)}[how], (-0.25, 0.75, 0.6), (0.3, -0.6, 0.75)); g.grip(P, 'L', O[0], O[1][:, 1], O[1][:, 2], (1, -0.8, -0.6)); 
            g.fist(P, 'R', 0.6); return None, O
        # firearm held across the chest
        pos, y = {'stand': ((-0.17, -0.36, 0.16), (0.62, 0.50, 0.42)), 'walk': ((-0.16, -0.38, 0.17), (0.72, 0.42, 0.38)), 'run': ((-0.17, -0.34, 0.18), (0.70, 0.55, 0.35))}[how]
        W = s.onchest(P, pos, y, (0.2, -1, 0.3)); hold(g, P, W, (W[0] + W[1][:, 1] * 0.36, W[1][:, 1], (-0.4, 0.2, 1)), rf=(0.6, -0.1, 0.8)); return W, None
    def shield(s, P, at, face=(0.12, 0, 1), up=(0, 1, 0)):
        O = s.onchest(P, at, up, face); s.g.grip(P, 'L', O[0] - O[1][:, 2] * 0.05, O[1] @ np.array([-0.9, 0.35, 0]), O[1] @ np.array([-0.35, -0.9, 0.1]), (1, -0.9, -0.1)); return O
    def rest(s, P, S):
        x = 1 if S == 'L' else -1; o = P.at(f'{B}{S} UpperArm'); P.limb(f'{B}{S} UpperArm', f'{B}{S} Forearm', f'{B}{S} Hand', o + np.array([0.12 * x, -0.50, 0.08]), (x * 0.4, 0, -1)); s.g.fist(P, S, 0.35)

    def moves(s, style, tag):
        g = s.g; idle = s.idle; n = 30; F = []
        for i in range(n):
            P = idle[0].copy(); b = math.sin(2 * math.pi * i / n); s.spine_breath(P, b); g.feet(P, (0.13, 0, 0.10), (-0.13, 0, -0.08)); W, O = s.carry(P, style, 'stand', i / n); F.append((P, W, O))
        s.add('Stand' + tag, F, 2.0)
        for name, how in (('Walk', 'walk'), ('Run', 'run')):
            Ps, d = s.clips[how].poses(g); F = []
            for i, P in enumerate(Ps):
                if how == 'run': g.spine(P, pitch=0.16)
                W, O = s.carry(P, style, how, i / len(Ps)); F.append((P, W, O))
            s.add(name + tag, F, s.clips[how].seconds, d)
    def spine_breath(s, P, b): s.g.spine(P, pitch=0.02 + 0.012 * b, yaw=-0.06)

    def stance(s, lean=0.0, low=0.05, fwd=0.0, yaw=0.0, hips=0.0, l=(0.14, 0, 0.26), r=(-0.15, 0, -0.26), roll=0.0, lift=(0, 0)):
        P = s.idle[0].copy(); o = P.at(B + 'Pelvis').copy(); P.move([-o[0], -low, fwd - o[2]]); P.turn(B + 'Pelvis', rot([0, 1, 0], hips)) if hips else None; s.g.feet(P, l, r, lift=lift); s.g.spine(P, pitch=lean, yaw=yaw, roll=roll); return P
    def loop(s, name, seconds, fn, hit=0.0, once=False, fps=FPS):
        n = round(seconds * fps); s.add(name, [fn(i / (n - 1) if once else i / n) for i in range(n)], seconds, 0.0, hit)

    # ---- fighting ----
    def slash(s, u):
        """The hips lead, the trunk follows, the arm comes last; the blow carries on past the mark and is brought back to guard."""
        k = lambda *a: ease(u, *a); yaw = k((0, 0.0), (0.30, -0.62), (0.50, 0.42, 1.7), (0.62, 0.55), (1, 0.0)); hips = k((0, 0), (0.24, -0.22), (0.44, 0.26, 1.5), (0.62, 0.28), (1, 0)); fwd = k((0, 0), (0.26, -0.06), (0.47, 0.17, 1.5), (0.64, 0.16), (1, 0)); step = math.sin(math.pi * sm(0.28, 0.46, u))
        P = s.stance(lean=k((0, 0.08), (0.28, -0.07), (0.50, 0.30, 1.6), (0.62, 0.34), (1, 0.08)), low=0.06 + max(fwd, 0) * 0.30 + 0.02 * sm(0, 0.26, u) * (1 - sm(0.3, 0.45, u)), fwd=fwd, yaw=yaw, hips=hips, l=(0.14, 0.05 * step, 0.24 + max(fwd, 0) * 1.1), r=(-0.15, 0, -0.26), lift=(0.15 * step, 0.5 * sm(0.38, 0.52, u) * (1 - sm(0.7, 0.95, u))))
        o = P.at(B + 'Neck').copy(); pos = o + k((0, (-0.30, -0.33, 0.26)), (0.18, (-0.38, -0.06, 0.10)), (0.32, (-0.33, 0.20, -0.10)), (0.44, (-0.20, 0.06, 0.40), 1.5), (0.52, (0.06, -0.34, 0.54), 'on'), (0.62, (0.16, -0.48, 0.34)), (0.78, (-0.06, -0.46, 0.34)), (1, (-0.30, -0.33, 0.26)))
        y = k((0, (0.1, 0.85, 0.5)), (0.18, (0.05, 1.0, 0.1)), (0.32, (0.20, 0.45, -0.90)), (0.40, (0.05, 1.0, -0.20), 1.4), (0.46, (0.05, 0.55, 0.85), 'on'), (0.53, (0.45, -0.45, 0.80), 'on'), (0.64, (0.85, -0.50, 0.15)), (0.80, (0.50, 0.40, 0.70)), (1, (0.1, 0.85, 0.5)))
        W = (pos, frame(y, (0.3, -1, 0.5))); hold(s.g, P, W, rf=(0.4, -0.2, 1)); g = s.shield(P, (0.17 + 0.05 * abs(yaw), -0.25, 0.30)); return P, W, g
    def stab(s, u):
        """From behind the shield: coiled, driven out from the back foot, snatched back."""
        a = ease(u, (0, 0), (0.36, -0.40), (0.54, 1, 1.9), (0.60, 0.97), (0.78, 0.15), (1, 0)); b = ease(u, (0, 0), (0.30, -0.45), (0.50, 1, 1.6), (0.62, 1), (0.88, 0.05), (1, 0)); step = math.sin(math.pi * sm(0.30, 0.50, u)); m = max(b, 0)
        P = s.stance(lean=0.10 + 0.18 * m, low=0.08 + 0.06 * m + 0.02 * max(-b, 0), fwd=0.17 * b, yaw=0.40 * a - 0.12, hips=0.24 * b, l=(0.14, 0.04 * step, 0.28 + 0.16 * m), lift=(0.12 * step, 0.6 * m)); o = P.at(B + 'Neck').copy(); c = max(a, 0)
        W = (o + np.array([-0.28 + 0.12 * c, -0.32 + 0.08 * c, 0.14 + 0.44 * a]), frame((0.10, 0.12 + 0.05 * math.sin(6 * u) * (1 - c), 1), (0, -1, 0.1))); hold(s.g, P, W, rf=(0.5, -0.9, 0.4)); return P, W, s.shield(P, (0.15 + 0.06 * c, -0.24, 0.32 - 0.05 * c))
    def thrust(s, u):
        """A spear or bayonet: drawn back, then legs, hips and arms go into the lunge one after the other."""
        a = ease(u, (0, 0), (0.34, -0.50), (0.51, 1, 1.9), (0.58, 0.97), (0.76, 0.1), (1, 0)); b = ease(u, (0, 0), (0.28, -0.5), (0.47, 1, 1.6), (0.60, 1), (0.88, 0.05), (1, 0)); step = math.sin(math.pi * sm(0.28, 0.47, u)); m = max(b, 0)
        P = s.stance(lean=0.14 + 0.17 * m, low=0.09 + 0.07 * m + 0.02 * max(-b, 0), fwd=0.18 * b, yaw=-0.45 + 0.30 * a, hips=0.10 + 0.16 * b, l=(0.14, 0.05 * step, 0.32 + 0.20 * m), r=(-0.17, 0, -0.32), lift=(0.15 * step, 0.55 * m))
        o = P.at(B + 'Neck').copy(); y = unit((0.14, 0.05 + 0.03 * a + 0.04 * math.sin(2 * math.pi * u) * (1 - max(a, 0)), 1)); W = (o + np.array([-0.27, -0.42, -0.06 + 0.38 * a]), frame(y, (0, -1, 0))); hold(s.g, P, W, (W[0] + y * 0.58, y, (-0.5, 0.7, 0.2)), rf=(0.7, -0.6, 0.1)); return P, W, None
    def shootbow(s, u):
        d = float(key(u, (0, 0), (0.12, 0), (0.42, 1), (0.60, 1), (0.615, 0), (1, 0))); up = float(key(u, (0, 0.0), (0.42, 1), (0.66, 1), (0.9, 0), (1, 0)))
        P = s.stance(lean=0.02, low=0.03, yaw=-1.05 * up - 0.15, l=(0.10, 0, 0.24), r=(-0.16, 0, -0.22)); o = P.at(B + 'Neck').copy(); aim = unit((0.04, 0.42 * up - 0.30 * (1 - up), 1))
        O = (o + np.array([0.10, -0.05, 0.0]) + aim * 0.60 + np.array([0, -0.22, -0.12]) * (1 - up), frame(unit((0.10 + 0.4 * (1 - up), 1, -0.3)), aim)); s.g.grip(P, 'L', O[0], O[1][:, 1], O[1][:, 2], (1, -0.6, 0.0), 1.0)
        back = key(u, (0, (-0.18, 0.10, -0.12)), (0.10, (-0.16, 0.06, -0.12)), (0.20, (0, 0, 0)), (0.62, (0, 0, 0)), (0.74, (-0.16, 0.0, -0.10)), (1, (-0.18, 0.10, -0.12)))
        at = O[0] - O[1][:, 2] * (0.16 + 0.46 * d); hand = at + back * (2.0 if u > 0.62 or u < 0.2 else 1); s.g.grip(P, 'R', hand, O[1][:, 1], O[1][:, 2], (-1, 0.25, -0.6), 0.8)
        nocked = 0.17 < u < 0.61; W = (at, frame(O[1][:, 2], O[1][:, 1])) if nocked else None; return P, W, O
    def firing(s, P, kick, u=0, aim=(0.0, 0.0, 1.0)):
        o = P.at(B + 'R UpperArm').copy(); y = unit(aim); W = (o + np.array([0.075, 0.015, 0.23]) - y * 0.05 * kick + np.array([0, 0.012 * kick, 0]), frame(y + np.array([0, 0.05 * kick, 0]), (0, -1, 0)))
        hold(s.g, P, W, (W[0] + W[1][:, 1] * 0.36 + np.array([0, -0.02, 0]), W[1][:, 1], (-0.5, 0.75, 0.35)), rf=(0.55, 0.35, 0.75), rp=(-1, -0.35, -0.2), lp=(0.5, -1, 0)); P.turn(B + 'Head', rot([0, 0, 1], 0.16) @ rot([1, 0, 0], 0.08)); return P, W, None
    def fire(s, u): k = math.exp(-((u - 0.5) % 1) * 9) if u >= 0.5 else 0; b = math.sin(2 * math.pi * u); return s.firing(s.stance(lean=0.08 - 0.09 * k + 0.008 * b, low=0.04 - 0.01 * k + 0.004 * b, fwd=-0.025 * k, hips=-0.10, yaw=-0.55 - 0.07 * k, l=(0.12, 0, 0.24), r=(-0.17, 0, -0.20)), k)
    def kneelpose(s, lean=0.08, yaw=-0.5):
        P = s.idle[0].copy(); o = P.at(B + 'Pelvis').copy(); P.move([-o[0], 0.50 * s.g.leg / 0.8 - o[1], -0.06 - o[2]]); s.g.feet(P, (0.13, 0, 0.32), (-0.14, 0.02, -0.40), lift=(0, 1.0)); s.g.spine(P, pitch=lean, yaw=yaw); return P
    def kneel(s, u): k = math.exp(-((u - 0.5) % 1) * 9) if u >= 0.5 else 0; return s.firing(s.kneelpose(0.10 - 0.04 * k), k)
    def ram(s, u):
        """Muzzle loading: butt on the ground, ramrod down the barrel."""
        P = s.stance(lean=0.16, low=0.02, l=(0.16, 0, 0.12), r=(-0.14, 0, -0.04)); a = 0.5 - 0.5 * math.cos(u * 6 * math.pi); W = (np.array([0.10, 0.62, 0.36]), frame((-0.05, 1, 0.06), (0, 0, 1)))
        s.g.grip(P, 'L', W[0] + W[1][:, 1] * 0.38, W[1][:, 1], (-0.7, 0, 0.6), (1, -0.6, 0)); s.g.grip(P, 'R', W[0] + W[1][:, 1] * (0.80 + 0.16 * a), W[1][:, 1], (0.8, 0, 0.5), (-1, 0.1, 0.1)); return P, W, None
    def throw(s, u):
        """A javelin: weight back on the right foot, a step, and the arm whips over after the shoulder."""
        k = lambda *a: ease(u, *a); yaw = k((0, -0.2), (0.40, -0.80), (0.55, 0.45, 1.6), (0.68, 0.60), (1, -0.2)); hips = k((0, 0), (0.36, -0.28), (0.50, 0.25, 1.5), (0.68, 0.30), (1, 0)); fwd = k((0, 0), (0.38, -0.10), (0.55, 0.17, 1.5), (0.72, 0.18), (1, 0)); step = math.sin(math.pi * sm(0.34, 0.50, u))
        P = s.stance(lean=k((0, 0.05), (0.40, -0.18), (0.56, 0.26, 1.6), (0.68, 0.40), (1, 0.05)), low=0.06 + 0.25 * max(fwd, 0), fwd=fwd, yaw=yaw, hips=hips, l=(0.14, 0.07 * step, 0.28 + 0.8 * max(fwd, 0)), r=(-0.16, 0, -0.26), lift=(0.2 * step, 0.7 * sm(0.48, 0.60, u) * (1 - sm(0.78, 0.98, u))))
        o = P.at(B + 'Neck').copy(); pos = o + k((0, (-0.32, -0.02, 0.10)), (0.40, (-0.36, 0.16, -0.38)), (0.49, (-0.34, 0.24, -0.06), 1.7), (0.56, (-0.24, 0.26, 0.42), 'on'), (0.70, (0.08, -0.42, 0.42)), (1, (-0.32, -0.02, 0.10))); y = k((0, (0, 0.45, 1)), (0.40, (0.05, 0.40, 1)), (0.56, (0, 0.10, 1)), (0.7, (0.1, -0.5, 1)), (1, (0, 0.45, 1)))
        W = (pos, frame(y, (0, 1, 0))); hold(s.g, P, W, rf=(0.3, 0.9, 0.2), rp=(-1, 0.1, -0.3)); O = s.shield(P, (0.22, -0.22, 0.30)); return P, (W if u < 0.56 or u > 0.86 else None), O
    def crew(s, u):
        """Serving a gun: bends, lifts a round and rams it home."""
        k = lambda *a: key(u, *a); P = s.stance(lean=float(k((0, 0.15), (0.3, 0.75), (0.55, 0.12), (0.72, 0.30), (1, 0.15))), low=float(k((0, 0.04), (0.3, 0.22), (0.55, 0.04), (1, 0.04))), yaw=float(k((0, 0), (0.3, -0.5), (0.55, 0.1), (1, 0))), l=(0.17, 0, 0.18), r=(-0.17, 0, -0.14))
        o = P.at(B + 'Neck').copy(); c = o + k((0, (0, -0.35, 0.34)), (0.3, (-0.10, -0.52, 0.34)), (0.55, (0, -0.30, 0.34)), (0.72, (0, -0.22, 0.52)), (1, (0, -0.35, 0.34)))
        s.g.grip(P, 'R', c + np.array([-0.12, 0, 0]), (0, 1, 0.3), (0.8, 0, 0.6), (-1, -0.7, -0.2), 0.4); s.g.grip(P, 'L', c + np.array([0.12, 0, 0]), (0, 1, 0.3), (-0.8, 0, 0.6), (1, -0.7, -0.2), 0.4); return P, None, None
    def cheer(s, u):
        """The weapon pumped overhead, twice, off the toes, the free side thrown back."""
        f = u * 2 % 1; a = ease(f, (0, 0), (0.30, 1, 0.7), (0.45, 1), (1, 0)); m = 1 if u < 0.5 else 0.8; P = s.stance(lean=-0.05 - 0.10 * a, low=0.05 - 0.045 * a * m, yaw=-0.16 * a, hips=-0.05 * a, l=(0.15, 0.03 * a, 0.10), r=(-0.15, 0.03 * a, -0.06), lift=(0.35 * a * m, 0.35 * a * m)); o = P.at(B + 'Neck').copy()
        P.turn(B + 'Head', rot([1, 0, 0], -0.22 * a)); W = (o + np.array([-0.27, 0.08 + 0.38 * a * m, 0.14]), frame((-0.05, 1, 0.30 - 0.45 * a), (0, 0, 1))); hold(s.g, P, W, rf=(0.1, 0.3, 1), rp=(-1, 0.2, 0)); O = s.shield(P, (0.26, -0.18, 0.28)); return P, W, O

    # ---- mounted: the figure's origin is the saddle ----
    def seat(s, u, lean=0.05, yaw=0.0):
        P = s.idle[0].copy(); o = P.at(B + 'Pelvis').copy(); P.move([-o[0], 0.10 - o[1], -0.05 - o[2]])
        for S, x in (('L', 1), ('R', -1)):
            P.limb(f'{B}{S} Thigh', f'{B}{S} Calf', f'{B}{S} Foot', (0.34 * x, -0.60, 0.06), (0.75 * x, 0.2, 1)); P.orient(f'{B}{S} Foot', rot([0, 1, 0], 0.25 * x) @ rot([1, 0, 0], -0.15) @ s.g.R0[s.g.ix[f'{B}{S} Foot']])
        s.g.spine(P, pitch=lean + 0.04 * math.sin(2 * math.pi * u), yaw=yaw); return P
    def reins(s, P): s.g.grip(P, 'L', P.at(B + 'Neck') + np.array([0.06, -0.42, 0.34]), (0.2, 0.7, 0.5), (-0.4, -0.2, 1), (1, -0.8, 0), 1.0)
    def ride(s, u): P = s.seat(u); s.reins(P); o = P.at(B + 'Neck').copy(); W = (o + np.array([-0.30, -0.30, 0.20]), frame((-0.05, 1, 0.12), (0, 0, 1))); hold(s.g, P, W); return P, W, None
    def rideslash(s, u):
        k = lambda *a: ease(u, *a); P = s.seat(u, k((0, 0.1), (0.3, -0.02), (0.54, 0.34, 1.6), (0.66, 0.34), (1, 0.1)), k((0, 0), (0.3, -0.6), (0.54, 0.34, 1.7), (0.66, 0.42), (1, 0))); s.reins(P); o = P.at(B + 'Neck').copy()
        W = (o + k((0, (-0.34, -0.1, 0.2)), (0.32, (-0.40, 0.30, -0.14)), (0.44, (-0.42, 0.14, 0.34), 1.5), (0.54, (-0.42, -0.38, 0.38), 'on'), (0.70, (-0.44, -0.40, -0.04)), (1, (-0.34, -0.1, 0.2))), frame(k((0, (0, 1, 0.3)), (0.32, (0.1, 0.6, -0.9)), (0.42, (-0.1, 1, 0.3), 1.5), (0.54, (-0.3, -0.6, 0.9), 'on'), (0.70, (-0.3, -0.7, -0.6)), (0.84, (-0.5, 0.5, 0.3)), (1, (0, 1, 0.3))), (-0.4, -0.4, 1))); hold(s.g, P, W, rf=(-0.2, -0.1, 1)); return P, W, None
    def ridelance(s, u): P = s.seat(u, 0.24, 0.1); s.reins(P); o = P.at(B + 'R UpperArm').copy(); W = (o + np.array([-0.02, -0.34, 0.12]), frame((0.12, -0.03 + 0.02 * math.sin(2 * math.pi * u), 1), (0, -1, 0))); hold(s.g, P, W, rf=(0.7, -0.6, 0.1), rp=(-1, -0.4, -1)); return P, W, None
    def ridebow(s, u): P0 = s.seat(u, 0.05, -0.8); return s.bowupper(P0, u)
    def bowupper(s, P, u):
        d = float(key(u, (0, 0), (0.12, 0), (0.42, 1), (0.60, 1), (0.615, 0), (1, 0))); o = P.at(B + 'Neck').copy(); aim = unit((0.1, 0.22, 1)); O = (o + np.array([0.12, -0.08, 0]) + aim * 0.58, frame((0.1, 1, -0.2), aim)); s.g.grip(P, 'L', O[0], O[1][:, 1], O[1][:, 2], (1, -0.6, 0), 1.0)
        at = O[0] - O[1][:, 2] * (0.16 + 0.44 * d); s.g.grip(P, 'R', at, O[1][:, 1], O[1][:, 2], (-1, 0.25, -0.6), 0.8); return P, ((at, frame(O[1][:, 2], O[1][:, 1])) if 0.17 < u < 0.61 else None), O
    def ridegun(s, u): k = math.exp(-((u - 0.5) % 1) * 9) if u >= 0.5 else 0; return s.firing(s.seat(u, 0.08, -0.5), k)

    # ---- falling ----
    def drops(s, t, sg, at):
        """Weapon and shield fall out of the hands on to the ground beside the body `at`."""
        q = ease(t, (0, 0), (0.55, 1, 1.8), (1, 1)); x, z = at; mix = lambda a, b: np.array(a) * (1 - q) + np.array(b) * q
        W = (mix((-0.35, 0.95, 0.30), (x - 0.62, 0.04, z + 0.20 * sg)), frame(unit(mix((0.1, 1, 0.3), (0.45, 0.0, 0.9))), (0.4, 0.0, -0.4) if q < 0.5 else (0, 1, 0))); return W, (mix((0.35, 0.95, 0.30), (x + 0.72, 0.05, z - 0.15 * sg)), frame(unit(mix((0, 1, 0), (0.3, 0.05, 1))), unit(mix((0, 0, 1), (0, 1, 0)))))
    def dieback(s, u):
        """Struck and thrown on the back: a recorded fall."""
        T, R, hip = s.fall.at(s.fall.a + (s.fall.b - s.fall.a - 0.01) * (0.9 * u + 0.1 * u * u)); g = s.g; k = g.leg / 0.81; P = s.idle[0].copy(); start = s.fall.at(s.fall.a)[2]
        for b, src in (('Pelvis', 'Hips'), ('Spine', 'LowerBack'), ('Spine1', 'Spine'), ('Spine2', 'Spine1'), ('Neck', 'Neck1'), ('Head', 'Head')):
            if B + b in g.ix: P.turn(B + b, R[src] @ P.delta(B + b).T)
        m = (P.at(B + 'L Thigh') + P.at(B + 'R Thigh')) / 2; at = (hip - [start[0], 0, start[2]]) * k; P.move([at[0], max(at[1] + g.ankle, 0.115), at[2]] - m); off = np.array([start[0], 0, start[2]]) * k
        for S, x in (('L', 1), ('R', -1)):
            N = {'L': 'Left', 'R': 'Right'}[S]; f = T[N + 'Foot'] * k - off + [0, g.ankle, 0]; f[1] = max(f[1], g.ankle * 0.75); kn = T[N + 'Leg'] - (T[N + 'UpLeg'] + T[N + 'Foot']) / 2; P.limb(f'{B}{S} Thigh', f'{B}{S} Calf', f'{B}{S} Foot', f, unit(kn) + np.array([0.1 * x, 0.25, 0.1])); P.orient(f'{B}{S} Foot', R[N + 'Foot'] @ g.R0[g.ix[f'{B}{S} Foot']])
            d1, d2 = unit(T[N + 'ForeArm'] - T[N + 'Arm']), unit(T[N + 'Hand'] - T[N + 'ForeArm']); o = P.at(f'{B}{S} UpperArm'); e = o + d1 * np.linalg.norm(P.at(f'{B}{S} Forearm') - o) + d2 * np.linalg.norm(P.at(f'{B}{S} Hand') - P.at(f'{B}{S} Forearm')); e[1] = max(e[1], 0.06); P.limb(f'{B}{S} UpperArm', f'{B}{S} Forearm', f'{B}{S} Hand', e, d1 - d2 + np.array([0.2 * x, 0.1, 0])); g.fist(P, S, 0.3)
        c = P.at(B + 'Pelvis'); return (P, *s.drops(u, -1, (float(c[0]) * 0, -0.45)))
    def diefront(s, u):
        """Hit, the knees give way first; for a moment on them, and then over on the face."""
        k = lambda *a: ease(u, *a); P = s.stance(); g = s.g; H = P.at(B + 'Pelvis')[1]; kn = 0.52 * g.leg / 0.81; o = P.at(B + 'Pelvis').copy(); a = k((0, 0), (0.12, -0.16), (0.42, 0.20), (0.52, 0.32), (0.82, 1.55, 1.9), (0.87, 1.48), (0.92, 1.52), (1, 1.50)); y = k((0, H), (0.12, H * 0.97), (0.42, kn, 1.7), (0.47, kn + 0.015), (0.55, kn), (0.82, 0.135, 1.8), (0.87, 0.155), (1, 0.13)); z = k((0, 0), (0.42, 0.10), (0.55, 0.16), (0.82, 0.48, 1.5), (1, 0.50)); side = k((0, 0), (0.5, 0.03), (1, 0.08))
        P.move([side - o[0], y - o[1], z - o[2]]); P.turn(B + 'Pelvis', rot([0, 0, 1], k((0, 0), (0.4, 0.06), (0.8, 0.16), (1, 0.16))) @ rot([1, 0, 0], a)); g.spine(P, pitch=k((0, 0), (0.12, -0.18), (0.45, 0.45), (0.80, 0.08), (1, 0.02)), yaw=k((0, 0), (0.12, 0.25), (0.6, 0.1), (1, 0.05)), head=False); b = P.at(B + 'Pelvis').copy(); m = k((0, 0), (0.42, 1, 1.5), (1, 1)); q = k((0, 0), (0.52, 0), (0.84, 1, 1.5), (1, 1))
        for S, x, bend in (('L', 1, 0.90), ('R', -1, 0.97)):
            st = np.array([0.13 * x, g.ankle, 0.16 * x]); mid = np.array([0.16 * x + side, 0.10, b[2] - 0.40 - 0.04 * x]); end = np.array([b[0] + 0.17 * x, 0.085, b[2] - g.leg * bend]); f = st * (1 - m) + mid * m; f = f * (1 - q) + end * q; f[1] += 0.05 * math.sin(math.pi * m) * (1 - q)
            P.limb(f'{B}{S} Thigh', f'{B}{S} Calf', f'{B}{S} Foot', f, (0.22 * x, -0.8 * m * (1 - q) - 0.5 * q, 1 - 0.6 * q)); P.orient(f'{B}{S} Foot', rot([1, 0, 0], 1.25 * m + 0.20 * q) @ g.R0[g.ix[f'{B}{S} Foot']])
        for S, x in (('L', 1), ('R', -1)):
            sh = P.at(f'{B}{S} UpperArm'); st = sh + np.array([0.18 * x, -0.42, 0.14]); air = sh + np.array([0.34 * x, -0.22, 0.30]); limp = sh + np.array([0.10 * x, -0.50, 0.10]); end = np.array([sh[0] + (0.34 if x > 0 else 0.20) * x, 0.05, sh[2] + (0.30 if x > 0 else -0.34)]); w1, w2, w3 = k((0, 0), (0.14, 1), (1, 1)), k((0, 0), (0.16, 0), (0.46, 1), (1, 1)), k((0, 0), (0.56, 0), (0.84, 1, 1.4), (1, 1)); f = st + (air - st) * w1; f = f + (limp - f) * w2; f = f + (end - f) * w3; f[1] = max(f[1], 0.05)
            P.limb(f'{B}{S} UpperArm', f'{B}{S} Forearm', f'{B}{S} Hand', f, (x, 0.3, -0.5 if x > 0 else 0.4)); g.fist(P, S, 0.35)
        P.turn(B + 'Head', rot([0, 1, 0], 0.55 * q) @ rot([1, 0, 0], k((0, 0), (0.12, -0.25), (0.45, 0.35), (0.84, -0.30), (1, -0.18)))); return (P, *s.drops(u, 1, (0.0, 0.45)))


def people(names):
    from mocap import Take
    Builder.fall = Take(f'{FALLS}/90_18.bvh', 0.50, 2.05, fade=0.001)
    clips = {k: Clip(f) for k, f in (('idle', 'm_idle_neutral_01'), ('walk', 'm_walk_neutral_01'), ('run', 'm_run_neutral_01'))}
    for name in names:
        g = Person(load(f"{SRC}/{name}/{name}.fbx")); b = Builder(g, clips); old = not name.startswith(('Military', 'Business', 'Male_Adult_03'))
        if old: b.moves(1, '1'); b.loop('Slash', 1.2, b.slash, 0.48, fps=24); b.loop('Stab', 1.0, b.stab, 0.55, fps=24); b.loop('Throw', 1.6, b.throw, 0.56, fps=24); b.moves(3, 'B'); b.loop('Bow', 2.4, b.shootbow, 0.61); b.loop('RideLance', 1.0, b.ridelance, 0.5); b.loop('RideBow', 2.4, b.ridebow, 0.61)
        b.moves(2, '2'); b.loop('Thrust', 1.2, b.thrust, 0.52, fps=24); b.moves(4, 'G'); b.loop('Fire', 1.2, b.fire, 0.5); b.loop('Kneel', 1.2, b.kneel, 0.5)
        if not name.startswith('Military'): b.loop('Ram', 3.0, b.ram)
        b.loop('Crew', 3.0, b.crew); b.loop('Cheer', 1.4, b.cheer, fps=24); b.loop('Ride', 1.0, b.ride); b.loop('RideSlash', 1.2, b.rideslash, 0.52, fps=24); b.loop('RideGun', 1.4, b.ridegun, 0.5)
        b.loop('DieBack', 1.4, b.dieback, once=True, fps=24); b.loop('DieFront', 1.7, b.diefront, once=True, fps=22)
        write(name, g, b.meta, np.array(b.pal), np.array(b.trk))

def write(name, g, meta, pal, trk):
    os.makedirs(OUT, exist_ok=True); j = json.dumps(dict(name=name, bones=len(g.bones), frames=len(pal), clips=meta)).encode(); j += b' ' * (-(8 + len(j)) % 16)
    with open(f"{OUT}/{name}.wsa", 'wb') as f: f.write(b'WSA1' + np.uint32(len(j)).tobytes() + j + pal.astype('<f4').tobytes() + trk.astype('<f4').tobytes())
    print('OK', name, len(pal), 'frames', [(m['name'], m['frames'], round(m['stride'], 2)) for m in meta], flush=True)


# ------------------------------------------------------------------ horses
H = 'horse '
class Horse(Rig):
    def pose(s): return Pose(s, [s.R0[i] if p < 0 else s.R0[p].T @ s.R0[i] for i, p in enumerate(s.par)], s.p0[0])
    def step(s, u, gait):
        """One stride at phase u. Legs are solved from hoof paths; the back, neck and tail follow."""
        P = s.pose(); T = 2 * math.pi
        if gait == 'gallop': ph = dict(LH=0.0, RH=0.10, LF=0.42, RF=0.55); duty, reach, lift, bob, pit = 0.30, 0.62, 0.34, 0.07, 0.085
        elif gait == 'walk': ph = dict(LH=0.0, LF=0.25, RH=0.5, RF=0.75); duty, reach, lift, bob, pit = 0.62, 0.34, 0.13, 0.015, 0.012
        else: ph = dict(LH=0, RH=0, LF=0, RF=0); duty, reach, lift, bob, pit = 1, 0, 0, 0.004, 0
        P.move([0, bob * math.sin(T * (u + 0.12)) - (0.05 if gait == 'gallop' else 0), 0]); P.turn(H + 'Pelvis', rot([1, 0, 0], pit * math.sin(T * (u + 0.30))))
        for S in 'LR':
            for k, (a, b, c, d, e) in (('F', ('UpperArm', 'Forearm', 'Hand', 'Finger0', 'Finger01')), ('H', ('Thigh', 'Calf', 'Foot', 'Toe0', 'Toe01'))):
                names = [f'{H}{S} {q}' for q in (a, b, c, d, e)]; rest = [s.p0[s.ix[q]] for q in names]; q = (u - ph[S + k]) % 1
                if q < duty: z = reach * (0.5 - q / duty) if gait != 'stand' else 0; y = 0; fold = 0.0
                else: w = (q - duty) / (1 - duty); z = reach * (-0.5 + sm(0, 1, w)); y = lift * math.sin(math.pi * w) ** 0.8; fold = math.sin(math.pi * min(1, w * 1.25)) if w < 0.8 else 0.0
                f = 1.0 if gait == 'gallop' else 0.55
                # Fetlock follows the path; the knee or hock folds as the hoof comes through.
                goal = rest[3] + np.array([0, y, z + (0.06 if k == 'F' else -0.05) * (gait == 'gallop')]); pole = np.array([0, 0.1, 1 if k == 'F' else -1])
                canon = rest[3] - rest[2]; tilt = rot([1, 0, 0], (1.25 if k == 'F' else 0.70) * fold * f + z * (0.55 if q < duty else 0.2)); knee = goal - tilt @ canon
                P.limb(names[0], names[1], names[2], knee, [0, 0, -1] if k == 'F' else [0, 0, 1]); P.aim(names[2], names[3], goal - P.at(names[2])); P.orient(names[3], rot([1, 0, 0], 1.1 * fold * f - 0.3 * (q < duty) * (z / max(reach, 0.01))) @ s.R0[s.ix[names[3]]])
        n = {'gallop': 0.16, 'walk': 0.05, 'stand': 0.015}[gait]; sw = math.sin(T * (u + 0.55)); P.turn(H + 'Neck1', rot([1, 0, 0], (0.42 if gait == 'gallop' else 0.10) + n * sw)); P.turn(H + 'Head', rot([1, 0, 0], (-0.36 if gait == 'gallop' else -0.05) - n * 0.7 * sw))
        up = {'gallop': -0.10, 'walk': -0.55, 'stand': -0.85}[gait]
        for i, q in enumerate(('Tail', 'Tail1', 'Tail2')): P.turn(H + q, rot([1, 0, 0], (up if i == 0 else -0.24 if gait == 'gallop' else -0.32) + 0.10 * math.sin(T * (u - 0.15 * i))) @ rot([0, 1, 0], 0.08 * math.sin(T * u + i)))
        return P
    def fall(s, u):
        t = u; P = s.step(0.25, 'gallop' if False else 'stand'); a = float(key(t, (0, 0), (0.25, 0.15), (0.8, 1.50), (1, 1.46))); y = float(key(t, (0, 0), (0.3, -0.25), (0.8, -0.92), (1, -0.93))); P.move([0, y, 0.3 * t]); P.turn(H + 'Pelvis', rot([0, 0, 1], a)); 
        for S in 'LR': P.turn(f'{H}{S} UpperArm', rot([0, 1, 0], 0.5 * t)); P.turn(f'{H}{S} Forearm', rot([0, 1, 0], -0.8 * t)); P.turn(f'{H}{S} Thigh', rot([0, 1, 0], -0.4 * t))
        P.turn(H + 'Neck1', rot([0, 0, 1], 0.12 * t)); return P

def horses(names):
    for name in names:
        g = Horse(load(f"{SRC}/{name}/{name}.fbx")); meta, pal, trk, n = [], [], [], 0
        for c, fr, sec, stride in (('Stand', 30, 2.0, 0), ('Walk', 18, 1.1, 0.34 / 0.62 * 2.0), ('Run', 12, 0.62, 0.62 / 0.30 * 1.75), ('Die', 21, 1.4, 0)):
            for i in range(fr):
                P = g.fall(i / (fr - 1)) if c == 'Die' else g.step(i / fr, {'Stand': 'stand', 'Walk': 'walk', 'Run': 'gallop'}[c]); pal.append(P.palette()); k = np.zeros((5, 3, 4), '<f4')
                i1 = g.ix[H + 'Spine1']; D = P.delta(H + 'Spine1'); k[0, :, :3] = D; k[0, :, 3] = P.p[i1] + D @ (np.array([0, 1.47, -0.02]) - g.p0[i1])     # the saddle
                k[2] = P.mount(H + 'Head'); k[3] = P.mount(H + 'Spine2'); k[4] = P.mount(H + 'Pelvis'); trk.append(k)
            meta.append(dict(name=c, start=n, frames=fr, seconds=sec, stride=stride, hit=0.0)); n += fr
        write(name, g, meta, np.array(pal), np.array(trk))


# ------------------------------------------------------------------ meshes and textures
def mesh(name):
    folder = f"{SRC}/{name}"; arm = load(f"{folder}/{name}.fbx"); g = Rig(arm); ob = max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices)); horse = name.startswith('Horse')
    tex = {os.path.basename(f).split('_', 1)[1]: f for f in glob.glob(f"{folder}/*.tga")}
    def pick(k): return next((Image.open(f).convert('RGB') for q, f in sorted(tex.items()) if k in q), None)
    verts, index, lods = [], [], []; helmet = pick('helmet_color') is not None
    for ratio in (1.0, 0.36 if not horse else 0.45, 0.10 if not horse else 0.16):
        for m in list(ob.modifiers): ob.modifiers.remove(m)
        if ratio < 1: m = ob.modifiers.new('d', 'DECIMATE'); m.ratio = ratio; m.use_collapse_triangulate = True
        dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg); me.calc_loop_triangles(); uv = me.uv_layers[0].data
        M = np.array(ob.matrix_world); N = np.linalg.inv(M[:3, :3]).T; names = [m.name for m in me.materials]; groups = {q.index: g.ix.get(q.name) for q in ob.vertex_groups}; eye = {g.ix.get(B + 'REye'), g.ix.get(B + 'LEye')}
        cache, parts = {}, {0: [], 1: [], 2: []}
        for tri in me.loop_triangles:
            nm = names[tri.material_index]; uvs = [uv[l].uv.copy() for l in tri.loops]
            if 'knife' in nm or 'pistol' in nm: continue
            k = 0 if horse or 'body' in nm else 1 if 'head' in nm else 2
            if horse and 'reins' in nm: uvs = [type(q)((0.985, 0.02)) for q in uvs]
            c = np.mean([(q.x, 1 - q.y) for q in uvs], 0)
            if k == 1 and not helmet and c[1] > 0.60 and c[0] > 0.27: continue                        # the peaked cap, so any headgear fits
            if k == 2: uvs = [type(q)((q.x * 0.5 + (0.5 if 'equip' in nm else 0), q.y)) for q in uvs]    # helmet left, equipment right
            for li, nn, q in zip(tri.loops, tri.split_normals, uvs):
                vi = me.loops[li].vertex_index; w = sorted(((x.weight, groups[x.group]) for x in me.vertices[vi].groups if groups.get(x.group) is not None), reverse=True)[:4]; t = sum(x[0] for x in w) or 1; w = [(a / t, b) for a, b in w] + [(0, 0)] * (4 - len(w))
                kk = (vi, k, round(q.x, 5), round(q.y, 5), round(nn[0], 2), round(nn[1], 2), round(nn[2], 2))
                if kk not in cache:
                    p = C3 @ (M @ np.array([*me.vertices[vi].co, 1]))[:3]; o = unit(C3 @ (N @ np.array(nn))); cache[kk] = len(verts)
                    verts.append((*p, *o, q.x, 1 - q.y, [x[1] for x in w], [x[0] for x in w], 3 if (k == 1 and w[0][1] in eye and w[0][0] > 0.6) else k))
                parts[k].append(cache[kk])
        e = []
        for k in (0, 1, 2): e.append([sum(map(len, index)), len(parts[k])]); index.append(parts[k])
        lods.append(e)
    vb = np.zeros(len(verts), dtype=[('p', '<f4', 3), ('n', '<f4', 3), ('uv', '<f4', 2), ('j', 'u1', 4), ('w', 'u1', 4), ('m', '<u4')])
    for i, v in enumerate(verts): w = np.round(np.array(v[9]) * 255).astype(int); w[0] += 255 - w.sum(); vb[i] = (v[0:3], v[3:6], v[6:8], v[8], np.clip(w, 0, 255), v[10])
    os.makedirs(OUT, exist_ok=True)
    def save(im, kind, size, q=90): im.resize((size, size), Image.LANCZOS).save(f"{OUT}/{name}_{kind}.jpg", quality=q, subsampling=0)
    lin = lambda c: [float(((x + .055) / 1.055) ** 2.4 if x > .04 else x / 12.92) for x in c]
    if horse:
        c = next(Image.open(f).convert('RGB') for q, f in sorted(tex.items()) if 'color' in q and 'reins' not in q); a = np.asarray(c, float).copy(); a[int(a.shape[0] * 0.97):, int(a.shape[1] * 0.97):] = 14; save(Image.fromarray(a.astype('u1')), 'body', 1024)
        h = np.asarray(next(Image.open(f).convert('L') for q, f in sorted(tex.items()) if 'bump' in q and 'reins' not in q).resize((1024, 1024), Image.LANCZOS), float) / 255; gy, gx = np.gradient(h); n = np.stack([0.5 - gx * 3, 0.5 + gy * 3, np.zeros_like(h)], -1); save(Image.fromarray((np.clip(n, 0, 1) * 255).astype('u1')), 'bodyn', 1024, 92)
        flat = Image.new('RGB', (8, 8), (128, 128, 255)); Image.new('RGB', (8, 8)).save(f"{OUT}/{name}_head.jpg"); flat.save(f"{OUT}/{name}_headn.jpg"); skin = ref = [0.2, 0.1, 0.06]
    else:
        body, head = pick('body_color'), pick('head_color'); b = np.asarray(body, float).copy(); n = b.shape[0]
        # Sleeve badges are painted over with the cloth beside them: these soldiers serve any nation.
        for x0, x1, y0, y1 in BADGES.get(name, []): w = int((x1 - x0) * n); X, Y0, Y1 = int(x0 * n), int(y0 * n), int(y1 * n); src = X + w if X + 2 * w < n * 0.24 or n * 0.5 < X < n * 0.86 else X - w; b[Y0:Y1, X:X + w] = b[Y0:Y1, src:src + w][:, ::-1]
        body = Image.fromarray(b.astype('u1')); hands = np.zeros((1024, 1024), bool); from PIL import ImageDraw, ImageFilter; im = Image.new('L', (1024, 1024)); d = ImageDraw.Draw(im); bare = {i for q, i in g.ix.items() if 'Hand' in q or 'Finger' in q}
        st, ln = lods[0][0]
        for a in range(0, ln, 3):
            t = [verts[index[0][a + k]] for k in range(3)]
            if all(v[8][0] in bare for v in t): d.polygon([(v[6] * 1024, v[7] * 1024) for v in t], fill=255)
        hands = np.asarray(im) > 0; bb = np.asarray(body.resize((1024, 1024), Image.LANCZOS), float) / 255; warm = np.clip((bb[..., 0] - bb[..., 2] - 0.06) / 0.10, 0, 1); mask = Image.fromarray((warm * hands * 255).astype('u1')).filter(ImageFilter.GaussianBlur(1))
        face = np.array([[v[6], v[7]] for v in verts if v[10] == 1 and v[8][0] in (g.ix[B + 'RCheek'], g.ix[B + 'LCheek'], g.ix[B + 'MNose'])]); hh = np.asarray(head.resize((512, 512)), float) / 255; skin = np.median(hh[np.clip((face[:, 1] % 1 * 511).astype(int), 0, 511), np.clip((face[:, 0] % 1 * 511).astype(int), 0, 511)], 0); ref = skin
        save(body, 'body', 2048); save(head, 'head', 1024); r, gg, _ = pick('body_normal').resize((1024, 1024), Image.LANCZOS).split(); save(Image.merge('RGB', (r, gg, mask)), 'bodyn', 1024, 92); save(pick('head_normal'), 'headn', 1024, 92)
        if helmet: at = Image.new('RGBA', (1024, 1024)); at.paste(pick('helmet_color').resize((512, 1024), Image.LANCZOS), (0, 0)); at.paste(pick('equipment_color').resize((512, 1024), Image.LANCZOS), (512, 0)); at.putalpha(255); at.save(f"{OUT}/{name}_hair.png", optimize=True)
    ind = np.array([i for l in index for i in l], '<u4'); rest = np.zeros((1, len(g.bones), 3, 4), '<f4'); rest[0, :, 0, 0] = rest[0, :, 1, 1] = rest[0, :, 2, 2] = 1
    P = vb['p']; hd = dict(name=name, female=False, height=float(P[:, 1].max() - P[:, 1].min()), bones=len(g.bones), fps=FPS, vertices=len(vb), indices=len(ind), lods=lods, clips=[dict(name='Idle', start=0, frames=1, seconds=1.0, stride=0.0)], frames=1, skin=lin(skin), bodySkin=lin(ref), hasHair=helmet and not horse, headBone=g.ix.get(B + 'Head', 0))
    j = json.dumps(hd).encode(); j += b' ' * (-(8 + len(j)) % 16)
    with open(f"{OUT}/{name}.wsp", 'wb') as f: f.write(b'WSP1' + np.uint32(len(j)).tobytes() + j + vb.tobytes() + ind.tobytes() + rest.tobytes())
    lum = np.asarray(Image.open(f"{OUT}/{name}_body.jpg").resize((256, 256)), float) / 255; print('OK', name, len(vb), [sum(p[1] for p in l) // 3 for l in lods], 'skin', [round(x, 3) for x in lin(skin)], 'cloth', round(float(np.mean((lum[lum.sum(-1) > 0.15]) ** 2.2)), 3), flush=True)

# Left sleeve (flag and name) and right sleeve (unit), as x0, x1, y0, y1 of the body texture.
BADGES = {f'Military_Male_0{k}': [(0.128, 0.206, 0.505, 0.638), (0.797, 0.870, 0.505, 0.638)] for k in range(1, 7)}

if MODE == 'mesh':
    for n in NAMES: mesh(n)
else:
    people([n for n in NAMES if not n.startswith('Horse')]) if any(not n.startswith('Horse') for n in NAMES) else None
    horses([n for n in NAMES if n.startswith('Horse')])
