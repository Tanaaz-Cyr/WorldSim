"""Converts Microsoft Rocketbox avatars (MIT) into WorldSim's compact people files.

  python build_people.py <rocketbox dir> <out dir> <avatar> [<avatar> ...]

Needs `bpy` (4.2), numpy and pillow. Each .wsp holds: "WSP1", u32 JSON length,
JSON header, then the raw blobs the header points at.
"""
import sys, os, json, math, glob
import numpy as np
import bpy
from mathutils import Matrix, Quaternion, Vector
from PIL import Image

SRC, OUT = sys.argv[1], sys.argv[2]
AVATARS = sys.argv[3:]
FPS = 15.0
CLIPS = [("Walk", "walk_neutral_01", 0), ("Stroll", "walk_stroll_01", 0), ("Idle", "idle_neutral_01", 90),
         ("Look", "idle_look_around_01", 90), ("Talk", "gestic_talk_neutral_01", 120), ("Sit", "sit_chair_idle_neutral_01", 60)]
PLAY = [("Run", "run_slow_01", 0), ("Cheer", "cheer_01", 75)]      # children only
# Blender (Z up, facing -Y) -> WorldSim (Y up, facing +Z)
C = np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, -1, 0, 0], [0, 0, 0, 1]], float)
Ci = np.linalg.inv(C)


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path)
    arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
    for b in arm.data.bones:      # the children's skeleton is the adults' under another name
        if b.name.startswith('Bip02 '): b.name = 'Bip01 ' + b.name[6:]
    return arm


def clip_data(path, limit):
    """Per frame: root world matrix, and every bone's rotation relative to its parent."""
    arm = load(path)
    act = arm.animation_data.action
    f0, f1 = act.frame_range
    rate = bpy.context.scene.render.fps
    n = max(2, int(round((f1 - f0) / rate * FPS)))
    if limit: n = min(n, limit)
    frames = []
    for i in range(n + 1):
        t = f0 + i * rate / FPS if limit else f0 + (f1 - f0) * i / n
        t = min(t, f1)
        bpy.context.scene.frame_set(int(t), subframe=t - int(t))
        fr = {}
        for pb in arm.pose.bones:
            m = pb.matrix if pb.parent is None else pb.parent.matrix.inverted() @ pb.matrix
            fr[pb.name] = (m.to_quaternion(), m.to_translation())
        frames.append((arm.matrix_world.copy(), fr))
    seconds = (f1 - f0) / rate if not limit else n / FPS
    return frames, n, seconds


def build(name, clips):
    folder = f"{SRC}/{name}"
    arm = load(f"{folder}/{name}.fbx")
    mesh_ob = max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))
    bones = list(arm.data.bones)
    index = {b.name: i for i, b in enumerate(bones)}
    obj_rest = arm.matrix_world.copy()
    rest = {b.name: b.matrix_local.copy() for b in bones}
    inv_rest = [np.array((obj_rest @ rest[b.name]).inverted()) for b in bones]
    rest_local_t = {b.name: ((b.parent.matrix_local.inverted() @ b.matrix_local) if b.parent else b.matrix_local).to_translation() for b in bones}

    # ---- mesh, in three levels of detail ----
    verts, index_lists, lods = [], [], []
    for ratio in (1.0, 0.36, 0.10):
        ob = mesh_ob
        for m in [m for m in ob.modifiers]: ob.modifiers.remove(m)
        if ratio < 1:
            m = ob.modifiers.new('d', 'DECIMATE'); m.ratio = ratio; m.use_collapse_triangulate = True
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.calc_loop_triangles()
        uv = me.uv_layers[0].data
        M = np.array(ob.matrix_world); N = np.linalg.inv(M[:3, :3]).T
        mats = [m.name for m in me.materials]
        kind = [0 if 'body' in m else 1 if 'head' in m else 2 for m in mats]
        groups = {g.index: index.get(g.name) for g in ob.vertex_groups}
        eye = {index.get('Bip01 REye'), index.get('Bip01 LEye')}
        skin = []
        for v in me.vertices:
            w = sorted(((g.weight, groups[g.group]) for g in v.groups if groups.get(g.group) is not None), reverse=True)[:4]
            s = sum(x[0] for x in w) or 1
            w = [(a / s, b) for a, b in w] + [(0, 0)] * (4 - len(w))
            skin.append(w)
        cache, parts = {}, {0: [], 1: [], 2: []}
        for tri in me.loop_triangles:
            k = kind[tri.material_index]
            for li, nn in zip(tri.loops, tri.split_normals):
                vi = me.loops[li].vertex_index
                u = uv[li].uv
                key = (vi, k, round(u.x, 5), round(u.y, 5), round(nn[0], 2), round(nn[1], 2), round(nn[2], 2))
                if key not in cache:
                    p = C[:3, :3] @ (M @ np.array([*me.vertices[vi].co, 1]))[:3]
                    q = C[:3, :3] @ (N @ np.array(nn)); q /= np.linalg.norm(q) or 1
                    w = skin[vi]
                    flag = 3 if (k == 1 and w[0][1] in eye and w[0][0] > 0.6) else k
                    cache[key] = len(verts)
                    verts.append((*p, *q, u.x, 1 - u.y, [x[1] for x in w], [x[0] for x in w], flag))
                parts[k].append(cache[key])
        entry = []
        for k in (0, 1, 2):
            entry.append([sum(len(x) for x in index_lists), len(parts[k])]); index_lists.append(parts[k])
        lods.append(entry)
    vb = np.zeros(len(verts), dtype=[('p', '<f4', 3), ('n', '<f4', 3), ('uv', '<f4', 2), ('j', 'u1', 4), ('w', 'u1', 4), ('m', '<u4')])
    for i, v in enumerate(verts):
        w = np.round(np.array(v[9]) * 255).astype(int); w[0] += 255 - w.sum()
        vb[i] = (v[0:3], v[3:6], v[6:8], v[8], np.clip(w, 0, 255), v[10])
    P = vb['p'].astype(float); H = np.c_[P, np.ones(len(P))]
    height = P[:, 1].max() - P[:, 1].min()

    # ---- animation: clip rotations on this person's own proportions ----
    gender = 'f' if 'Female' in name else 'm'
    pelvis = rest_local_t['Bip01 Pelvis']
    leg = sum(rest_local_t[f'Bip01 L {b}'].length for b in ('Calf', 'Foot'))
    order = bones
    palettes, meta = [], []
    total = 0
    for cname, _, limit in CLIPS + (PLAY if 'Child' in name else []):
        frames, n, seconds = clips[(gender, cname)]
        ref_leg = clips[(gender, '_leg')]
        sc = leg / ref_leg
        p0, p1 = frames[0][0].to_translation(), frames[-1][0].to_translation()
        drift = (p1 - p0) if not limit else Vector((0, 0, 0))
        drift.z = 0
        heading = math.atan2(-drift.x, drift.y) - math.pi if drift.length > 0.2 else None
        out = np.zeros((n, len(bones), 3, 4), '<f4')
        blend = min(10, n // 3) if limit else 0
        for i in range(n):
            root, fr = frames[i]
            t = root.to_translation() - p0 - drift * (i / n)
            quat = root.to_quaternion()
            R0 = Matrix.Rotation(-heading, 4, 'Z') if heading is not None else Matrix.Identity(4)
            a = 0.0
            if blend and i >= n - blend: a = (i - (n - blend) + 1) / (blend + 1)
            t = Vector((t.x * sc, t.y * sc, root.to_translation().z * sc))
            if a:
                r2 = frames[0][0]
                quat = quat.slerp(r2.to_quaternion(), a)
                t = t.lerp(Vector((0, 0, r2.to_translation().z * sc)), a)
            rootM = R0 @ Matrix.Translation(t) @ quat.to_matrix().to_4x4() @ Matrix.Scale(obj_rest.to_scale().x, 4)
            G = {}
            for bi, b in enumerate(order):
                q = fr[b.name][0] if b.name in fr else Quaternion()
                if a and b.name in frames[0][1]:
                    q = q.slerp(frames[0][1][b.name][0], a)
                tr = rest_local_t[b.name] if b.parent else pelvis
                L = Matrix.Translation(tr) @ q.to_matrix().to_4x4()
                G[b.name] = (G[b.parent.name] @ L) if b.parent else L
                S = C @ np.array(rootM @ G[b.name]) @ inv_rest[bi] @ Ci
                out[i, bi] = S[:3]
        # Rest the soles on the ground.
        lo = []
        full = vb[:lods[0][2][0] + 1] if False else vb
        for i in range(0, n, max(1, n // 12)):
            T = out[i][full['j']]                      # verts x 4 x 3 x 4
            y = np.einsum('vkj,vj->vk', T[:, :, 1, :], H)
            lo.append((y * (full['w'] / 255.0)).sum(1).min())
        out[:, :, 1, 3] -= np.median(lo) if limit else min(lo)
        meta.append(dict(name=cname, start=total, frames=n, seconds=seconds, stride=drift.length * sc))
        total += n
        palettes.append(out)
    pal = np.concatenate(palettes)

    # ---- textures ----
    def tex(kind):
        f = sorted(glob.glob(f"{folder}/*_{kind}.tga"))
        return Image.open(f[0]) if f else None
    os.makedirs(OUT, exist_ok=True)
    body, head = tex('body_color').convert('RGB'), tex('head_color').convert('RGB')
    # Skin reference from the face; body texels of similar colour near the hands are skin.
    h = np.asarray(head.resize((512, 512)), float) / 255
    full0 = [v for v in verts[:]]
    face = np.array([[v[6], v[7]] for v in full0 if v[10] == 1 and v[8][0] in (index['Bip01 RCheek'], index['Bip01 LCheek'], index['Bip01 MNose'])])
    smp = h[np.clip((face[:, 1] % 1 * 511).astype(int), 0, 511), np.clip((face[:, 0] % 1 * 511).astype(int), 0, 511)]
    skin = np.median(smp, 0)
    b = np.asarray(body.resize((1024, 1024), Image.LANCZOS), float) / 255
    bare = {i for nme, i in index.items() if any(k in nme for k in ('Hand', 'Finger'))}
    limb = bare | {i for nme, i in index.items() if any(k in nme for k in ('Forearm', 'UpperArm', 'Calf', 'Toe', 'Foot', 'Neck', 'Spine2', 'Thigh', 'Clavicle'))}
    from PIL import ImageDraw
    def raster(sel):
        im = Image.new('L', (1024, 1024)); d = ImageDraw.Draw(im)
        st, ln = lods[0][0]
        idx = index_lists[0]
        for a in range(0, ln, 3):
            t = [verts[idx[a + k]] for k in range(3)]
            if all(v[8][0] in sel for v in t):
                d.polygon([(v[6] * 1024, v[7] * 1024) for v in t], fill=255, outline=255)
        return np.asarray(im) > 0
    hands = raster(bare)
    ref = np.median(b[hands], 0) if hands.any() else skin
    def chroma(c): return c / (c.sum(-1, keepdims=True) + 1e-4)
    d1 = np.linalg.norm(chroma(b) - chroma(ref), axis=-1) * 4 + np.abs(b.mean(-1) - ref.mean()) * 0.8
    m = np.clip(1.5 - d1 / 0.16, 0, 1) * (raster(limb) | hands)
    m[hands] = np.maximum(m[hands], np.clip(2.2 - d1[hands] / 0.16, 0, 1))
    mask = Image.fromarray((m * 255).astype('u1'))
    from PIL import ImageFilter
    mask = mask.filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.GaussianBlur(1))
    def save(im, kind, size, q=90):
        im = im.convert('RGB')
        if im.size[0] > size: im = im.resize((size, size), Image.LANCZOS)
        im.save(f"{OUT}/{name}_{kind}.jpg", quality=q, subsampling=0)
    save(body, 'body', 2048); save(head, 'head', 2048)
    bn = tex('body_normal').convert('RGB').resize((1024, 1024), Image.LANCZOS)
    r, g, _ = bn.split(); save(Image.merge('RGB', (r, g, mask)), 'bodyn', 1024, 92)
    save(tex('head_normal'), 'headn', 1024, 92)
    op = tex('opacity_color') or tex('keffiyeh_color')
    if op is not None:
        op = op.convert('RGBA'); op.thumbnail((1024, 1024), Image.LANCZOS); op.save(f"{OUT}/{name}_hair.png", optimize=True)
    lin = lambda c: [float(((x + .055) / 1.055) ** 2.4 if x > .04 else x / 12.92) for x in c]
    ind = np.array([i for l in index_lists for i in l], '<u4')
    header = dict(name=name, female=gender == 'f', height=float(height), bones=len(bones), fps=FPS, vertices=len(vb), indices=len(ind),
                  lods=lods, clips=meta, frames=total, skin=lin(skin), bodySkin=lin(ref), hasHair=op is not None, headBone=index['Bip01 Head'])
    j = json.dumps(header).encode(); j += b' ' * (-(8 + len(j)) % 16)
    with open(f"{OUT}/{name}.wsp", 'wb') as f:
        f.write(b'WSP1' + np.uint32(len(j)).tobytes() + j + vb.tobytes() + ind.tobytes() + pal.tobytes())
    print('OK', name, 'verts', len(vb), 'tris', [sum(p[1] for p in l) // 3 for l in lods], 'h', round(height, 2),
          [(c['name'], c['frames'], round(c['seconds'], 2), round(c['stride'], 2)) for c in meta], flush=True)


clips = {}
for g in sorted({'f' if 'Female' in a else 'm' for a in AVATARS}):
    for cname, f, limit in CLIPS:
        clips[(g, cname)] = clip_data(f"{SRC}/anim/{g}_{f}.max.fbx", limit)
    for cname, f, limit in PLAY if any('Child' in a for a in AVATARS) else []:
        clips[(g, cname)] = clip_data(f"{SRC}/anim/m_{f}.max.fbx", limit)
    arm = load(f"{SRC}/anim/{g}_walk_neutral_01.max.fbx")
    clips[(g, '_leg')] = sum((arm.data.bones[f'Bip01 L {b}'].parent.matrix_local.inverted() @ arm.data.bones[f'Bip01 L {b}'].matrix_local).to_translation().length for b in ('Calf', 'Foot'))
for a in AVATARS: build(a, clips)
