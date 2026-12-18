"""Hearth Face Builder v0.2: shared head + front portrait (+ optional side portrait) -> textured head GLB.

python3 fit2.py --base bases/mira01_skin.glb --eyes bases/mira01_eyes.npz --uv bases/head_uv.npz \
   --base-lm bases/mira01/landmarks.json --frame bases/mira01/frame.json \
   --front portrait.png --front-lm portrait_lm.json [--side side.png] --out out/name

Vertex count and order of the head never change. Skull top, ears, back of head and neck are pinned.
The side portrait (true profile, facing image-left, same framing as the base side render) sets real
depth along the face's centre line (brow, nose, lips, chin) and paints the sides of the head.
"""
import argparse, json, numpy as np, trimesh
from PIL import Image, ImageFilter
from scipy.interpolate import RBFInterpolator
from scipy.spatial import cKDTree
from scipy.optimize import least_squares
from scipy import ndimage

ap = argparse.ArgumentParser()
for k in ['base', 'eyes', 'base-lm', 'frame', 'front', 'front-lm', 'out']: ap.add_argument('--' + k, required=True)
ap.add_argument('--side')
ap.add_argument('--uv', default=''); ap.add_argument('--tex', type=int, default=2048)
ap.add_argument('--depth-trust', type=float, default=0.7); ap.add_argument('--max-mm', type=float, default=14.0)
a = ap.parse_args()
fr = json.load(open(a.frame)); cx, cy, half = fr['cx'], fr['cy'], fr['half']
m = trimesh.load(a.base, force='mesh', process=False)
V = np.asarray(m.vertices, float); F = np.asarray(m.faces); nV = len(V)
rep = {'verts': nV}

# ---------- 1. base landmarks on the surface
B = json.load(open(a.base_lm)); bl = np.array(B['lm']); P = json.load(open(a.front_lm)); pl = np.array(P['lm'])
orig = np.stack([cx + (bl[:, 0] - .5) * 2 * half, cy - (bl[:, 1] - .5) * 2 * half, np.ones(len(bl))], 1)
locs, ri, _ = m.ray.intersects_location(orig, np.tile([0, 0, -1.], (len(bl), 1)), multiple_hits=True)
hz = np.full(len(bl), -9.); hit = np.zeros((len(bl), 3))
for L, r in zip(locs, ri):
    if L[2] > hz[r]: hz[r] = L[2]; hit[r] = L
good = hz > 0; good[468:] = False

# ---------- 2. front: portrait points into base space
def mp3(l, w, h): return np.stack([l[:, 0], -l[:, 1] * h / w, -l[:, 2]], 1)
Bm, Pm = mp3(bl, B['w'], B['h']), mp3(pl, P['w'], P['h'])
STABLE = [33, 133, 362, 263, 168, 6, 10, 109, 338, 234, 454, 152, 1]
def umeyama(src, dst):
    ms, md = src.mean(0), dst.mean(0); s0, d0 = src - ms, dst - md
    U, S, Vt = np.linalg.svd(d0.T @ s0 / len(src)); D = np.eye(3)
    if np.linalg.det(U @ Vt) < 0: D[2, 2] = -1
    R = U @ D @ Vt; sc = np.trace(np.diag(S) @ D) / (s0 ** 2).sum(1).mean(); return sc, R, md - sc * R @ ms
sc, R, t = umeyama(Pm[STABLE], Bm[STABLE])
delta = ((sc * (R @ Pm.T)).T + t - Bm) * (2 * half)
delta[:, 2] *= a.depth_trust

# ---------- 3. side: profile line -> real depth on the centre line
MID = [10, 151, 9, 8, 168, 6, 197, 195, 5, 4, 1, 19, 94, 2, 164, 0, 11, 12, 13, 14, 15, 16, 17, 18, 200, 199, 175]   # 152 (under chin) meets the neck in profile
side = None
if a.side:
    simg = np.asarray(Image.open(a.side).convert('RGB')).astype(np.float32) / 255
    Hs, Ws = simg.shape[:2]
    border = np.concatenate([simg[:8].reshape(-1, 3), simg[:, :8].reshape(-1, 3), simg[:, -8:].reshape(-1, 3)])
    bg = np.median(border, 0)
    mask = np.linalg.norm(simg - bg, axis=2) > 0.06
    mask = ndimage.binary_opening(mask, iterations=2); lab, n = ndimage.label(mask)
    mask = lab == (np.argmax(ndimage.sum(mask, lab, range(1, n + 1))) + 1); mask = ndimage.binary_fill_holes(mask)
    rows = np.where(mask.any(1))[0]
    front_u = np.full(Hs, np.nan); back_u = np.full(Hs, np.nan)
    for v in rows:
        xs = np.where(mask[v])[0]; front_u[v], back_u[v] = xs.min(), xs.max()
    v_top = rows.min()
    # base silhouettes (mesh units): per height, max z (front) and min z (back)
    def band(y, w=0.0015):
        s = np.abs(V[:, 1] - y) < w
        return (V[s, 2].max(), V[s, 2].min()) if s.any() else (np.nan, np.nan)
    ytop = V[:, 1].max()
    ys_back = np.linspace(ytop - 0.02, ytop - 0.10, 9)
    zb_back = np.array([band(y)[1] for y in ys_back]); zb_frontF = np.array([band(y)[0] for y in ys_back[:3]])
    up = V[:, 1] > ytop - 0.12
    ur = rows[rows < v_top + 0.4 * (rows.max() - v_top)]
    s0 = (V[up, 2].max() - V[up, 2].min()) / np.nanmax(back_u[ur] - front_u[ur])
    def resid(p):
        A, Bz, s = p
        r = [(A - s * v_top) - ytop]
        for y, zb in zip(ys_back, zb_back):
            v = int(round((A - y) / s));
            if 0 <= v < Hs and not np.isnan(back_u[v]): r.append((Bz - s * back_u[v]) - zb)
        for y, zf in zip(ys_back[:3], zb_frontF):
            v = int(round((A - y) / s))
            if 0 <= v < Hs and not np.isnan(front_u[v]): r.append((Bz - s * front_u[v]) - zf)
        return np.array(r) * 1000
    p0 = [ytop + s0 * v_top, np.nanmax(zb_back) + s0 * np.nanmedian(back_u[rows]), s0]
    sol = least_squares(resid, p0, x_scale=[0.01, 0.01, s0 * 0.1]); A, Bz, s = sol.x
    rep['side_fit_rms_mm'] = float(np.sqrt(np.mean(resid(sol.x) ** 2))); rep['side_scale_vs_layout'] = float(s / s0)
    def prof(y):   # portrait profile z at height y
        v = (A - y) / s; v0 = int(np.clip(np.floor(v), 0, Hs - 2)); f = v - v0
        u = front_u[v0] * (1 - f) + front_u[v0 + 1] * f
        return Bz - s * u
    dzs = {}
    for j in MID:
        if not good[j]: continue
        yt = hit[j, 1] + delta[j, 1]
        dz = prof(yt) - band(hit[j, 1], 0.001)[0]
        if np.isfinite(dz) and abs(dz) < 0.010: delta[j, 2] = dz; dzs[j] = round(float(dz) * 1000, 1)
    rep['profile_dz_mm'] = dzs
    side = (simg, A, Bz, s)

# eyelid rims: tie each MediaPipe eye-contour point to the nearest rim vertex of the eye hole
EYE_C = [[33, 7, 163, 144, 145, 153, 154, 155, 133, 173, 157, 158, 159, 160, 161, 246],
         [263, 249, 390, 373, 374, 380, 381, 382, 362, 398, 384, 385, 386, 387, 388, 466]]
edges = np.sort(np.vstack([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1)
ue, cnt = np.unique(edges, axis=0, return_counts=True); bverts = np.unique(ue[cnt == 1])
rim = bverts[(V[bverts, 1] > -0.04) & (V[bverts, 1] < 0.03) & (V[bverts, 2] > 0.03)]
rim_tree = cKDTree(V[rim][:, :2]); rim_pairs = []
for ring in EYE_C:
    for j in ring:
        bx = np.array([cx + (bl[j, 0] - .5) * 2 * half, cy - (bl[j, 1] - .5) * 2 * half])
        vi = rim[rim_tree.query(bx)[1]]
        rim_pairs.append((j, vi))
rep['eyelid_rim_points'] = len(rim_pairs)
mag = np.linalg.norm(delta, axis=1) * 1000
delta[mag > a.max_mm] *= (a.max_mm / mag[mag > a.max_mm])[:, None]
rep['landmark_move_mm_median'] = float(np.median(np.linalg.norm(delta[good], axis=1)) * 1000)

# ---------- 4. warp the face, pin the rest
fp = hit[good]
pin = (V[:, 1] > fp[:, 1].max() + .012) | (V[:, 1] < fp[:, 1].min() - .025) | (np.abs(V[:, 0]) > np.abs(fp[:, 0]).max() + .004) | (V[:, 2] < fp[:, 2].min() - .03)
pin_idx = np.random.default_rng(1).choice(np.where(pin)[0], 900, replace=False)
rim_j = np.array([j for j, _ in rim_pairs]); rim_v = np.array([v for _, v in rim_pairs])
rim_d = delta[rim_j].copy(); rim_d[:, 2] = 0                       # lids follow the portrait in x/y only
use = good.copy(); use[rim_j] = False                              # rim replaces the raw contour hits
_, first = np.unique(rim_v, return_index=True); rim_v, rim_j, rim_d = rim_v[first], rim_j[first], rim_d[first]
rbf = RBFInterpolator(np.vstack([hit[use], V[rim_v], V[pin_idx]]), np.vstack([delta[use], rim_d, np.zeros((900, 3))]), kernel='thin_plate_spline', smoothing=1e-6)
D = np.zeros_like(V); free = ~pin; D[free] = rbf(V[free])
D[free] *= np.clip(cKDTree(V[pin]).query(V[free])[0] / .012, 0, 1)[:, None]
V2 = V + D; rep['max_vertex_move_mm'] = float(np.linalg.norm(D, axis=1).max() * 1000)
N2 = trimesh.Trimesh(V2, F, process=False).vertex_normals

# eyes ride along with their sockets (rigid move)
E = np.load(a.eyes); eyes = []
for vk, fk, ring in (('lv', 'lf', [33, 133, 159, 145]), ('rv', 'rf', [362, 263, 386, 374])):
    ev = E[vk]; c = ev.mean(0)
    ev2 = ev + rbf(c[None])[0]
    eyes.append((ev2, E[fk]))

# ---------- 5. colour samplers
img = np.asarray(Image.open(a.front).convert('RGB')).astype(np.float32) / 255; H, W = img.shape[:2]
def fg_mask(im):
    bd = np.concatenate([im[:8].reshape(-1, 3), im[:, :8].reshape(-1, 3), im[:, -8:].reshape(-1, 3)]); bgc = np.median(bd, 0)
    mk = np.linalg.norm(im - bgc, axis=2) > 0.06; mk = ndimage.binary_opening(mk, iterations=2); lb, nl = ndimage.label(mk)
    mk = lb == (np.argmax(ndimage.sum(mk, lb, range(1, nl + 1))) + 1); mk = ndimage.binary_fill_holes(mk)
    return ndimage.binary_erosion(mk, iterations=6).astype(np.float32)[..., None]
img = np.concatenate([img, fg_mask(img)], 2)
anc2 = np.vstack([(hit[:, :2] + delta[:, :2])[use], V2[rim_v, :2]])
pix = np.vstack([np.stack([pl[use, 0] * W, pl[use, 1] * H], 1), np.stack([pl[rim_j, 0] * W, pl[rim_j, 1] * H], 1)])
corners = np.array([[cx - half, cy + half], [cx + half, cy + half], [cx - half, cy - half], [cx + half, cy - half]])
warp = RBFInterpolator(np.vstack([anc2, corners]), np.vstack([pix, [[0, 0], [W, 0], [0, H], [W, H]]]), kernel='thin_plate_spline', smoothing=1.0)
def bil(im, u, v):
    h, w = im.shape[:2]; u = np.clip(u, 0, w - 1.001); v = np.clip(v, 0, h - 1.001); x0, y0 = u.astype(int), v.astype(int)
    fx, fy = (u - x0)[:, None], (v - y0)[:, None]
    return im[y0, x0] * (1 - fx) * (1 - fy) + im[y0, x0 + 1] * fx * (1 - fy) + im[y0 + 1, x0] * (1 - fx) * fy + im[y0 + 1, x0 + 1] * fx * fy
def front_rgba(p): uv = warp(p[:, :2]); return bil(img, uv[:, 0], uv[:, 1])
def front_col(p): return front_rgba(p)[:, :3]
cheek = [50, 280, 101, 330, 151, 9]
skin = np.median(front_col(hit[cheek] + delta[cheek]), 0)
if side:
    simg, A, Bz, s = side
    simg = np.concatenate([simg, fg_mask(simg)], 2)
    def side_rgba(p): return bil(simg, (Bz - p[:, 2]) / s, (A - p[:, 1]) / s)
    def side_col(p): return side_rgba(p)[:, :3]
    probe = hit[[50, 101, 205, 187]] + delta[[50, 101, 205, 187]]; probe[:, 0] = np.abs(probe[:, 0])
    gain = np.clip(np.median(front_col(hit[[50, 101, 205, 187]] + delta[[50, 101, 205, 187]]), 0) / np.maximum(np.median(side_col(probe), 0), 1e-3), 0.7, 1.4)
    rep['side_colour_gain'] = gain.round(3).tolist()

def shade(p, n):
    """front colour, front weight, side colour, side weight"""
    fc = front_rgba(p); wf = np.clip((n[:, 2] - 0.15) / 0.5, 0, 1) ** 2 * fc[:, 3]
    if not side: return fc[:, :3], wf, fc[:, :3], np.zeros(len(p))
    ws = np.clip((np.abs(n[:, 0]) - 0.15) / 0.5, 0, 1) ** 2 * (p[:, 2] > -0.12)
    sc_ = side_rgba(np.c_[np.abs(p[:, 0]), p[:, 1:]]); ws = ws * sc_[:, 3]
    return fc[:, :3], wf, sc_[:, :3] * gain, ws

# ---------- 6. bake a UV texture (rasterise the shared layout)
T = a.tex
tri = F
th = np.arctan2(V[:, 0], V[:, 2])[tri]                      # angle round the head, 0 = face front
wrap = (th.max(1) - th.min(1)) > np.pi
th[wrap] = np.where(th[wrap] < 0, th[wrap] + 2 * np.pi, th[wrap])
ymin, ymax = V[:, 1].min(), V[:, 1].max()
uvc = np.stack([0.5 + th / (2 * np.pi), (V[tri, 1] - ymin) / (ymax - ymin)], 2)
pts = uvc * [T - 1, T - 1]; pts[..., 1] = (T - 1) - pts[..., 1]
pos_map = np.zeros((T, T, 3), np.float32); nrm_map = np.zeros((T, T, 3), np.float32); filled = np.zeros((T, T), bool)
mn = np.floor(pts.min(1)).astype(int); mx = np.ceil(pts.max(1)).astype(int); size = (mx - mn).max(1)
size[(uvc[:, :, 0].max(1) - uvc[:, :, 0].min(1)) > 0.04] = -1      # triangles hugging the head axis (inside the mouth): skip
r_map = np.full((T, T), -1.0, np.float32)
for S in np.unique(size[size >= 0].clip(1)):
    idx = np.where((size >= 0) & (size.clip(1) == S))[0]
    gx, gy = np.meshgrid(np.arange(S + 1), np.arange(S + 1)); g = np.stack([gx.ravel(), gy.ravel()], 1)
    for c0 in range(0, len(idx), 4000):
        ii = idx[c0:c0 + 4000]; P0 = pts[ii]
        cand = mn[ii][:, None, :] + g[None] + 0.5                         # pixel centres
        v0 = P0[:, 1] - P0[:, 0]; v1 = P0[:, 2] - P0[:, 0]; v2 = cand - P0[:, None, 0]
        d00 = (v0 * v0).sum(1); d01 = (v0 * v1).sum(1); d11 = (v1 * v1).sum(1)
        den = d00 * d11 - d01 ** 2; den[np.abs(den) < 1e-12] = 1e-12
        d20 = (v2 * v0[:, None]).sum(2); d21 = (v2 * v1[:, None]).sum(2)
        b1 = (d11[:, None] * d20 - d01[:, None] * d21) / den[:, None]; b2 = (d00[:, None] * d21 - d01[:, None] * d20) / den[:, None]; b0 = 1 - b1 - b2
        ins = (b0 > -1e-3) & (b1 > -1e-3) & (b2 > -1e-3)
        ti, ci = np.nonzero(ins); px = (cand[ti, ci] - 0.5).astype(int)
        px[:, 0] %= T; ok = (px[:, 1] >= 0) & (px[:, 1] < T); ti, ci, px = ti[ok], ci[ok], px[ok]
        bb = np.stack([b0[ti, ci], b1[ti, ci], b2[ti, ci]], 1)[:, :, None]
        tv = tri[ii[ti]]
        pp_ = (V2[tv] * bb).sum(1); nn_ = (N2[tv] * bb).sum(1); rr = np.hypot(pp_[:, 0], pp_[:, 2])
        keep = rr > r_map[px[:, 1], px[:, 0]]          # outermost surface wins where the wrap overlaps
        o = np.argsort(rr[keep]); px, pp_, nn_, rr = px[keep][o], pp_[keep][o], nn_[keep][o], rr[keep][o]
        pos_map[px[:, 1], px[:, 0]] = pp_; nrm_map[px[:, 1], px[:, 0]] = nn_; r_map[px[:, 1], px[:, 0]] = rr
        filled[px[:, 1], px[:, 0]] = True
fy_, fx_ = np.nonzero(filled)
pp = pos_map[fy_, fx_]; nn = nrm_map[fy_, fx_]; nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
FC = np.zeros((T, T, 3), np.float32); SC = np.zeros((T, T, 3), np.float32); WF = np.zeros((T, T), np.float32); WS = np.zeros((T, T), np.float32)
for c0 in range(0, len(pp), 400000):
    sl = slice(c0, c0 + 400000); f_, wf_, s_, ws_ = shade(pp[sl], nn[sl])
    FC[fy_[sl], fx_[sl]] = f_; WF[fy_[sl], fx_[sl]] = wf_; SC[fy_[sl], fx_[sl]] = s_; WS[fy_[sl], fx_[sl]] = ws_
def spread(C, Wt):
    """fill low-confidence texels with a smooth spread of the confident ones (quarter res)"""
    q = 4; Cq = (C * Wt[..., None])[::q, ::q]; Wq = Wt[::q, ::q]; out = np.zeros_like(Cq); acc = np.zeros(Wq.shape, np.float32)
    for sg in (4, 12, 32, 90):
        wb = ndimage.gaussian_filter(Wq, sg, mode='wrap') + 1e-6
        cb = np.stack([ndimage.gaussian_filter(Cq[..., c], sg, mode='wrap') for c in range(3)], 2) / wb[..., None]
        have = np.clip(wb / 0.05, 0, 1) * (1 - acc); out += cb * have[..., None]; acc += have
    out += skin * (1 - acc)[..., None]
    return np.asarray(Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).resize((T, T), Image.BILINEAR)).astype(np.float32) / 255
def blur(C, sg): return np.stack([ndimage.gaussian_filter(C[..., c], sg, mode='wrap') for c in range(3)], 2)
k = 0.06
Ff = (FC * WF[..., None] + spread(FC, WF) * k) / (WF + k)[..., None]          # front photo, filled
Sf = (SC * WS[..., None] + spread(SC, WS) * k) / (WS + k)[..., None]          # side photo, filled
# colour: blend broadly so tones meet without a seam; detail: the better view wins (no double-image blur)
a_lo = ndimage.gaussian_filter(WF / (WF + WS + 1e-6), 24, mode='wrap')
t_hi = np.clip((WF - WS) / (WF + WS + 1e-6) * 4 + 0.5, 0, 1)
lf, ls = blur(Ff, 10), blur(Sf, 10)
tex = lf * a_lo[..., None] + ls * (1 - a_lo)[..., None] + (Ff - lf) * t_hi[..., None] + (Sf - ls) * (1 - t_hi)[..., None]
if not side: tex = Ff
# pad islands so mip-maps don't bleed background
idx = ndimage.distance_transform_edt(~filled, return_distances=False, return_indices=True)
tex = tex[idx[0], idx[1]]
tex_img = Image.fromarray((np.clip(tex, 0, 1) * 255).astype(np.uint8))
rep['texture_px'] = T; rep['texels_filled_pct'] = round(float(filled.mean()) * 100, 1)

# ---------- 7. export: textured head (UV seams split verts in the file; source order kept in head_index) + eyes
vert_of_corner = tri.reshape(-1); uv_corner = uvc.reshape(-1, 2)
key = np.round(np.c_[vert_of_corner, uv_corner * 1e5]).astype(np.int64)
uk, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel()
src = uk[:, 0]; Vx = V2[src]; UVx = uv_corner[np.unique(inv, return_index=True)[1]]
head = trimesh.Trimesh(Vx, inv.reshape(-1, 3), process=False)
mat = trimesh.visual.material.PBRMaterial(baseColorTexture=tex_img, metallicFactor=0.0, roughnessFactor=0.62)
head.visual = trimesh.visual.TextureVisuals(uv=UVx, material=mat)
scene = trimesh.Scene(); scene.add_geometry(head, node_name='head')
for i, (ev, ef) in enumerate(eyes):
    em = trimesh.Trimesh(ev, ef, process=False); en = em.vertex_normals
    ctr = ev.mean(0); rad = np.linalg.norm(ev - ctr, axis=1).max()
    ic = pl[468] if i == 0 else pl[473]; ir = pl[469:473] if i == 0 else pl[474:478]
    # pick the iris that sits on this eye (MediaPipe's order is by subject side)
    cands = [(pl[468], pl[469:473]), (pl[473], pl[474:478])]
    eye_px = np.array([ (ctr[0]), ctr[1]])
    ctr_px = warp(ctr[None, :2])[0]
    ic, ir = min(cands, key=lambda c_: np.linalg.norm(c_[0][:2] * [W, H] - ctr_px))
    ic_px = ic[:2] * [W, H]; ir_px = np.mean(np.linalg.norm(ir[:, :2] * [W, H] - ic_px, axis=1))
    iris_r = 0.0062                                                       # metres, adult iris ~11.7 mm
    off = (ev - ctr)[:, :2]; dist = np.linalg.norm(off, axis=1)
    pick = bil(img, ic_px[0] + off[:, 0] / iris_r * ir_px, ic_px[1] - off[:, 1] / iris_r * ir_px)[:, :3]
    front = en[:, 2] > 0
    tiris = np.clip((iris_r * 1.02 - dist) / (iris_r * 0.12), 0, 1) * front
    sclera = np.array([.66, .61, .57]) * (1 - 0.45 * np.clip(dist / rad, 0, 1))[:, None]
    limbal = 1 - 0.5 * np.exp(-((dist - iris_r) / (iris_r * 0.12)) ** 2) * front
    c = (pick * tiris[:, None] + sclera * (1 - tiris)[:, None]) * limbal[:, None]
    em.visual = trimesh.visual.ColorVisuals(em, vertex_colors=(np.c_[np.clip(c, 0, 1) ** 2.2, np.ones(len(c))] * 255).astype(np.uint8))
    scene.add_geometry(em, node_name=['eye_L', 'eye_R'][i])
scene.export(a.out + '.glb'); tex_img.save(a.out + '_albedo.png')
np.save(a.out + '_head_index.npy', src.astype(np.int32)); np.save(a.out + '_verts.npy', V2.astype(np.float32))
json.dump(rep, open(a.out + '.json', 'w'), indent=1); print(json.dumps(rep))
