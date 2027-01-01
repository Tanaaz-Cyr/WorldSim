"""Turns a recorded dance (CMU Graphics Lab Motion Capture Database, free for any use) into poses for CityRites.swift.

  python build_dance.py <out file> <cmu bvh dir>

"DNC1", u32 frames, f32 seconds, then 96 floats a frame for somebody 1.75 m tall facing +z: shift of the hips (3);
turns of hips, waist, chest, neck and head (5 x 9, by rows); wrists (left, right), ways of fingers, of thumbs and of
elbows (4 x 6); ankles (6); turns of the feet (2 x 9).
"""
import sys, math, numpy as np
from mocap import Take, pure
unit = lambda v: v / max(np.linalg.norm(v), 1e-9); OUT, CMU = sys.argv[1:3]; K, N, SLOW = 0.823 / 0.81, 74, 1.18
T = Take(f'{CMU}/93_05.bvh', 0.28, 4.45, fade=0.28); T0, D = 0.28, 4.17; rows = []
for i in range(N):
    P, R, hip = T.at(T0 + D * i / N); lift = np.array([0, 0.10, 0]); r = [(hip * K + lift) - [0, 0.923, 0]]
    r += [R[b].ravel() for b in ('Hips', 'Spine', 'Spine1', 'Neck1', 'Head')]; W = lambda s, b: P[s + b] * K + lift; S = (('Left', 1), ('Right', -1))
    r += [W(s, 'Hand') for s, x in S] + [R[s + 'Hand'] @ np.array([x, 0, 0]) for s, x in S] + [R[s + 'Hand'] @ np.array([0, 0, 1.]) for s, x in S]
    for s, x in S: a, b, c = (P[s + k] for k in ('Arm', 'ForeArm', 'Hand')); v = unit(c - a); q = (b - a) - v * ((b - a) @ v); r.append(unit(q + np.array([x * .3, -.5, -.3]) * 0.05))
    r += [P[s + 'Foot'] * [K, K, K] + lift for s, x in S]
    for s, x in S:
        t = P[s + 'ToeBase'] - P[s + 'Foot']; y = math.atan2(t[0], t[2]); up = math.atan2(-t[1], math.hypot(t[0], t[2])) - T.flat[s]; c, d = math.cos(y), math.sin(y); e, f = math.cos(up), math.sin(up); r.append((np.array([[c, 0, d], [0, 1, 0], [-d, 0, c]]) @ np.array([[1, 0, 0], [0, e, -f], [0, f, e]])).ravel())
    rows.append(np.concatenate(r))
A = np.array(rows, '<f4'); assert A.shape == (N, 96)
open(OUT, 'wb').write(b'DNC1' + np.uint32(N).tobytes() + np.float32(D * SLOW).tobytes() + A.tobytes()); print('OK', N, 'frames', 'hips', A[:, :3].min(0).round(2), A[:, :3].max(0).round(2), 'hands y', A[:, [49, 52]].min().round(2), A[:, [49, 52]].max().round(2), 'ankles y', A[:, [73, 76]].min().round(2), A[:, [73, 76]].max().round(2))
