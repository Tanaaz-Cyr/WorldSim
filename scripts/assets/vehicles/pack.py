"""Welds, packs and writes the models: see CityFleet.swift for the reader."""
import numpy as np, struct
import zlib
from forge import PAL, PARTS
def pack(models, path):
    """models: [(name, [soup per detail])]"""
    out = [b'WSVH', struct.pack('<II', len(PAL), len(models))]
    for m, c, a in [(p[0], p[1:4], p[4]) for p in PAL]: out.append(struct.pack('<5f', m, *c, a))
    from concurrent.futures import ThreadPoolExecutor
    def grade(s):
        got = []
        fc = np.cross(s.A[:, 1, :3] - s.A[:, 0, :3], s.A[:, 2, :3] - s.A[:, 0, :3]); turn = (fc * s.A[..., 3:6].sum(1)).sum(1) < 0; s.A[turn] = s.A[turn][:, ::-1]
        pu, ui = np.unique(np.r_[0, s.U], return_inverse=True); ui = ui.reshape(-1)[1:]; assert len(pu) < 256; s.U = ui; n = len(s.A); P = s.A[..., :3].reshape(-1, 3); N = s.A[..., 3:6].reshape(-1, 3); N = N / np.linalg.norm(N, axis=1, keepdims=True).clip(1e-9)
        # Wind every triangle the way it faces, then weld equal corners.
        lo, hi = P.min(0), P.max(0); sp = (hi - lo).max() / 65535; Q = np.rint((P - lo) / sp).astype(np.uint16); M = np.rint(N * 127).astype(np.int8); Q = np.minimum(Q, 65535); L = np.repeat(s.L, 3); U = np.repeat(s.U, 3); R = np.zeros(n * 3, dtype=[('p', '<u2', 3), ('l', 'u1'), ('u', 'u1'), ('n', 'i1', 3), ('e', 'u1')]); R['p'], R['l'], R['u'], R['n'] = Q, L, U, M
        k = R.view(np.dtype((np.void, R.dtype.itemsize))); _, i, inv = np.unique(k, return_index=True, return_inverse=True); inv = inv.reshape(-1); T = inv.reshape(-1, 3); ok = (T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2]); T = T[ok]
        V = R[i]; order = np.full(len(i), -1, np.int64); f = T.reshape(-1); u, first = np.unique(f, return_index=True); rank = u[np.argsort(first)]; order[rank] = np.arange(len(rank)); V = V[rank]; I = order[f]; P0 = np.r_[0, I[:-1]]
        a = zlib.compress(b''.join(V[k].tobytes() for k in ('p', 'l', 'u', 'n')), 9); b = zlib.compress((I - P0).astype('<i4').view(np.uint8).reshape(-1, 4).T.tobytes(), 9)      # columns and differences pack tighter
        got.append(struct.pack('<III4f3fII', len(V), I.size, len(pu), *lo, sp, *hi, len(a), len(b))); got.append(b''.join(struct.pack('<4f', *PARTS[k]) for k in pu)); got.append(a); got.append(b)
        return got
    with ThreadPoolExecutor(4) as pool: done = pool.map(lambda m: [grade(s) for s in m[1]], models)
    for (name, lods), g in zip(models, done):
        nb = name.encode(); out.append(struct.pack('<II', len(nb), len(lods)) + nb)
        for k in g: out += k
    assert len(PAL) < 256; d = b''.join(out); open(path, 'wb').write(d); return len(d)
