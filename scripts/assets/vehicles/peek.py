"""Quick look: a shaded picture of models without the game."""
import sys, time; sys.path.insert(0, __file__.rsplit('/', 1)[0])
import numpy as np
from PIL import Image
import forge
def draw(s, yaw=.6, pitch=.25, w=900, h=560, scale=None, centre=None):
    W2, H2 = w * 2, h * 2; c, n = np.cos(yaw), np.sin(yaw); Ry = np.array([[c, 0, n], [0, 1, 0], [-n, 0, c]]); c, n = np.cos(pitch), np.sin(pitch); Rx = np.array([[1, 0, 0], [0, c, -n], [0, n, c]]); R = Rx @ Ry; P = s.A[..., :3] @ R.T; N = s.A[..., 3:6] @ R.T; lo, hi = P.min((0, 1)), P.max((0, 1)); mid = (lo + hi) / 2 if centre is None else R @ np.array(centre); k = scale or min(W2 / (hi[0] - lo[0]), H2 / (hi[1] - lo[1])) * .95
    X = (P[..., 0] - mid[0]) * k + W2 / 2; Y = H2 / 2 - (P[..., 1] - mid[1]) * k; Z = P[..., 2]; zb = np.full((H2, W2), -1e9); idx = np.zeros((H2, W2), int) - 1; B = np.zeros((H2, W2, 2), np.float32)
    for i in range(len(P)):
        x, y = X[i], Y[i]; x0, x1, y0, y1 = max(int(x.min()), 0), min(int(x.max()) + 2, W2), max(int(y.min()), 0), min(int(y.max()) + 2, H2)
        if x0 >= x1 or y0 >= y1: continue
        d = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if abs(d) < 1e-9: continue
        gx, gy = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5); a = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / d; b = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / d; z = a * Z[i, 0] + b * Z[i, 1] + (1 - a - b) * Z[i, 2]; m = (a >= -1e-3) & (b >= -1e-3) & (a + b <= 1.001) & (z > zb[y0:y1, x0:x1]); zb[y0:y1, x0:x1][m] = z[m]; idx[y0:y1, x0:x1][m] = i; B[y0:y1, x0:x1][m] = np.stack([a, b], -1)[m]
    m = idx >= 0; i = idx[m]; a, b = B[m].T; n = N[i, 0] * a[:, None] + N[i, 1] * b[:, None] + N[i, 2] * (1 - a - b)[:, None]; n /= np.linalg.norm(n, axis=1, keepdims=True).clip(1e-9); pal = np.array([p for p in forge.PAL]); L = pal[s.L[i]]; col = np.where(L[:, 4:5] < -1.5, np.array([[.30, .03, .03]]), L[:, 1:4]); l = np.array([.35, .75, .55]); l /= np.linalg.norm(l); nl = (n @ l).clip(0); sky = .35 + .35 * (n @ Rx[:, 1]); wn = n @ R; r = 2 * n[:, 2:] * n - [0, 0, 1]; rw = r @ R; env = np.where(rw[:, 1] > 0, .55 + .9 * np.exp(-rw[:, 1] * 5), .12)[:, None] * [1, 1.03, 1.08]; fr = (.04 + .96 * (1 - n[:, 2].clip(0, 1)) ** 5)[:, None]; mat = L[:, 0]; c = col * (nl * 1.5 + sky)[:, None]; gl = np.isin(mat, [64, 73])[:, None]; c = np.where(gl, c * (1 - fr) + env * fr + (r @ l).clip(0)[:, None] ** 200 * 3, c); c = np.where((mat == 69)[:, None], col * env * 1.6, c); c = np.where((mat == 65)[:, None], col * 1.2, c); bad = n[:, 2] < -.05; c[bad] = [1, 0, 1]
    im = np.full((H2, W2, 3), .62); im[m] = c; im = (im.clip(0, 1) ** (1 / 2.2) * 255).astype(np.uint8); return Image.fromarray(im).resize((w, h), Image.LANCZOS), bad.mean()
def sheet(soups, path, views=((.7, .28), (np.pi / 2, .0), (np.pi + .7, .28), (0, .05)), w=800, h=450):
    o = Image.new('RGB', (w * len(views), h * len(soups)))
    for j, s in enumerate(soups):
        for i, (a, p) in enumerate(views): im, b = draw(s, a, p, w, h); o.paste(im, (i * w, j * h)); print(j, i, 'inside-out %.4f' % b, end='; ')
    o.save(path, quality=90)
if __name__ == '__main__':
    import cars, time; t = time.time(); S = [cars.CARS[n](int(sys.argv[3]) if len(sys.argv) > 3 else 0) for n in sys.argv[2].split(':')]; print([len(s.A) for s in S], 'made in %.1f' % (time.time() - t)); sheet(S, sys.argv[1], ((-.7, .28), (-np.pi / 2, .0), (np.pi - .7, .28), (0, .05)) if len(S) > 1 else ((-.7, .28), (-np.pi / 2, .0)), 800 if len(S) > 1 else 1000, 450 if len(S) > 1 else 620)
