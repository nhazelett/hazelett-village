extends RefCounted
## Keeps a villager's arms out of their own body (Nick 2026-12-11: the Mayor's
## hands sank into his belly, the band's arms crossed through their chests).
##
## At setup the torso is measured from the character's own mesh: for bands of
## height from the pelvis to the neck, how far the body reaches left, right,
## forward and back. Each frame, after the animation is sampled, every arm is
## tested at a few points (upper arm, elbow, forearm, wrist, palm). When one is
## inside the torso (plus a margin for the arm's own thickness), the arm is
## turned outward at the shoulder just enough to clear it. A bigger body just
## makes the arms swing wider. No per-character numbers.

const TORSO := [&"Hips", &"Spine", &"Chest", &"UpperChest"]
const BANDS := 10
const PERCENTILE := 0.98 # the belly bulge is where hands rest: measure almost all of it
const ARM_MARGIN := 0.035 # half an arm's thickness, metres in skeleton space
const STEPS := 6

var skeleton: Skeleton3D
var _bones := {} # name -> index
var _torso: Array[int] = []
var _bottom := 0.0
var _top := 0.0
var _bands: Array = [] # per band: {"y", "center": Vector2(x,z), "px", "nx", "pz", "nz"}
var ready := false


static func build(target: Skeleton3D, mesh_view: MeshInstance3D) -> RefCounted:
	var guard = load("res://characters/body_guard.gd").new()
	guard._measure(target, mesh_view)
	return guard


func _measure(target: Skeleton3D, mesh_view: MeshInstance3D) -> void:
	skeleton = target
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i)] = i
	for name: StringName in TORSO + [&"Neck"]:
		if not _bones.has(name):
			return
	for name: StringName in TORSO:
		_torso.append(_bones[name])
	if not mesh_view or not mesh_view.mesh or not mesh_view.skin:
		return
	var hips := _rest(&"Hips").origin
	var neck := _rest(&"Neck").origin
	_bottom = hips.y - (neck.y - hips.y) * 0.25
	_top = neck.y
	# Mesh vertices are in bind space; skin binds map them to their bones.
	var skin: Skin = mesh_view.skin
	var bind_bone := {}
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(b))
		bind_bone[b] = bone
	var offsets: Array = []
	for i in BANDS:
		offsets.append({"px": [], "nx": [], "pz": [], "nz": []})
	for surface in mesh_view.mesh.get_surface_count():
		var arrays := mesh_view.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		if bones == null or weights == null or verts.is_empty():
			continue
		var per := int(bones.size() / verts.size())
		for v in verts.size():
			var best := -1
			var heaviest := 0.0
			for k in per:
				var w: float = weights[v * per + k]
				if w > heaviest:
					heaviest = w
					best = int(bind_bone.get(int(bones[v * per + k]), -1))
			if best not in _torso:
				continue
			var p: Vector3 = verts[v]
			if p.y < _bottom or p.y > _top:
				continue
			var band := _band_of(p.y)
			var c := _spine_at(p.y)
			var d := Vector2(p.x - c.x, p.z - c.y)
			(offsets[band]["px" if d.x >= 0 else "nx"] as Array).append(absf(d.x))
			(offsets[band]["pz" if d.y >= 0 else "nz"] as Array).append(absf(d.y))
	for i in BANDS:
		var y := lerpf(_bottom, _top, (i + 0.5) / BANDS)
		var row := {"y": y, "center": _spine_at(y)}
		for key in ["px", "nx", "pz", "nz"]:
			row[key] = _percentile(offsets[i][key])
		_bands.append(row)
	# Fill empty bands from their neighbours so the shape has no holes.
	for key in ["px", "nx", "pz", "nz"]:
		for i in BANDS:
			if _bands[i][key] <= 0.0:
				_bands[i][key] = _neighbour(i, key)
	ready = true


func _neighbour(i: int, key: String) -> float:
	for step in range(1, BANDS):
		for j in [i - step, i + step]:
			if j >= 0 and j < BANDS and _bands[j][key] > 0.0:
				return _bands[j][key]
	return 0.1


static func _percentile(values: Array) -> float:
	if values.size() < 4:
		return 0.0
	values.sort()
	return float(values[mini(values.size() - 1, int(values.size() * PERCENTILE))])


func _rest(name: StringName) -> Transform3D:
	return skeleton.get_bone_global_rest(_bones[name])


func _band_of(y: float) -> int:
	return clampi(int((y - _bottom) / maxf(_top - _bottom, 0.001) * BANDS), 0, BANDS - 1)


## The spine's x/z at a rest height, along Hips -> Spine -> Chest -> UpperChest -> Neck.
func _spine_at(y: float) -> Vector2:
	var points: Array[Vector3] = []
	for name: StringName in TORSO + [&"Neck"]:
		points.append(_rest(name).origin)
	if y <= points[0].y:
		return Vector2(points[0].x, points[0].z)
	for i in points.size() - 1:
		if y <= points[i + 1].y:
			var f := inverse_lerp(points[i].y, points[i + 1].y, y)
			var p := points[i].lerp(points[i + 1], f)
			return Vector2(p.x, p.z)
	return Vector2(points[-1].x, points[-1].z)


## The torso bone whose stretch of the body holds this rest height.
func _owner(y: float) -> int:
	for i in range(TORSO.size() - 1, 0, -1):
		if y >= _rest(TORSO[i]).origin.y:
			return _torso[i]
	return _torso[0]


## How deep (metres, 0 = clear) a posed skeleton-space point sits inside the
## torso, and which way is out (posed space).
func depth(point: Vector3) -> Dictionary:
	if not ready:
		return {"depth": 0.0}
	# Map the point back to rest pose through the torso bone nearest its height.
	var bone := _torso[0]
	var rest_point := point
	for attempt in 2:
		var to_rest := skeleton.get_bone_global_rest(bone) * _global(bone).affine_inverse()
		rest_point = to_rest * point
		var next := _owner(rest_point.y)
		if next == bone:
			break
		bone = next
	var to_rest := skeleton.get_bone_global_rest(bone) * _global(bone).affine_inverse()
	rest_point = to_rest * point
	if rest_point.y < _bottom or rest_point.y > _top:
		return {"depth": 0.0}
	var band: Dictionary = _bands[_band_of(rest_point.y)]
	var c: Vector2 = band.center
	var d := Vector2(rest_point.x - c.x, rest_point.z - c.y)
	var rx: float = (band.px if d.x >= 0 else band.nx) + ARM_MARGIN
	var rz: float = (band.pz if d.y >= 0 else band.nz) + ARM_MARGIN
	var e := sqrt(pow(d.x / rx, 2) + pow(d.y / rz, 2))
	if e >= 1.0:
		return {"depth": 0.0}
	var out_rest := Vector3(d.x / (rx * rx), 0, d.y / (rz * rz))
	if out_rest.length_squared() < 0.000001:
		out_rest = Vector3(signf(d.x) if d.x != 0 else 1.0, 0, 0)
	var out := (to_rest.basis.inverse() * out_rest.normalized()).normalized()
	return {"depth": (1.0 - e) * minf(rx, rz), "out": out}


## Points along one arm, posed skeleton space.
func arm_points(side: String) -> Array[Vector3]:
	var upper := _global(_bones[StringName(side + "UpperArm")]).origin
	var elbow := _global(_bones[StringName(side + "LowerArm")]).origin
	var wrist := _global(_bones[StringName(side + "Hand")]).origin
	var points: Array[Vector3] = [upper.lerp(elbow, 0.6), elbow, elbow.lerp(wrist, 0.4), elbow.lerp(wrist, 0.75), wrist]
	var finger := StringName(side + "MiddleProximal")
	if _bones.has(finger):
		points.append(wrist.lerp(_global(_bones[finger]).origin, 0.6))
	# Re-rigged hands have real fingers: test the knuckles and fingertips too.
	for tip in ["IndexDistal", "MiddleDistal", "LittleDistal", "ThumbDistal"]:
		var bone := StringName(side + tip)
		if _bones.has(bone):
			points.append(_global(_bones[bone]).origin)
	return points


## Deepest arm-in-body overlap right now (metres). Tests use this.
func worst() -> float:
	var deepest := 0.0
	for side in ["Left", "Right"]:
		for p in arm_points(side):
			deepest = maxf(deepest, float(depth(p).depth))
	return deepest


## Swing each arm out at the shoulder until no point is inside the body.
func apply() -> void:
	if not ready:
		return
	for side in ["Left", "Right"]:
		var shoulder_bone: int = _bones[StringName(side + "UpperArm")]
		for step in STEPS:
			var shoulder := _global(shoulder_bone).origin
			var deepest := 0.0
			var hit := {}
			var at := Vector3.ZERO
			for p in arm_points(side):
				var probe := depth(p)
				if float(probe.depth) > deepest:
					deepest = probe.depth
					hit = probe
					at = p
			if deepest <= 0.002:
				break
			var lever := at - shoulder
			var axis := lever.cross(hit.out)
			if axis.length_squared() < 0.000001 or lever.length() < 0.05:
				break
			var angle := minf((deepest + 0.004) / lever.length(), 0.35)
			_turn(shoulder_bone, Quaternion(axis.normalized(), angle))


## Posed skeleton-space transform, built from local poses so it is always
## current (the skeleton's own cache can lag behind a fresh sample).
func _global(bone: int) -> Transform3D:
	var t := skeleton.get_bone_pose(bone)
	var parent := skeleton.get_bone_parent(bone)
	while parent >= 0:
		t = skeleton.get_bone_pose(parent) * t
		parent = skeleton.get_bone_parent(parent)
	return t


## For arms whose hand is pinned (holding an instrument): roll the elbow out
## around the shoulder-to-wrist line, so the hand stays exactly where it is.
func swivel_clear(side: String) -> void:
	if not ready:
		return
	var shoulder_bone: int = _bones[StringName(side + "UpperArm")]
	var wrist_bone: int = _bones[StringName(side + "Hand")]
	for step in STEPS:
		var shoulder := _global(shoulder_bone).origin
		var wrist := _global(wrist_bone).origin
		var line := wrist - shoulder
		if line.length() < 0.05:
			return
		var deepest := 0.0
		var hit := {}
		var at := Vector3.ZERO
		var points := arm_points(side)
		for i in 4: # upper arm, elbow, forearm: not the pinned hand
			var probe := depth(points[i])
			if float(probe.depth) > deepest:
				deepest = probe.depth
				hit = probe
				at = points[i]
		if deepest <= 0.002:
			return
		var axis := line.normalized()
		var arm := (at - shoulder).slide(axis)
		if arm.length() < 0.01:
			return
		var push: Vector3 = (hit.out as Vector3).slide(axis)
		var sign_dir := signf(axis.dot(arm.cross(push)))
		var angle := minf((deepest + 0.004) / arm.length(), 0.35) * (sign_dir if sign_dir != 0.0 else 1.0)
		_turn(shoulder_bone, Quaternion(axis, angle))


## For empty hands dangling beside a seat, bend at the elbow until the
## fingers hang in front of the lip. Leave raised talking gestures alone.
func clear_seat(edge: Vector3, forward: Vector3) -> void:
	if not ready:
		return
	var axis := Vector3.DOWN.cross(forward).normalized()
	for side in ["Right", "Left"]:
		var forearm: int = _bones[side + "LowerArm"]
		var elbow := _global(forearm).origin
		var points := arm_points(side)
		var angle := 0.0
		for i in range(4, points.size()):
			var p := points[i]
			if p.y > edge.y + ARM_MARGIN:
				continue
			var shortfall := ARM_MARGIN - (p - edge).dot(forward.normalized())
			angle = maxf(angle, shortfall / maxf(.05, elbow.y - p.y))
		if angle > 0:
			_turn(forearm, Quaternion(axis, minf(angle, .8)))


func _turn(bone: int, by: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := _global(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var global := _global(bone).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, (parent_rotation.inverse() * (by * global)).normalized())
