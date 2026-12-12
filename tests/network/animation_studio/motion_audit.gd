extends RefCounted
## Read-only, post-pose measurements. Pass world-space metres and an unwrapped
## playback clock (even across a loop). Reset starts a new report on this rig.
## A seek or a sampling gap >125 ms starts a fresh contact/rotation interval.
const SIDES := ["Left", "Right"]
const MAX_STEP := .125
const CONTACT := .025
const RELEASE := .040

var _rig: Skeleton3D
var _guard: Object
var _clip := ""
var _hands := {}
var _soles := {}
var _skin_bones := {}
var _probes := {}
var _torso := {}
var _rotations := {}
var _plants := {}
var _metrics := {}
var _flags := []
var _previous := {}
var _current := {}
var _samples := 0
var _last := -INF
var _duration := 0.0
var _air_since := INF
var _raised := {}
var _idle := false
var _airborne := false


func configure(skeleton: Skeleton3D, actor_root: Node3D, clip: String, guard = null) -> void:
	_rig = skeleton
	_clip = clip
	var action := clip.to_lower().trim_suffix("-loop")
	_idle = action in ["idle", "stand", "standing"]
	_airborne = action in ["jump", "fall"]
	_guard = guard if guard and guard.has_method("worst") and (not "ready" in guard or guard.ready) else null
	_hands.clear()
	_soles = {"Left": [], "Right": []}
	_skin_bones.clear()
	_probes = {"Left": [], "Right": []}
	_torso.clear()
	reset()
	if not _rig:
		return
	var feet := {}
	var body := {}
	for i in _rig.get_bone_count():
		var name := String(_rig.get_bone_name(i)).to_lower().replace("_", "").replace("mixamorig", "").trim_prefix(":")
		if not _guard and name in ["pelvis", "hips", "spine", "chest", "upperchest", "spine01", "spine02", "spine03"]:
			body[i] = []
		for side: String in SIDES:
			var stem := side.to_lower()
			var suffix := stem.left(1)
			if name in [stem + "hand", stem + "wrist", "hand" + suffix]:
				_hands[side] = i
				_probes[side].append(i)
			if name in [stem + "middleproximal", stem + "middledistal", "middle01" + suffix, "middle03" + suffix]:
				_probes[side].append(i)
			if name in [stem + "foot", stem + "toes", stem + "toebase", stem + "toe",
					"foot" + suffix, "ball" + suffix, "ballleaf" + suffix]:
				feet[i] = side
	if actor_root and (not feet.is_empty() or not body.is_empty()):
		for view: MeshInstance3D in actor_root.find_children("*", "MeshInstance3D", true, false):
			if view.mesh and view.skin and view.visible and view.get_node_or_null(view.skeleton) == _rig:
				_cache_mesh(view, feet, body)
		_fit_torso(body)


func reset() -> void:
	_samples = 0
	_last = -INF
	_duration = 0.0
	_metrics.clear()
	_flags.clear()
	_current.clear()
	_break_interval()


func _break_interval() -> void:
	_rotations.clear()
	_plants.clear()
	_raised.clear()
	_previous.clear()
	_air_since = INF


## Optional grip keys Left/Right take a world-space wrist target or a pair
## {actual: Vector3, target: Vector3}. Face accepts the same explicit pair,
## e.g. a painted feature anchor and its corresponding landmark on the rig.
func sample(time: float, ground_y: float, grip: Dictionary = {}) -> void:
	if not is_finite(time) or not is_instance_valid(_rig):
		return
	var dt := time - _last
	_previous = _current
	_current = {}
	if dt <= 0.0 or dt > MAX_STEP:
		_break_interval()
	else:
		_duration += dt
	_last = time
	_samples += 1
	for side: String in _hands:
		var hand := _rig.get_bone_global_pose(_hands[side])
		var rotation := hand.basis.orthonormalized().get_rotation_quaternion()
		if _rotations.has(side):
			var angle := rad_to_deg(2.0 * acos(clampf(absf(rotation.dot(_rotations[side])), 0.0, 1.0)))
			_measure("hand_jump_deg", side, angle, maxf(12.0, dt * 900.0), "Abrupt hand rotation")
		_rotations[side] = rotation
	for key: String in ["Left", "Right", "Face"]:
		var pair = grip.get(key)
		if pair is Vector3 and _hands.has(key):
			pair = {"actual": _rig.global_transform * _rig.get_bone_global_pose(_hands[key]).origin, "target": pair}
		if pair is Dictionary and pair.get("actual") is Vector3 and pair.get("target") is Vector3:
			var gap: float = pair.actual.distance_to(pair.target)
			if key == "Face":
				_measure("face_drift_m", key, gap, .01, "Face landmark off target")
			else:
				_measure("grip_drift_m", key, gap, .025, "Grip off target")
	var scale := _rig.global_transform.basis.get_scale().abs()
	var unit := scale[scale.max_axis_index()]
	if is_instance_valid(_guard):
		_measure("intrusion_m", "", _guard.worst() * unit, .005, "Arm or hand inside body guard")
	elif not _torso.is_empty():
		_sample_torso(unit)
	if is_finite(ground_y):
		_sample_feet(ground_y)
	else:
		_plants.clear()
		_raised.clear()
		_air_since = INF


func summary() -> Dictionary:
	var counts := {}
	for side: String in _soles:
		counts[side] = _soles[side].size()
	return {"clip": _clip, "samples": _samples, "duration": _duration,
		"metrics": _metrics.duplicate(), "flags": _flags.duplicate(true),
		"capabilities": {"sole_vertices": counts, "hands": _hands.keys(),
			"intrusion": is_instance_valid(_guard) or not _torso.is_empty(),
			"intrusion_mode": "guard" if is_instance_valid(_guard) else ("torso_proxy" if not _torso.is_empty() else "none"),
			"grip": _metrics.has("grip_drift_m"),
			"face": _metrics.has("face_drift_m")}}


## Collapse adjacent threshold violations. Each interval retains the worst
## measurement and its exact timestamp, independently for each side.
func _measure(code: String, side: String, value: float, limit: float, message: String, start := -INF) -> void:
	if not is_finite(value):
		return
	_metrics[code] = maxf(_metrics.get(code, 0.0), value)
	if value <= limit:
		return
	var key := code + side
	if not _previous.has(key):
		_flags.append({"code": code, "side": side, "severity": "warning", "message": message,
			"time": start if is_finite(start) else _last, "end_time": _last, "peak_time": _last, "value": value})
	_current[key] = _previous.get(key, _flags.back())
	var event: Dictionary = _current[key]
	event.end_time = _last
	if value > event.value:
		event.value = value
		event.peak_time = _last
	if value > 2.0 * limit:
		event.severity = "error"


## Cache only vertices principally bound to a foot/toe; keep all influences
## on each selected vertex (including calf weights) for linear blend skinning.
func _cache_mesh(view: MeshInstance3D, feet: Dictionary, body: Dictionary) -> void:
	var skin := view.skin
	var bones := []
	for b in skin.get_bind_count():
		var joint := skin.get_bind_bone(b)
		bones.append(joint if joint >= 0 else _rig.find_bone(skin.get_bind_name(b)))
	for surface in view.mesh.get_surface_count():
		var arrays := view.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var binds = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		if binds == null or weights == null or vertices.is_empty():
			continue
		var stride := int(binds.size() / vertices.size())
		for v in vertices.size():
			var main := -1
			for j in range(v * stride, (v + 1) * stride):
				if (main < 0 or weights[j] > weights[main]) and binds[j] >= 0 and binds[j] < bones.size():
					main = j
			if main < 0 or weights[main] <= 0.0:
				continue
			var owner: int = bones[binds[main]]
			if body.has(owner):
				body[owner].append(_rig.get_bone_global_rest(owner) * (skin.get_bind_pose(binds[main]) * vertices[v]))
			if not feet.has(owner):
				continue
			var influences := []
			var total := 0.0
			for j in range(v * stride, (v + 1) * stride):
				var b: int = binds[j]
				if weights[j] <= 0.0 or b < 0 or b >= bones.size() or bones[b] < 0:
					continue
				var joint: int = bones[b]
				influences.append([joint, skin.get_bind_pose(b) * vertices[v], weights[j]])
				total += weights[j]
				_skin_bones[joint] = Transform3D.IDENTITY
			if total > .999:
				_soles[feet[owner]].append(influences)


func _point(vertex: Array) -> Vector3:
	var position := Vector3.ZERO
	for entry: Array in vertex:
		position += (_skin_bones[entry[0]] * entry[1]) * entry[2]
	return position


func _sample_feet(ground_y: float) -> void:
	for joint: int in _skin_bones:
		_skin_bones[joint] = _rig.global_transform * _rig.get_bone_global_pose(joint)
	var low := INF
	var heights := {}
	for side: String in SIDES:
		var bottom := INF
		var contact := []
		for vertex: Array in _soles[side]:
			var height := _point(vertex).y - ground_y
			if height < bottom:
				bottom = height
				contact = vertex
		if contact.is_empty():
			continue
		heights[side] = bottom
		low = minf(low, bottom)
		_measure("penetration_m", side, maxf(0.0, -bottom), .025, "Sole below ground")
		# Track the same point of material until it lifts. A toe roll can
		# move the ankle significantly while the planted toe stays fixed.
		if _plants.has(side):
			var plant: Dictionary = _plants[side]
			var now := _point(plant.vertex)
			if now.y - ground_y > RELEASE:
				_plants.erase(side)
			else:
				var drift := Vector2(now.x, now.z).distance_to(plant.anchor)
				_measure("planted_drift_m", side, drift, .045, "Foot sliding during contact")
		if not _plants.has(side) and bottom <= CONTACT:
			var at := _point(contact)
			_plants[side] = {"vertex": contact, "anchor": Vector2(at.x, at.z)}
	# A swing leg is expected. Require sustained bilateral clearance in motion.
	if heights.size() == 2:
		_air_since = minf(_air_since, _last) if low > .04 else INF
		var limit := .04 if not _airborne and _last - _air_since >= .08 else INF
		_measure("float_m", "", maxf(0.0, low), limit, "Both feet above ground", _air_since)
		# Also catch one shoe hanging in the air throughout a standing pose.
		if _idle:
			for side: String in SIDES:
				if low <= .04 and heights[side] > .04:
					_raised[side] = _raised.get(side, _last)
					if _last - _raised[side] >= .30:
						_measure("float_m", side, heights[side], .04, "Raised sole during idle", _raised[side])
				else:
					_raised.erase(side)


## No game guard on imported GLBs. Approximate each spine segment by its
## own mesh's central 96% extents. This is a screening proxy, not mesh collision.
func _fit_torso(body: Dictionary) -> void:
	for bone: int in body:
		var points: Array = body[bone]
		if points.size() < 16:
			continue
		var lo := Vector3.ZERO
		var hi := Vector3.ZERO
		for axis in 3:
			var values := []
			for point: Vector3 in points:
				values.append(point[axis])
			values.sort()
			var trim := int(values.size() * .02)
			lo[axis] = values[trim]
			hi[axis] = values[-1 - trim]
		var size := (hi - lo) * .5
		if size.x > .001 and size.z > .001:
			_torso[bone] = {"center": (hi + lo) * .5, "radius": size, "rest": _rig.get_bone_global_rest(bone)}


func _sample_torso(unit: float) -> void:
	for side: String in SIDES:
		var depth := 0.0
		for bone: int in _torso:
			var region: Dictionary = _torso[bone]
			var radius: Vector3 = region.radius
			var to_rest: Transform3D = region.rest * _rig.get_bone_global_pose(bone).affine_inverse()
			for probe: int in _probes[side]:
				var p: Vector3 = to_rest * _rig.get_bone_global_pose(probe).origin - region.center
				if absf(p.y) <= radius.y:
					var distance := Vector2(p.x / radius.x, p.z / radius.z).length()
					depth = maxf(depth, (1.0 - distance) * minf(radius.x, radius.z))
		_measure("intrusion_m", side, depth * unit, .01, "Hand inside estimated torso")
