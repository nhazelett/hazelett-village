"""Hearth Face Builder prototype: fit the shared head to one portrait.

usage: python3 fit.py base.glb base_lm.json frame.json portrait.png portrait_lm.json out_prefix

Keeps the base head's vertex count and order (so hair, rig and expressions still fit).
Only the face moves; skull top, ears, back of head and neck are pinned.
Outputs out_prefix.glb (vertex colours, eyes as a second mesh) and out_prefix.json (report).
"""
import sys, json, numpy as np, trimesh
from PIL import Image
from scipy.interpolate import RBFInterpolator
from scipy.spatial import cKDTree

base_p, blm_p, frame_p, img_p, plm_p, out = sys.argv[1:7]
DEPTH_TRUST = 0.7      # how much we believe single-photo depth differences
MAX_MM = 14.0          # clamp any landmark move
fr = json.load(open(frame_p))
cx, cy, half, size = fr['cx'], fr['cy'], fr['half'], fr['size']

m = trimesh.load(base_p, force='mesh', process=False)
V = np.asarray(m.vertices, dtype=np.float64); F = np.asarray(m.faces)
nV = len(V)

# ---- 1. base landmarks -> 3D points on the base surface (ortho rays from the front)
B = json.load(open(blm_p)); bl = np.array(B['lm'])
P = json.load(open(plm_p)); pl = np.array(P['lm'])
ox = cx + (bl[:, 0] - 0.5) * 2 * half
oy = cy - (bl[:, 1] - 0.5) * 2 * half
orig = np.stack([ox, oy, np.full(len(bl), 1.0)], 1)
dirs = np.tile([0, 0, -1.0], (len(bl), 1))
locs, ray_i, tri_i = m.ray.intersects_location(orig, dirs, multiple_hits=True)
hitz = np.full(len(bl), -9.0); hit = np.zeros((len(bl), 3))
for L, r in zip(locs, ray_i):
    if L[2] > hitz[r]: hitz[r] = L[2]; hit[r] = L
good = hitz > 0.0                      # misses / eye holes land on the back of the skull
good[468:] = False                     # iris points: eyes are separate meshes
print('landmarks on surface:', good.sum(), '/', len(bl))

# ---- 2. portrait landmarks into the base render's MediaPipe space (similarity)
def mp3(l, w, h):                     # MediaPipe -> right-handed, y up, z toward camera, in "image widths"
    return np.stack([l[:, 0] * w / w, -l[:, 1] * h / w, -l[:, 2]], 1)
Bm = mp3(bl, B['w'], B['h']); Pm = mp3(pl, P['w'], P['h'])
STABLE = [33, 133, 362, 263, 168, 6, 10, 109, 338, 234, 454, 152, 1]
def umeyama(src, dst):
    ms, md = src.mean(0), dst.mean(0); s0, d0 = src - ms, dst - md
    U, S, Vt = np.linalg.svd(d0.T @ s0 / len(src)); D = np.eye(3)
    if np.linalg.det(U @ Vt) < 0: D[2, 2] = -1
    R = U @ D @ Vt; sc = np.trace(np.diag(S) @ D) / (s0 ** 2).sum(1).mean()
    return sc, R, md - sc * R @ ms
sc, R, t = umeyama(Pm[STABLE], Bm[STABLE])
Pa = (sc * (R @ Pm.T)).T + t
delta = (Pa - Bm) * (2 * half)        # image widths -> metres (render width = 2*half m)
delta[:, 2] *= DEPTH_TRUST
mag = np.linalg.norm(delta, axis=1) * 1000
delta[mag > MAX_MM] *= (MAX_MM / mag[mag > MAX_MM])[:, None]
print('landmark move mm: median %.1f  95%% %.1f  max %.1f' % (np.median(mag[good]), np.percentile(mag[good], 95), mag[good].max()))

# ---- 3. pins: everything that is not face stays put
face_pts = hit[good]
fy_top = face_pts[:, 1].max() + 0.012; fy_bot = face_pts[:, 1].min() - 0.025
fx = np.abs(face_pts[:, 0]).max() + 0.004
pin_mask = (V[:, 1] > fy_top) | (V[:, 1] < fy_bot) | (np.abs(V[:, 0]) > fx) | (V[:, 2] < face_pts[:, 2].min() - 0.03)
rng = np.random.default_rng(1)
pin_idx = rng.choice(np.where(pin_mask)[0], 900, replace=False)
ctrs = np.vstack([hit[good], V[pin_idx]])
vals = np.vstack([delta[good], np.zeros((len(pin_idx), 3))])
rbf = RBFInterpolator(ctrs, vals, kernel='thin_plate_spline', smoothing=1e-6)
D = np.zeros_like(V)
free = ~pin_mask
D[free] = rbf(V[free])
# soft blend at the pin border so nothing tears
dist_to_pin = cKDTree(V[pin_mask]).query(V[free])[0]
D[free] *= np.clip(dist_to_pin / 0.012, 0, 1)[:, None]
V2 = V + D
print('vertex move mm: max %.1f, moved verts %d' % (np.linalg.norm(D, axis=1).max() * 1000, (np.linalg.norm(D, axis=1) > 1e-4).sum()))

# ---- 4. paint: map fitted surface -> portrait pixels with a 2D warp built on the landmarks
img = np.asarray(Image.open(img_p).convert('RGB')).astype(np.float32) / 255
H, W = img.shape[:2]
anc2 = (hit[:, :2] + delta[:, :2])[good]
pix = np.stack([pl[good, 0] * W, pl[good, 1] * H], 1)
# frame corners of the render map to the portrait's own frame (portrait was made from that framing)
corners = np.array([[cx - half, cy + half], [cx + half, cy + half], [cx - half, cy - half], [cx + half, cy - half]])
cpx = np.array([[0, 0], [W, 0], [0, H], [W, H]], float)
warp = RBFInterpolator(np.vstack([anc2, corners]), np.vstack([pix, cpx]), kernel='thin_plate_spline', smoothing=1.0)

def sample(pts2):
    uv = warp(pts2); u = np.clip(uv[:, 0], 0, W - 1); v = np.clip(uv[:, 1], 0, H - 1)
    x0, y0 = np.floor(u).astype(int), np.floor(v).astype(int); x1, y1 = np.minimum(x0 + 1, W - 1), np.minimum(y0 + 1, H - 1)
    fx_, fy_ = (u - x0)[:, None], (v - y0)[:, None]
    return (img[y0, x0] * (1 - fx_) * (1 - fy_) + img[y0, x1] * fx_ * (1 - fy_) + img[y1, x0] * (1 - fx_) * fy_ + img[y1, x1] * fx_ * fy_)

m2 = trimesh.Trimesh(V2, F, process=False)
N = m2.vertex_normals
front_col = sample(V2[:, :2])
# skin tone for hidden sides: median of cheek/forehead samples
cheek = [50, 280, 101, 330, 151, 9]
skin = np.median(sample((hit[cheek, :2] + delta[cheek, :2])), 0)
wv = np.clip((N[:, 2] - 0.15) / 0.45, 0, 1)[:, None]
col = front_col * wv + skin * (1 - wv)
rgba = np.hstack([np.clip(col, 0, 1) ** 2.2, np.ones((nV, 1))])   # glTF vertex colours are linear
m2.visual = trimesh.visual.ColorVisuals(m2, vertex_colors=(rgba * 255).astype(np.uint8))

# ---- 5. simple eyeballs in the sockets, painted from the portrait (stand-ins for the studio eyes)
eyes = []
for ring in ([33, 133, 159, 145], [362, 263, 386, 374]):
    c = (hit[ring] + delta[ring]).mean(0)
    wdt = np.linalg.norm((hit[ring[0]] + delta[ring[0]]) - (hit[ring[1]] + delta[ring[1]]))
    r = wdt * 0.62
    s = trimesh.creation.icosphere(subdivisions=4, radius=r); s.vertices += c - [0, 0, r * 0.5]
    sc_ = sample(s.vertices[:, :2]); nz = np.clip(s.vertex_normals[:, 2], 0, 1)[:, None]
    ec = sc_ * nz + np.array([0.85, 0.82, 0.8]) * (1 - nz)
    s.visual = trimesh.visual.ColorVisuals(s, vertex_colors=(np.hstack([ec ** 2.2, np.ones((len(ec), 1))]) * 255).astype(np.uint8))
    eyes.append(s)
eye = trimesh.util.concatenate(eyes)
scene = trimesh.Scene(); scene.add_geometry(m2, node_name='head'); scene.add_geometry(eye, node_name='eyes')
scene.export(out + '.glb')
trimesh.util.concatenate([m2, eye]).export(out + '_merged.glb')
json.dump({'verts': nV, 'same_order': True, 'landmarks_used': int(good.sum()),
           'landmark_move_mm_median': float(np.median(mag[good])), 'max_vertex_move_mm': float(np.linalg.norm(D, axis=1).max() * 1000),
           'similarity_scale': float(sc)}, open(out + '.json', 'w'), indent=1)
np.save(out + '_verts.npy', V2.astype(np.float32))
print('wrote', out)
