"""Retarget a single calibrated T-pose onto the checked settler node layout.
Positions are Y-up metres. Only the exported rig root carries the height multiplier.
"""
import copy
import numpy as np
from glb import clean_image, encode, require
from gait import apply_style, sprint


def mat(q):
    x, y, z, w = q / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def qprod(a, b):
    return np.r_[a[3] * b[:3] + b[3] * a[:3] + np.cross(a[:3], b[:3]), a[3] * b[3] - a[:3] @ b[:3]]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def weights(a, cfg, J):
    sh, el, wr, armz, armh, hip, kh, footyaw = (cfg[k] for k in ('shoulder_x', 'elbow_x', 'wrist_x', 'arm_z', 'shoulder_y', 'hip_x', 'knee_y', 'foot_yaw'))
    heavy = cfg['shape'] == 'heavy'
    p = a['p'].copy()
    if cfg['shape'] == 'compact':
        # Keep adult landmarks. Shorten the reach, narrow chest and pelvis,
        # refine the calves, and give the hands and head less reduction.
        X0, y0, z0 = p.T.copy()
        x0 = abs(X0)
        body = 1 - smooth(1.446, 1.584, y0)
        arm = smooth(0.158, 0.25, x0) * smooth(1.29, 1.39, y0)
        scale = 0.935 + 0.037 * smooth(0.716, 0.924, x0)
        p[:, 0] = X0 * ((1 - body) * 1.024 + body * scale)
        p[:, 1] -= 0.014 * arm + 0.07 * (y0 - 1.44) * arm
        p[:, 2] = -0.04 + (z0 + 0.04) * (1.0 - body * 0.055 - 0.023 * arm)
        p[:, 1] -= 0.018 * smooth(1.04, 1.49, y0) * (1 - smooth(1.53, 1.84, y0)) * (1 - arm)
        p[:, 0] -= np.sign(X0) * 0.012 * smooth(0.5, 0.83, x0) * arm
    X, y, z = p.T.copy()
    x = abs(X)
    sg = np.sign(X)
    # Align the outstretched hands to the bind axes and bring the legs into the base stance.
    if heavy:
        handmask = smooth(0.485, 0.815, x) * smooth(1.18, 1.36, y)
        p[:, 2] -= 0.089 * handmask
        p[:, 1] += 0.04 * handmask + 0.012 * smooth(0.28, 0.42, x) * smooth(1.23, 1.35, y)
        p[:, 0] -= sg * np.interp(y, [0, 0.14, 0.38, 0.58, 0.76, 0.95], [0.112, 0.108, 0.085, 0.044, 0.018, 0.0]) * smooth(0, 0.13, x)
        yaw = sg * footyaw * (1 - smooth(0.055, 0.2, y))
        vx = p[:, 0] - hip * sg
        vz = p[:, 2] + 0.081
        p[:, 0] = hip * sg + vx * np.cos(yaw) + vz * np.sin(yaw)
        p[:, 2] = -0.081 + vz * np.cos(yaw) - vx * np.sin(yaw)
    else:
        arm_zone = smooth(1.21, 1.36, y)
        curve = smooth(0.22, 0.39, x) * arm_zone
        ay, az = (cfg['arm_y'], cfg['arm_depth'])
        xx = [sh, 0.36, el, 0.7, 0.817, 0.925]
        p[:, 1] += curve * (armh - 0.006 - np.interp(x, xx, ay))
        p[:, 2] += curve * (armz - np.interp(x, xx, az))
        # Give the hands a common knuckle alignment while preserving each palm's width.
        p[:, 0] += sg * smooth(0.7, 0.865, x) * arm_zone * (0.212 - (x.max() - wr))
        leg_axis = cfg['leg_x']
        dy = np.interp(y, [0, 0.156, 0.35, kh, 0.67, 0.835], leg_axis)
        fade = 1 - smooth(*cfg['stance_fade'], y)
        if cfg['stance_center']:
            fade *= smooth(*cfg['stance_center'], x)
        p[:, 0] += sg * (hip - dy) * fade
        yaw = sg * footyaw * (1 - smooth(0.048, 0.166, y))
        vx = p[:, 0] - hip * sg
        vz = p[:, 2] + 0.064
        p[:, 0] = hip * sg + vx * np.cos(yaw) + vz * np.sin(yaw)
        p[:, 2] = -0.064 + vz * np.cos(yaw) - vx * np.sin(yaw)
        # Calibrate standard builds after alignment. Heavy uses its original distances.
        X = p[:, 0]
        x = abs(X)
    w = np.zeros((len(X), len(J)), np.float32)

    def add(i, v):
        w[:, J.index(i)] += v
    # Broad shoulder transition to the clavicle. Keep the pectoral and lat attached.
    if heavy:
        arm = smooth(0.174, 0.333, x + 0.19 * (y - 1.435) - 0.3 * np.maximum(0, z - 0.003)) * smooth(1.258, 1.366, y)
        legs = 1 - smooth(0.732, 0.992, y + 0.069 * (1 - smooth(0.008, 0.14, x)))
    else:
        arm = smooth(sh - 0.066, sh + 0.062, x + 0.22 * (y - 1.431) - 0.39 * np.maximum(0, z - 0.003)) * smooth(1.279, 1.367, y) * (1 - smooth(1.54, 1.596, y))
        legs = 1 - smooth(0.726, 0.984, y + 0.061 * (1 - smooth(0.008, 0.14, x)))
    trunk = (1 - arm) * (1 - legs)
    h = smooth(1.52, 1.617, y)
    neck = smooth(1.445, 1.569, y)
    top = smooth(1.18, 1.397, y)
    rib = smooth(1.06, 1.28, y)
    mid = smooth(0.928, 1.15, y)
    collar = (smooth(0.05, 0.216, x) if heavy else smooth(0.046, sh - 0.031, x)) * smooth(1.32, 1.525, y)
    add(0, trunk * h)
    add(1, trunk * (1 - h) * neck)
    chest = trunk * (1 - neck) * (1 - h)
    add(50, chest * top * (1 - collar))
    add(51, chest * (1 - top) * rib)
    add(52, chest * (1 - top) * (1 - rib) * mid)
    add(63, chest * (1 - top) * (1 - rib) * (1 - mid))
    if heavy:
        elbow = smooth(0.425, 0.58, x + 0.25 * (z + 0.074))
        wrist = smooth(0.69, 0.786, x)
        knee = 1 - smooth(0.444, 0.63, y + 0.21 * (z + 0.04))
    else:
        elbow = smooth(el - 0.062, el + 0.062, x + 0.25 * (z - armz))
        wrist = smooth(wr - 0.038, wr + 0.045, x)
        knee = 1 - smooth(kh - 0.079, kh + 0.08, y + 0.19 * (z + 0.027))
    ankle = 1 - smooth(0.047, 0.161, y)
    if not heavy:
        x = x - wr + 0.736
        z = p[:, 2] - armz + 0.021
    for s, d in [(1, 0), (-1, 24)]:
        side = smooth(-0.013, 0.013, s * X)
        if not heavy:
            u = smooth(*cfg['leg_blend'], y)
            side = side * u + (1 - u) * (s * sg > 0)
        add(25 + d, side * chest * top * collar)
        add(24 + d, side * arm * (1 - elbow))
        add(23 + d, side * arm * elbow * (1 - wrist))
        palm = side * arm * wrist
        thumb = smooth(0.037, 0.078, z) * (1 - smooth(0.846, 0.866, x)) * smooth(0.732, 0.8, x)
        digit = smooth(0.817, 0.871, x) * (1 - thumb)
        add(22 + d, palm * (1 - digit - thumb))
        add(21 + d, palm * thumb * (1 - smooth(0.773, 0.815, x)))
        add(20 + d, palm * thumb * (smooth(0.773, 0.815, x) - smooth(0.808, 0.842, x)))
        add(19 + d, palm * thumb * smooth(0.808, 0.842, x))
        fingerprofile = np.array([0.056, 0.026, -0.001, -0.026])
        fw = np.exp(-((z[:, None] - fingerprofile) / 0.019) ** 2)
        fw /= np.maximum(fw.sum(1)[:, None], 1e-20)
        for k, b in enumerate([5, 9, 17, 13]):
            offset = [0.001, 0.006, -0.003, -0.016][k]
            tip = smooth(0.892 + offset, 0.926 + offset, x)
            mid = smooth(0.863 + offset, 0.902 + offset, x)
            f = palm * digit * fw[:, k]
            add(b + d, f * (1 - mid))
            add(b + d - 1, f * (mid - tip))
            add(b + d - 2, f * tip)
        j = 57 + (0 if s == 1 else 5)
        add(j, legs * side * (1 - knee))
        add(j - 1, legs * side * knee * (1 - ankle))
        add(j - 2, legs * side * knee * ankle)
    # Smooth the weights across shared positions without introducing UV cracks.
    ii = a['ii']
    unique, ui = np.unique(ii, return_index=True)
    tri = ii[a['tri']]
    A = tri.flatten()
    B = np.roll(tri, 1, axis=1).flatten()
    active = np.where(w.max(axis=0) > 0)[0]
    ww = w[ui][:, active].copy()
    deg = np.bincount(A)
    for k in range(3):
        avg = np.column_stack([np.bincount(A, ww[B, j]) / deg for j in range(len(active))])
        blur = np.where(abs(p[ui, 0]) > 0.79, 0.16, 0.53)[:, None]
        ww = ww * (1 - blur) + avg * blur
    w[:, active] = ww[ii]
    ids = np.argsort(-w, axis=1)[:, :4]
    w = np.take_along_axis(w, ids, axis=1)
    w /= w.sum(axis=1)[:, None]
    ids[w == 0] = 0
    require(np.isfinite(w).all(), 'Unweighted vertices. Inspect leg and hand landmarks')
    # Reconstruct smooth normals in the new rest shape across all UV seams.
    coords = p[ui]
    face = np.cross(coords[tri[:, 1]] - coords[tri[:, 0]], coords[tri[:, 2]] - coords[tri[:, 0]])
    normal = np.column_stack([np.bincount(A, np.repeat(row, 3)) for row in face.T])
    normal = normal[ii]
    normal /= np.clip(np.linalg.norm(normal, axis=1)[:, None], 1e-12, None)
    # Soften boundaries where surfaces touched in the source pose.
    if cfg['split']:
        source = a['p'][ui]
        amount = ((1 - smooth(0.002, 0.026, abs(source[:, 0]))) * (1 - smooth(0.787, 0.86, source[:, 1])))[:, None]
        nn = normal[ui].copy()
        for step in range(5):
            mean = np.column_stack([np.bincount(A, nn[B, j]) / deg for j in range(3)])
            nn = nn * (1 - 0.72 * amount) + mean * 0.72 * amount
            nn /= np.maximum(np.linalg.norm(nn, axis=1)[:, None], 1e-08)
        normal = nn[ii]
    return (p, normal, ids, w)


def retarget(template, source, a, tag, cfg):
    S = template.doc
    R = source.doc
    J = S['skins'][0]['joints']
    N = copy.deepcopy(S['nodes'])
    P = {i: j for j, n in enumerate(N) for i in n.get('children', [])}
    separate = cfg['clearance']
    style = cfg['gait']
    sh, el, wr, armz, armh, hip, kh = (cfg[k] for k in ('shoulder_x', 'elbow_x', 'wrist_x', 'arm_z', 'shoulder_y', 'hip_x', 'knee_y'))

    def solve(nodes):
        G = {}

        def get(i):
            if i in G:
                return G[i]
            n = nodes[i]
            r = np.eye(4)
            r[:3, :3] = mat(np.array(n.get('rotation', [0, 0, 0, 1.0]))) @ np.diag(n.get('scale', [1, 1, 1]))
            r[:3, 3] = n.get('translation', [0, 0, 0])
            G[i] = get(P[i]) @ r if i in P else r
            return G[i]
        for i in J:
            get(i)
        return G

    def rest_set(i, pt):
        g = solve(N)
        N[i]['translation'] = (np.linalg.inv(g[P[i]]) @ np.r_[pt, 1])[:3].tolist()
    for side, d in [(1, 0), (-1, 24)]:
        j = 57 + (0 if side == 1 else 5)
        if cfg['shape'] == 'heavy':
            rest_set(24 + d, [side * sh, armh, armz])
            rest_set(23 + d, [side * el, armh, armz - 0.003])
            rest_set(22 + d, [side * wr, armh - 0.005, armz + 0.005])
            rest_set(j, [side * hip, 0.97, -0.035])
            rest_set(j - 1, [side * hip, kh, -0.028])
            rest_set(j - 2, [side * hip, 0.085, -0.081])
        else:
            rest_set(24 + d, [side * sh, armh, armz])
            rest_set(23 + d, [side * el, armh - 0.005, armz - 0.004])
            rest_set(22 + d, [side * wr, armh - 0.006, armz])
            rest_set(j, [side * hip, 0.961, -0.028])
            rest_set(j - 1, [side * hip, kh, -0.017])
            rest_set(j - 2, [side * hip, 0.084, -0.064])

    def patch_anim(anim, f, track, node, gg):
        # Use the clip's local motion with a small amount of shoulder abduction for the wider torso.
        if node not in (24, 48):
            return
        side = 1 if node == 24 else -1
        par = gg[P[node]][:3, :3]
        b = mat(track[f])
        v = par @ b @ np.array([0.0, 1.0, 0.0])
        target = separate
        if v[0] * side < target:
            angle = min(0.5, (target - v[0] * side) * 1.06)
            axis = par.T @ np.array([0.0, v[2] * side, -v[1] * side])
            axis /= max(np.linalg.norm(axis), 0.0001)
            track[f] = qprod(np.r_[axis * np.sin(angle / 2), np.cos(angle / 2)], track[f])
            track[f] /= np.linalg.norm(track[f])

    def frames(anim, tracks):
        nodes = copy.deepcopy(N)
        for f in range(len(tracks[0])):
            for c in anim['channels']:
                t = c['target']
                nodes[t['node']][t['path']] = tracks[c['sampler']][f]
            gg = solve(nodes)
            for c in anim['channels']:
                t = c['target']
                patch_anim(anim, f, tracks[c['sampler']], t['node'], gg)
            yield solve(nodes)
    G = solve(N)
    p, n, ids, w = weights(a, cfg, J)
    ibm = np.stack([np.linalg.inv(G[i]) for i in J])
    out = {k: copy.deepcopy(S[k]) for k in ['scene', 'scenes', 'skins', 'animations']}
    out['nodes'] = N
    height = round(float(np.ptp(p[:, 1])) * cfg['scale'], 6)
    out['asset'] = {'version': '2.0', 'generator': 'Hazelett Village | Animation Studio', 'copyright': 'User-supplied sculpt. Settler rig and motion adapted from Quaternius CC0.', 'extras': {'heightScale': cfg['scale'], 'sourceHeightM': height, 'source': cfg['source'], 'walkMps': cfg['walk_mps'], 'runMps': cfg['run_mps']}}
    out['nodes'][65]['name'] = tag
    out['bufferViews'] = []
    out['accessors'] = []
    buf = bytearray()

    def pack(data):
        while len(buf) % 4:
            buf.append(0)
        out['bufferViews'].append(dict(buffer=0, byteOffset=len(buf), byteLength=len(data)))
        buf.extend(data)
        return len(out['bufferViews']) - 1

    def acc(arr, dtype='<f', bounds=False):
        arr = np.ascontiguousarray(arr, dtype=dtype).reshape(len(arr), -1)
        ac = dict(bufferView=pack(arr.tobytes()), componentType={'<f': 5126, '<H': 5123, 'B': 5121}[dtype], count=len(arr), type={1: 'SCALAR', 2: 'VEC2', 3: 'VEC3', 4: 'VEC4', 16: 'MAT4'}[arr.shape[1]])
        if bounds:
            ac.update(min=arr.min(axis=0).tolist(), max=arr.max(axis=0).tolist())
        out['accessors'].append(ac)
        return len(out['accessors']) - 1
    out['skins'][0]['inverseBindMatrices'] = acc(ibm.transpose(0, 2, 1))
    at = dict(POSITION=acc(p, bounds=True), NORMAL=acc(n), TEXCOORD_0=acc(a['uv']), JOINTS_0=acc(ids, 'B'), WEIGHTS_0=acc(w))
    out['meshes'] = [dict(name=tag, primitives=[dict(attributes=at, indices=acc(a['tri'].flatten(), '<H'), material=0)])]
    for anim in out['animations']:
        tracks = [template.array(t['output']).copy() for t in anim['samplers']]
        apply_style(anim, tracks, N, style)
        # Retarget and clear the arms before solving foot placement.
        frs = list(frames(anim, tracks))
        if anim['name'] == 'Run-loop':
            sprint(anim, tracks, N, J, ibm, p, ids, w, solve, style)
        if anim['name'] in ('Idle-loop', 'Walk-loop'):
            vv = p[:, 1] < 0.22
            lower = p[vv]
            ij = ids[vv]
            ww = w[vv]
            floor = []
            for f, gg in enumerate(frs):
                mats = np.stack([gg[i] for i in J]) @ ibm
                yh = (mats[ij, 1, :] * ww[:, :, None]).sum(1)
                floor.append(np.min(np.sum(lower * yh[:, :3], axis=1) + yh[:, 3]))
            tr = next((c['sampler'] for c in anim['channels'] if c['target']['path'] == 'translation'))
            floor = np.array(floor)
            tracks[tr][:, 2] += 0.0005 - np.array(floor)
        if anim['name'] in ('Idle-loop', 'Walk-loop', 'Run-loop'):
            for values in tracks:
                # Ease any residual source seam into the last third of the cycle.
                end = -values[0] if values.shape[1] == 4 and values[0] @ values[-1] < 0 else values[0]
                blend = smooth(2 / 3, 1, np.linspace(0, 1, len(values)))
                values += blend[:, None] * (end - values[-1])
                if values.shape[1] == 4:
                    values /= np.linalg.norm(values, axis=1)[:, None]
        inputs = {}
        for j, t in enumerate(anim['samplers']):
            if t['input'] not in inputs:
                inputs[t['input']] = acc(template.array(t['input']), bounds=True)
            t['input'] = inputs[t['input']]
            t['output'] = acc(tracks[j])
    for k in ['materials', 'textures', 'images', 'samplers']:
        out[k] = copy.deepcopy(R[k])
    out['materials'][0]['name'] = 'Sculpt'
    for i, im in enumerate(out['images']):
        im['bufferView'] = pack(clean_image(source.image(i)))
    while len(buf) % 4:
        buf.append(0)
    out['buffers'] = [dict(byteLength=len(buf))]
    out['nodes'][66]['scale'] = [cfg['scale']] * 3
    return encode(out, buf)
