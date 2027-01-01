"""Fits the MakeHuman body (CC0) to the skeletons WorldSim's people share, one man and one woman.

  python build_bodies.py <makehuman files> <People folder> <out.bin>

Needs `bpy` (4.2) and numpy. <makehuman files> holds base.obj, default.mhskel, default_weights.mhw, two young_lightskinned_*_diffuse.png skins and the *.target
files named below. The body keeps its own shape; its bones are turned and lengthened to lie on those of the scans,
so every motion of a scan moves it. Heads are left out (the scans keep theirs), and so is what clothes always cover:
there the surface is smoothed over.

bodies.bin: "WSB1", u32 JSON length, JSON {sex: [{verts, tris, v, i}]}, blobs. A vertex is 36 bytes: position (3 f32),
normal (4 i16), uv (2 f32), bones (4 u8), weights (4 u8).
"""
import sys, json, struct, math
import numpy as np

SRC, PEOPLE, OUT = sys.argv[1:4]


def obj(path):
    v, vt, faces, body = [], [], [], False
    for l in open(path):
        p = l.split()
        if not p: continue
        if p[0] == 'v': v.append([float(x) for x in p[1:4]])
        elif p[0] == 'vt': vt.append([float(x) for x in p[1:3]])
        elif p[0] == 'g': body = p[1] == 'body'
        elif p[0] == 'f' and body: faces.append([tuple(int(x) - 1 for x in q.split('/')[:2]) for q in p[1:]])
    return np.array(v), np.array(vt), faces


def target(name, n):
    d = np.zeros((n, 3))
    for l in open(f"{SRC}/{name}.target"):
        if l[0] == '#' or not l.strip(): continue
        a = l.split(); d[int(a[0])] = [float(x) for x in a[1:4]]
    return d


V0, UV, FACES = obj(f"{SRC}/base.obj"); N = len(V0)
SKEL = json.load(open(f"{SRC}/default.mhskel")); WEIGHTS = json.load(open(f"{SRC}/default_weights.mhw"))['weights']
MIX = {
    'male': {'muscle': 1.45, 'thin': 0.45, 'ideal': 0.75},
    'female': {'muscle': 0.18, 'thin': 0.30, 'ideal': 0.75},
}
SCAN = {'male': 'Male_Adult_02', 'female': 'Female_Adult_01'}


def shape(sex):
    m = MIX[sex]; v = V0.copy()
    for r in ('caucasian', 'african', 'asian'): v += target(f"{r}-{sex}-young", N) / 3
    for mu, a in (('average', 1 - m['muscle']), ('max', m['muscle'])):
        for we, b in (('average', 1 - m['thin']), ('min', m['thin'])):
            v += target(f"universal-{sex}-young-{mu}muscle-{we}weight", N) * a * b
            v += target(f"{sex}-young-{mu}muscle-{we}weight-idealproportions", N) * a * b * m['ideal']
    return v * 0.1


def bone_of(b):
    """The scans' bone that does the work of a MakeHuman bone."""
    s = {'L': 0, 'R': 1}.get(b[-1], 0) if b[-2:-1] == '.' else None; n = b.split('.')[0]
    if n in ('root', 'pelvis'): return 0
    if n in ('spine05', 'spine04'): return 1
    if n == 'spine03': return 2
    if n in ('spine02', 'spine01', 'breast'): return 3
    if n.startswith('neck'): return 4
    if s is None: return 5
    a, l = (34, 53)[s], (72, 76)[s]
    if n in ('clavicle', 'shoulder01'): return a
    if n.startswith('upperarm'): return a + 1
    if n.startswith('lowerarm'): return a + 2
    if n in ('wrist',) or n.startswith('metacarpal'): return a + 3
    if n.startswith('finger'): f, j = n[6:].split('-'); return a + 4 + (int(f) - 1) * 3 + int(j) - 1
    if n.startswith('upperleg'): return l
    if n.startswith('lowerleg'): return l + 1
    if n == 'foot': return l + 2
    if n.startswith('toe'): return l + 3
    return 5


def swing(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); c = a @ b; x = np.cross(a, b)
    K = np.array([[0, -x[2], x[1]], [x[2], 0, -x[0]], [-x[1], x[0], 0]]); return np.eye(3) + K + K @ K / (1 + c)


def turned(P, Q):
    """Rotation that lays the points P on Q."""
    U, _, W = np.linalg.svd((P - P.mean(0)).T @ (Q - Q.mean(0))); D = np.diag([1, 1, np.sign(np.linalg.det(W.T @ U.T))]); return W.T @ D @ U.T


def stretch(u, k, s):
    """Scales by s along u and by k across it."""
    u = u / np.linalg.norm(u); return k * np.eye(3) + (s - k) * np.outer(u, u)


def rest(sex):
    d = open(f"{PEOPLE}/{SCAN[sex]}.wsw", 'rb').read(); n = struct.unpack('<I', d[4:8])[0]; return np.array(json.loads(d[8:8 + n])['rest']).reshape(-1, 3)


def fit(sex):
    v = shape(sex); T = rest(sex)
    J = {k: v[i].mean(0) for k, i in SKEL['joints'].items()}; head = lambda b: J[b + '____head']; tail = lambda b: J[b + '____tail']
    W = np.zeros((N, 80))
    for b, l in WEIGHTS.items():
        for i, w in l: W[i, bone_of(b)] += w
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    # Where the scans' joints lie in the MakeHuman body.
    S = np.zeros((80, 3)); S[0] = (head('upperleg01.L') + head('upperleg01.R')) / 2
    for s, c in enumerate('LR'):
        a, l = (34, 53)[s], (72, 76)[s]
        S[a] = head('clavicle.' + c); S[a + 1] = head('upperarm01.' + c); S[a + 2] = head('lowerarm01.' + c); S[a + 3] = head('wrist.' + c)
        for f in range(5):
            for j in range(3): S[a + 4 + f * 3 + j] = head(f'finger{f + 1}-{j + 1}.{c}')
        S[l] = head('upperleg01.' + c); S[l + 1] = head('lowerleg01.' + c); S[l + 2] = head('foot.' + c); S[l + 3] = head('toe2-1.' + c)
    floor = v[[i for f in FACES for i, _ in f]][:, 1].min(); S[4] = head('neck01'); S[5] = head('head')
    hip = S[0]; up = lambda q: (T[4][1] - T[0][1]) / (S[4][1] - S[0][1])
    k = (T[4][1]) / (S[4][1] - floor); print(sex, 'scale', round(k, 3), 'trunk', round(up(0), 3), 'leg', round(T[0][1] / (S[0][1] - floor), 3))
    for b in (1, 2, 3):      # the trunk's joints lie at the same part of the way up
        t = (T[b][1] - T[0][1]) / (T[4][1] - T[0][1]); S[b] = S[0] + (S[4] - S[0]) * t; 
        near = [head(x) for x in ('spine05', 'spine04', 'spine03', 'spine02', 'spine01', 'neck01')]; ys = [q[1] for q in near]; S[b][2] = np.interp(S[b][1], ys, [q[2] for q in near])
    A = np.zeros((80, 3, 3)); A[:] = np.eye(3) * k; O = T.copy()
    # Trunk: lengthened straight up, moved with the spine, as wide as the hips and shoulders of the scan ask for.
    ky = up(0)
    wide = np.linalg.norm(T[35] - T[54]) / np.linalg.norm(S[35] - S[54]); print('  shoulders', round(wide, 3), 'hips', round(np.linalg.norm(T[72] - T[76]) / np.linalg.norm(S[72] - S[76]), 3))
    for b in (0, 1, 2, 3): A[b] = np.diag([k * 0.5 + wide * 0.5 if b else k, ky, k])
    A[4] = np.diag([k, k, k]); A[5] = np.eye(3) * k
    for s in range(2):
        a, l = (34, 53)[s], (72, 76)[s]
        u, t = S[a + 1] - S[a], T[a + 1] - T[a]; R = swing(u, t); A[a] = np.diag([wide, ky, k])
        O[a] = T[a + 1] - A[a] @ (S[a + 1] - S[a])      # the shoulder joint itself has to be met
        for b in (a + 1, a + 2): u, t = S[b + 1] - S[b], T[b + 1] - T[b]; A[b] = swing(u, t) @ stretch(u, k, np.linalg.norm(t) / np.linalg.norm(u))
        kn = [a + 3] + [a + 4 + f * 3 for f in range(1, 5)]; R = turned(S[kn], T[kn]); kh = np.linalg.norm(T[a + 10] - T[a + 3]) / np.linalg.norm(S[a + 10] - S[a + 3]); A[a + 3] = R * (kh * 0.5 + k * 0.5)
        if s == 0: print('  hand', round(kh, 3), 'arm', [round(float(np.linalg.norm(T[b + 1] - T[b]) / np.linalg.norm(S[b + 1] - S[b])), 3) for b in (a + 1, a + 2)])
        for f in range(5):
            up_ = R
            for j in range(3):
                b = a + 4 + f * 3 + j
                if j < 2: u, t = S[b + 1] - S[b], T[b + 1] - T[b]; sc = np.linalg.norm(t) / np.linalg.norm(u); up_ = swing(up_ @ u, t) @ up_; A[b] = up_ @ stretch(u, k, sc)
                else: A[b] = up_ * k
        for b in (l, l + 1): u, t = S[b + 1] - S[b], T[b + 1] - T[b]; A[b] = swing(u, t) @ stretch(u, k, np.linalg.norm(t) / np.linalg.norm(u))
        # Feet stay flat: turned about the upright only, their soles on the ground.
        u, t = S[l + 3] - S[l + 2], T[l + 3] - T[l + 2]; u0, t0 = np.array([u[0], 0, u[2]]), np.array([t[0], 0, t[2]]); R = swing(u0, t0); kf = np.linalg.norm(t0) / np.linalg.norm(u0); h = T[l + 2][1] / (S[l + 2][1] - floor)
        if s == 0: print('  foot', round(kf, 3), 'ankle height', round(h, 3), 'leg', [round(float(np.linalg.norm(T[b + 1] - T[b]) / np.linalg.norm(S[b + 1] - S[b])), 3) for b in (l, l + 1)])
        A[l + 2] = R @ np.diag([k, h, k * 0.4 + kf * 0.6]); A[l + 3] = A[l + 2]; O[l + 3] = T[l + 2] + A[l + 2] @ (S[l + 3] - S[l + 2])
    at = np.einsum('bij,nbj->nbi', A, v[:, None, :] - S[None]) + O[None]
    return np.einsum('nb,nbi->ni', W, at), W, T


def write(out, blobs):
    head, data, off = {}, [], 0
    for sex, l in blobs.items():
        head[sex] = []
        for vb, ib in l: head[sex].append({'verts': len(vb), 'tris': len(ib) // 3, 'v': off, 'i': off + vb.nbytes}); data += [vb.tobytes(), ib.tobytes()]; off += vb.nbytes + ib.nbytes
    j = json.dumps(head).encode(); j += b' ' * (-len(j) % 4)
    open(out, 'wb').write(b'WSB1' + struct.pack('<I', len(j)) + j + b''.join(data)); print(out, off // 1024, 'kB')


def adjacency(F, n):
    e = np.array([(a, b) for f in F for a, b in zip(f, f[1:] + f[:1])]); e = np.unique(np.sort(e, 1), axis=0); return e


def smooth(P, F, mask, times):
    """Irons out a part of the surface: every point to the middle of its neighbours, `mask` 0…1."""
    e = adjacency(F, len(P)); deg = np.bincount(e.ravel(), minlength=len(P)).clip(1)[:, None]
    for _ in range(times):
        s = np.zeros_like(P); np.add.at(s, e[:, 0], P[e[:, 1]]); np.add.at(s, e[:, 1], P[e[:, 0]]); P = P + (s / deg - P) * mask[:, None] * 0.6
    return P


def band(y, a, b, c, d):
    s = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1); return s(a, b, y) * (1 - s(c, d, y))


def make(sex):
    import bpy
    P, W, T = fit(sex); H = {'male': 1.80, 'female': 1.72}[sex]; F = [[i for i, _ in f] for f in FACES]; hands = W[:, 34:72].sum(1)
    trunk = (hands < 0.3) * 1.0
    P = smooth(P, F, band(P[:, 1], 0.40 * H, 0.44 * H, 0.53 * H, 0.56 * H) * trunk * (np.abs(P[:, 0]) < 0.10), 60)
    if sex == 'female': P = smooth(P, F, band(P[:, 1], 0.65 * H, 0.68 * H, 0.745 * H, 0.775 * H) * trunk * (P[:, 2] > 0), 45)
    for u in (35, 54):      # shoulders that fold softly when an arm is raised or brought across the chest
        near = np.clip((0.17 - np.linalg.norm(P - T[u], axis=1)) / 0.07, 0, 1); W = smooth(W, F, near, 10)
    W = W / W.sum(1, keepdims=True)
    P[:, 1] += 0.06 * W[:, 5]      # a longer neck, so that its own chin is well above the place where the scanned neck begins
    top = T[5][1] + 0.09; keep = [f for f in FACES if all(P[i][1] < top for i, _ in f)]      # a little more than is needed: the app trims it where the scanned neck begins
    keep = [f for f in keep if not all(0.78 < UV[t][0] < 0.90 and UV[t][1] < 0.16 for _, t in f)]      # not the mouth and the throat inside
    used = sorted({i for f in keep for i, _ in f}); new = {o: n for n, o in enumerate(used)}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new('b'); me.from_pydata([tuple(P[i]) for i in used], [], [[new[i] for i, _ in f] for f in keep]); uv = me.uv_layers.new(name='uv').data; n = 0
    for f in keep:
        for _, t in f: uv[n].uv = UV[t]; n += 1
    ob = bpy.data.objects.new('b', me); bpy.context.scene.collection.objects.link(ob)
    for b in range(80):
        w = W[used, b]
        if w.max() > 0.001:
            g = ob.vertex_groups.new(name=str(b))
            for i in np.nonzero(w > 0.001)[0]: g.add([int(i)], float(w[i]), 'REPLACE')
    out = []
    for kind, x in (('SUBSURF', 1), ('NONE', 1), ('DECIMATE', 0.22), ('DECIMATE', 0.07)):
        ob.modifiers.clear()
        if kind == 'SUBSURF': m = ob.modifiers.new('m', kind); m.levels = x; m.render_levels = x
        if kind == 'DECIMATE': m = ob.modifiers.new('m', kind); m.ratio = x; m.use_collapse_triangulate = True
        e = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); q = bpy.data.meshes.new_from_object(e, preserve_all_data_layers=True, depsgraph=bpy.context.evaluated_depsgraph_get()); q.calc_loop_triangles()
        names = [int(g.name) for g in ob.vertex_groups]; nrm = [v.normal for v in q.vertices]; U = q.uv_layers[0].data; seen, vs, ix = {}, [], []
        for t in q.loop_triangles:
            for li in t.loops:
                vi = q.loops[li].vertex_index; u = U[li].uv; key = (vi, round(u.x, 5), round(u.y, 5))
                if key not in seen:
                    v = q.vertices[vi]; w = sorted(((g.weight, names[g.group]) for g in v.groups), reverse=True)[:4]; s = sum(a for a, _ in w) or 1
                    z = [int(round(a / s * 255)) for a, _ in w]; z += [0] * (4 - len(z)); z[0] += 255 - sum(z); b = [b for _, b in w] + [0] * (4 - len(w))
                    seen[key] = len(vs); vs.append((tuple(v.co), tuple(int(round(c * 32767)) for c in nrm[vi]) + (0,), (u.x, 1 - u.y), b, z))
                ix.append(seen[key])
        vb = np.array([tuple(x) for x in vs], dtype=[('p', '<f4', 3), ('n', '<i2', 4), ('uv', '<f4', 2), ('j', 'u1', 4), ('w', 'u1', 4)]); out.append((vb, np.array(ix, '<u4'))); print('  ', sex, kind, len(vb), 'points', len(ix) // 3, 'triangles')
    return out


blobs = {s: make(s) for s in ('male', 'female')}
write(OUT, blobs)


def skins(folder):
    """What sets skin apart from one plain colour (knuckles, nails, elbows, knees, veins), as a factor: 255 * sqrt(factor / 2)."""
    from PIL import Image, ImageDraw, ImageFilter
    for sex in blobs:
        im = Image.open(f"{SRC}/young_lightskinned_{sex}_diffuse.png").convert('RGB').resize((2048, 2048), Image.LANCZOS); a = np.asarray(im).astype(float) / 255; a = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
        P, W, T = fit(sex); H = {'male': 1.80, 'female': 1.72}[sex]; arm = W[:, 34:72].sum(1) > 0.3; y = P[:, 1]
        bare = Image.new('L', (2048, 2048), 0); d = ImageDraw.Draw(bare); every = bare.copy(); e = ImageDraw.Draw(every)
        for f in FACES:
            i = [q for q, _ in f]; e.polygon([(UV[t][0] * 2048, (1 - UV[t][1]) * 2048) for _, t in f], fill=255, outline=255)
            if any(y[q] > T[4][1] + 0.01 and abs(P[q, 0]) < 0.12 for q in i): continue
            hidden = all(not arm[q] and (0.44 * H < y[q] < 0.60 * H or sex == 'female' and 0.62 * H < y[q] < 0.80 * H) for q in i)
            if not hidden: d.polygon([(UV[t][0] * 2048, (1 - UV[t][1]) * 2048) for _, t in f], fill=255, outline=255)
        m = np.asarray(bare) > 0; ref = np.median(a[m], axis=0); rel = a / ref
        blur = lambda q: np.asarray(q.filter(ImageFilter.GaussianBlur(5))).astype(float)
        soft = np.clip(blur(bare) / np.maximum(blur(every), 1), 0, 1)[..., None] * m[..., None]; rel = 1 + (rel - 1) * soft
        # Outside the islands the nearest skin runs on, so that no seam shows, near or far.
        known = np.asarray(every.filter(ImageFilter.MinFilter(3))) > 0; rel[~known] = 0
        for _ in range(40):
            k = known.astype(float); s = sum(np.roll(rel * k[..., None], v, x) for x in (0, 1) for v in (-1, 1)); c = sum(np.roll(k, v, x) for x in (0, 1) for v in (-1, 1)); new = ~known & (c > 0); rel[new] = s[new] / c[new][:, None]; known |= new
        rel[~known] = 1
        Image.fromarray((np.sqrt(np.clip(rel, 0, 2) / 2) * 255).round().astype(np.uint8)).save(f"{folder}/skin_{sex}.jpg", quality=90); print(sex, 'skin', ref.round(3))


skins(OUT.rsplit('/', 1)[0])
