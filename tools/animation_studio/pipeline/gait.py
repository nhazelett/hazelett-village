"""Upper-body style offsets for the Hazelett Village settler motion study."""
import numpy as np


def _mul(a, b):
    xyz = a[..., 3:] * b[..., :3] + b[..., 3:] * a[..., :3] + np.cross(a[..., :3], b[..., :3])
    w = a[..., 3:] * b[..., 3:] - (a[..., :3] * b[..., :3]).sum(axis=-1, keepdims=True)
    return np.concatenate((xyz, w), axis=-1)


def _rotate(q, v):
    t = 2.0 * np.cross(q[..., :3], v)
    return v + q[..., 3:] * t + np.cross(q[..., :3], t)


def _turn(axis, deg):
    half = np.deg2rad(np.asarray(deg, dtype=float) * 0.5)[..., None]
    a = np.asarray(axis, dtype=float)
    xyz = np.sin(half) * (a / np.maximum(1e-9, np.linalg.norm(a, axis=-1, keepdims=True)))
    return np.concatenate((xyz, np.broadcast_to(np.cos(half), xyz.shape[:-1]+(1,))), axis=-1)


def apply_style(anim, tracks, nodes, style):
    """Modify xyzw rotation samples in place, before the arm clearance pass."""
    if style == 'petite':
        return _petite(anim, tracks, nodes, style)
    name = anim['name']
    if style not in ('lean','muscular') or name not in ('Idle-loop','Walk-loop','Run-loop'):
        return tracks
    ix = {c['target']['node']:c['sampler'] for c in anim['channels'] if c['target']['path']=='rotation'}
    parent = {i:j for j,n in enumerate(nodes) for i in n.get('children',())}
    names = {n['name']:i for i,n in enumerate(nodes)}
    def world(i):
        if i is None:
            return np.array([0.,0.,0.,1.])
        q = np.asarray(tracks[ix[i]] if i in ix else nodes[i].get('rotation',[0,0,0,1]), float)
        return _mul(world(parent.get(i)), q)
    def local_offset(i, q):
        track = tracks[ix[i]]
        updated = _mul(q,track)
        track[:] = updated / np.linalg.norm(updated,axis=-1,keepdims=True)
    def world_offset(i, axis, deg):
        # Transform an axis in glTF world coordinates to the animated parent's coordinates.
        inv = world(parent.get(i)) * np.array([-1.,-1.,-1.,1.])
        local_offset(i, _turn(_rotate(inv,axis), deg))
    X,Y,Z = np.eye(3)
    broad = style=='muscular'
    run = name=='Run-loop'
    walk = name=='Walk-loop'
    # Small distributed thoracic extension. Return most of the tilt at the neck.
    tilt = (-4.4 if run else -4.0) if broad else (-1.0 if run else -0.55)
    world_offset(names['spine_02'],X,tilt*.6)
    world_offset(names['spine_03'],X,tilt*.4)
    world_offset(names['neck_01'],X,-tilt*.9)
    if broad and (walk or run):
        chest = names['spine_03']
        fwd = _rotate(world(chest), Z)
        yaw = np.rad2deg(np.arctan2(fwd[:,0],fwd[:,2]))
        trim = np.clip(-.15*yaw,-3.0,3.0)
        world_offset(chest,Y,trim)
        world_offset(names['neck_01'],Y,-trim*.8)
    for side, suffix in ((1,'_l'),(-1,'_r')):
        clav = names['clavicle'+suffix]
        arm = names['upperarm'+suffix]
        fore = names['lowerarm'+suffix]
        if broad:
            world_offset(clav,Y,side*(1.4 if run else 2.6))
            if walk:
                # Trim the front and rear extremes while preserving the source timing.
                v = _rotate(world(arm),Y)
                world_offset(arm,X,np.clip((v[:,2]+.15)*10.,-3.5,3.5))
            world_offset(arm,Z,side*(1.6 if run else 3.8))
        else:
            world_offset(clav,Z,-side*(.5 if run else 1.25))
            world_offset(arm,Z,-side*(.75 if run else 1.4))
        # Bend in the original elbow plane even as the arm turns during the stride.
        distal = _rotate(np.asarray(tracks[ix[fore]],float), Y)
        axis = np.cross(Y,distal)
        angle = np.rad2deg(np.arccos(np.clip(distal[:,1],-1.,1.)))
        if broad:
            delta = np.clip((91. if run else 41.)-angle,-4.,7.)*.60
        else:
            delta = -2. if run else (-7.5 if walk else -6.)
        local_offset(fore, _turn(axis,delta))
    return tracks


def _petite(anim, tracks, nodes, style):
    """Modify local xyzw rotations in place and return the input track list."""
    name = anim['name']
    if style != 'petite' or name not in ('Walk-loop', 'Idle-loop', 'Run-loop'):
        return tracks
    ix = {c['target']['node']:c['sampler'] for c in anim['channels']
          if c['target']['path'] == 'rotation'}
    parent = {i:j for j,n in enumerate(nodes) for i in n.get('children', ())}
    names = {n['name']:i for i,n in enumerate(nodes)}

    def world(i):
        if i is None:
            return np.array([0., 0., 0., 1.])
        q = tracks[ix[i]] if i in ix else nodes[i].get('rotation', [0., 0., 0., 1.])
        return _mul(world(parent.get(i)), np.asarray(q, float))

    def offset(i, rotation):
        q = _mul(rotation, tracks[ix[i]])
        tracks[ix[i]][:] = q / np.linalg.norm(q, axis=-1, keepdims=True)

    def turn(i, axis, degrees):
        inv = world(parent.get(i)) * [-1., -1., -1., 1.]
        offset(i, _turn(_rotate(inv, axis), degrees))

    x, y, z = np.eye(3)
    run = name == 'Run-loop'
    walk = name == 'Walk-loop'
    lift = 1.05 if run else 1.8 if walk else 1.3
    turn(names['spine_02'], x, -.6 * lift)
    turn(names['spine_03'], x, -.4 * lift)
    turn(names['neck_01'], x, .9 * lift)

    for sign, suffix in ((1, '_l'), (-1, '_r')):
        clavicle = names['clavicle'+suffix]
        arm = names['upperarm'+suffix]
        forearm = names['lowerarm'+suffix]
        turn(clavicle, z, -sign * (.4 if run else .8))
        if walk or run:
            # Retain each side's original phase; draw the arm's front and rear
            # extremes toward its mean sagittal angle. Keep some elbow drive.
            v = _rotate(world(arm), y)
            angle = np.degrees(np.arctan2(v[:,2], -v[:,1]))
            center = -42.0 if run else -11.5
            turn(arm, x, np.clip((angle-center) * (.09 if run else .20), -4., 4.))
        v = _rotate(world(arm), y)
        # Ease wide elbows inward. The subsequent clearance pass owns the limit.
        excess = sign*v[:,0] - (.36 if run else .18)
        tuck = .4 + np.clip(excess*(6. if run else 12.), 0., 2.6)
        turn(arm, z, -sign*tuck)
        distal = _rotate(np.asarray(tracks[ix[forearm]], float), y)
        initial = np.degrees(np.arccos(np.clip(distal[:,1], -1., 1.)))
        target = 90. if run else 39. if walk else 32.
        change = np.clip((target - initial)*.30, -3.5, 3.5)
        offset(forearm, _turn(np.cross(y, distal), change))
    return tracks



def sprint(anim, tracks, rest_nodes, j, inv, p, joints, weights, solve, style):
    import copy
    from math import radians
    from mathutils import Matrix, Quaternion, Vector

    def qua(m):
        return Matrix(m[:3, :3].tolist()).to_quaternion()

    def qarr(q):
        return np.array((q.x, q.y, q.z, q.w))

    def v3(x):
        return Vector(x.tolist())
    nodes = copy.deepcopy(rest_nodes)
    rest = solve(nodes)
    sub = p[:, 1] < 0.22
    ij = joints[sub]
    ww = weights[sub]
    pp = p[sub]
    large = style == 'large'
    muscle = style == 'muscular'
    width = 0.125 if large else 0.101 if muscle else 0.085
    xs = {c['target']['node']: c['sampler'] for c in anim['channels'] if c['target']['path'] == 'rotation'}
    root = next((c['sampler'] for c in anim['channels'] if c['target']['path'] == 'translation'))
    for f in range(20):
        phase = f % 10
        # In-place run, 3 steps/s. Minimize vertical lift while the planted knee takes the load.
        tracks[root][f, 2] = [0.887, 0.861, 0.852, 0.86, 0.881, 0.9, 0.918, 0.927, 0.924, 0.909][phase]
        for c in anim['channels']:
            t = c['target']
            nodes[t['node']][t['path']] = tracks[c['sampler']][f]
        gg = solve(nodes)

        def setlocal(node, q):
            q = q.normalized()
            if qarr(q) @ tracks[xs[node]][f] < 0:
                q.negate()
            tracks[xs[node]][f] = qarr(q)
            nodes[node]['rotation'] = qarr(q)
        for node, par, degrees in [(51, 52, -7.2), (50, 51, -4.3), (1, 50, 4.6)]:
            if node not in xs:
                continue
            q = qua(gg[par]).inverted() @ Quaternion((1, 0, 0), radians(degrees)) @ qua(gg[node])
            setlocal(node, q)
        gg = solve(nodes)
        # Fold the elbows in for the drive without letting wrists strike the hip on the recovery.
        for sg, ua in [(1, 24), (-1, 48)]:
            shoulder = gg[ua][:3, 3]
            wr = gg[ua - 2][:3, 3] - shoulder
            outside = sg * (shoulder[0] + wr[0])
            limit = 0.354 if large else 0.281 if muscle else 0.245
            behind = np.clip((wr[2] + 0.2) / 0.38, 0, 1)
            goal = max(limit - 0.105 * behind, 0.17)
            available = max(0.0, outside - goal)
            tuck = min(np.deg2rad(10 if large else 16.0), available / max(0.22, -wr[1]) * 0.7)
            lift = np.deg2rad(-9 if wr[2] > 0 else -3) * behind
            qa = Quaternion((0, 0, 1), -sg * tuck)
            setlocal(ua, qua(gg[ua + 1]).inverted() @ qa @ qua(gg[ua]))
            if ua - 1 in xs:
                setlocal(ua - 1, qua(gg[ua]).inverted() @ Quaternion((1, 0, 0), lift) @ qua(gg[ua - 1]))
        for sg, k in [(1, 57), (-1, 62)]:
            u = (f + (10 if sg < 0 else 0)) % 20
            # Forefoot rolls down as weight loads, heel lifts, relaxed fold, then extension.
            pitch = [-11, -4, 0, 4, 15, 34, 53, 68, 78, 83, 84, 80, 70, 56, 38, 19, 3, -9, -16, -16][u]
            fore = [0.245, 0.123, -0.006, -0.145, -0.28, -0.384, -0.458, -0.5, -0.507, -0.485, -0.44, -0.365, -0.27, -0.15, -0.022, 0.104, 0.224, 0.31, 0.347, 0.323][u]
            clear = [0.001, 0.001, 0.001, 0.001, 0.001, 0.002, 0.043, 0.11, 0.19, 0.242, 0.274, 0.287, 0.266, 0.234, 0.197, 0.16, 0.12, 0.081, 0.05, 0.023][u]
            foot = Quaternion((0, 1, 0), sg * 0.046) @ Quaternion((1, 0, 0), radians(pitch))
            R = np.array(foot.to_matrix())
            rel = pp[pp[:, 0] * sg > 0] - rest[k - 2][:3, 3]
            base = -(rel @ R.T)[:, 1].min()
            A = v3(gg[k][:3, 3])
            C = Vector((sg * width, base + clear, fore))
            up = rest[k - 1][:3, 3] - rest[k][:3, 3]
            down = rest[k - 2][:3, 3] - rest[k - 1][:3, 3]
            a1 = np.linalg.norm(up)
            a2 = np.linalg.norm(down)
            dx = C - A
            l = min(dx.length, (a1 + a2) * 0.996)
            unit = dx.normalized()
            pole = Vector((sg * (0.133 if large else 0.079), 0, 1))
            pole = (pole - unit * unit.dot(pole)).normalized()
            side = (a1 * a1 - a2 * a2 + l * l) / (2 * l)
            B = A + unit * side + pole * np.sqrt(max(0.0, a1 * a1 - side * side))
            C = A + unit * l
            qth = v3(up).normalized().rotation_difference((B - A).normalized()) @ qua(rest[k])
            qsh = v3(down).normalized().rotation_difference((C - B).normalized()) @ qua(rest[k - 1])
            setlocal(k, qua(gg[63]).inverted() @ qth)
            setlocal(k - 1, qth.inverted() @ qsh)
            setlocal(k - 2, qsh.inverted() @ foot @ qua(rest[k - 2]))
            if k - 3 in xs:
                q = rest[k - 2]
                setlocal(k - 3, qua(q).inverted() @ qua(rest[k - 3]))
        gg = solve(nodes)
        mats = np.stack([gg[k] for k in j]) @ inv
        yh = (mats[ij, 1, :] * ww[:, :, None]).sum(1)
        bot = (np.sum(pp * yh[:, :3], axis=1) + yh[:, 3]).min()
        goal = [0.001, 0.001, 0.001, 0.001, 0.001, 0.002, 0.043, 0.081, 0.05, 0.023][phase]
        tracks[root][f, 2] += goal - bot
    tracks[root][:-1, 2] += 0.00245
    for values in tracks:
        values[-1] = values[0]
