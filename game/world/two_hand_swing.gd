extends SkeletonModifier3D
## C2 round 2 (Nick's playtest): chopping and mining swing the tool with BOTH
## hands. The axe swings sideways from the waist and stops dead in the trunk;
## the pickaxe goes up over the head and comes straight down.
##
## The tool follows key poses from feel.json swings.<tool> (Settler space: the
## body faces +Z, its left is +X). Each key turns the waist (twist, degrees,
## + is to the body's left), bends it (bend, + is forward), and places the
## lower hand's grip and the handle's direction in front of the chest before
## that turn. Both arms then reach their grips with a two-bone solve, the
## hands close round the handle, and the body clip underneath keeps the legs.

const Feel = preload("res://world/feel.gd")
const SPINE := [["Hips", 0.2], ["Spine", 0.25], ["Chest", 0.3], ["UpperChest", 0.25]]
const PIVOT := Vector3(0, 1.05, -0.02)
const BLEND_IN := 0.08
const BLEND_OUT := 0.18
const FINGERS := ["index_0%d", "middle_0%d", "ring_0%d", "pinky_0%d"]

var settler: Node3D
var tool: Node3D # holder: origin = lower hand's grip, +Y toward the head
var kind := ""
var seconds := 1.0
var time := 0.0
var hold_left := 0.0 # after the swing, stay in the ready pose this long
var weight := 0.0
var _freeze := 0.0
var _spec: Dictionary = {}
var _hand_frames := {}
var _curl_axes := {}
var last_error := 0.0 # farthest hand from its grip on the last frame (tests)


## Swing `tool_kind` over `swing_seconds`, then hold the ready pose for
## `hold` seconds. Returns the seconds until the tool lands.
func start(tool_kind: String, swing_seconds: float, hold: float) -> float:
	var spec: Variant = Feel.get_value("swings", tool_kind)
	if not (spec is Dictionary) or (spec.get("keys", []) as Array).is_empty():
		stop()
		return 0.0
	_spec = spec
	if tool_kind != kind or not is_instance_valid(tool):
		_set_tool(tool_kind)
	kind = tool_kind
	seconds = maxf(swing_seconds, 0.2)
	time = 0.0
	hold_left = hold
	_freeze = 0.0
	active = true
	return contact_fraction() * seconds


func contact_fraction() -> float:
	return clampf(float(_spec.get("contact", 0.5)), 0.0, 1.0)


func swinging() -> bool:
	return kind != "" and (time < seconds or hold_left > 0.0)


## Put the tool away (moving, dodging, getting hit).
func stop() -> void:
	hold_left = 0.0
	time = seconds


## The abrupt stop on contact: freeze the swing for a moment.
func freeze(hold_seconds: float) -> void:
	_freeze = maxf(_freeze, hold_seconds)


func _set_tool(tool_kind: String) -> void:
	if is_instance_valid(tool):
		tool.queue_free()
	tool = null
	var spec: Variant = Feel.get_value("tools", tool_kind)
	if not (spec is Dictionary) or not ResourceLoader.exists(str(spec.model)):
		return
	var flat: Dictionary = (spec as Dictionary).duplicate()
	flat.turn = [0, 0, 0]
	tool = preload("res://world/settler_visual.gd").tool_mesh(flat)
	tool.name = "SwingTool"
	tool.visible = false
	settler.add_child(tool)


func _process_modification_with_delta(delta: float) -> void:
	if kind == "":
		return
	if _freeze > 0.0:
		_freeze -= delta
	elif time < seconds:
		time += delta
	elif hold_left > 0.0:
		hold_left -= delta
	var on := time < seconds or hold_left > 0.0
	weight = move_toward(weight, 1.0 if on else 0.0, delta / (BLEND_IN if on else BLEND_OUT))
	if is_instance_valid(tool):
		tool.visible = weight > 0.35
	if weight <= 0.0 and not on:
		kind = ""
		active = false
		if is_instance_valid(tool):
			tool.visible = false
		return
	if weight <= 0.0:
		return
	apply(sample(minf(time / seconds, 1.0)))


## The pose at fraction `u` of the swing, in Settler space.
func sample(u: float) -> Dictionary:
	var keys: Array = _spec.get("keys", [])
	var a: Dictionary = keys[0]
	var b: Dictionary = a
	for i in range(1, keys.size()):
		b = keys[i]
		if u <= float(b.t):
			break
		a = b
	var span := float(b.t) - float(a.t)
	var f := 1.0 if span <= 0.0 else clampf((u - float(a.t)) / span, 0.0, 1.0)
	match str(b.get("ease", "inout")):
		"in":
			f = f * f * f
		"out":
			f = 1.0 - pow(1.0 - f, 3.0)
		"hold":
			f = 0.0
		"linear":
			pass
		_:
			f = f * f * (3.0 - 2.0 * f)
	var twist := lerpf(float(a.get("twist", 0)), float(b.get("twist", 0)), f)
	var bend := lerpf(float(a.get("bend", 0)), float(b.get("bend", 0)), f)
	var grip := _vec(a.grip).lerp(_vec(b.grip), f)
	var dir := _vec(a.dir).normalized().slerp(_vec(b.dir).normalized(), f)
	var turn := Basis(Vector3.UP, deg_to_rad(twist)) * Basis(Vector3.RIGHT, deg_to_rad(bend))
	return {"twist": twist, "bend": bend, "turn": turn, "grip": PIVOT + turn * (grip - PIVOT), "dir": (turn * dir).normalized()}


func apply(pose: Dictionary) -> void:
	var sk := get_skeleton()
	if not sk or not is_instance_valid(settler):
		return
	# Settler space -> skeleton space (the model and rig are identity today).
	var to_skel := (settler.global_transform.affine_inverse() * sk.global_transform).affine_inverse()
	# 1. The waist turns and bends; the chest carries the arms round.
	for entry in SPINE:
		var bone := sk.find_bone(entry[0])
		if bone < 0:
			continue
		var share: float = entry[1] * weight
		var r := Basis(Vector3.UP, deg_to_rad(pose.twist * share)) * Basis(Vector3.RIGHT, deg_to_rad(pose.bend * share))
		var g := sk.get_bone_global_pose(bone)
		sk.set_bone_global_pose(bone, Transform3D(to_skel.basis * r * to_skel.basis.inverse() * g.basis, g.origin))
	# 2. The tool, then both hands on its handle.
	var dir: Vector3 = pose.dir
	var low: Vector3 = pose.grip
	var high: Vector3 = low + dir * float(_spec.get("gap", 0.24))
	var axis := _vec(_spec.get("axis", [0, 1, 0]))
	var edge: Vector3 = (pose.turn * axis).cross(dir)
	if edge.length_squared() < 0.0001:
		edge = dir.cross(Vector3.RIGHT)
	edge = edge.normalized()
	if is_instance_valid(tool):
		var basis := Basis(dir.cross(edge), dir, edge).orthonormalized()
		basis = basis * Basis(Vector3.UP, deg_to_rad(float(_spec.get("roll", 0))))
		tool.transform = Transform3D(basis, low)
	var outward: Vector3 = pose.turn * Vector3(1, -1.2, -0.4)
	_reach(sk, "Left", to_skel * low, to_skel.basis * dir, to_skel.basis * outward)
	_reach(sk, "Right", to_skel * high, to_skel.basis * dir, to_skel.basis * (outward * Vector3(-1, 1, 1)))
	var lh := sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
	var rh := sk.get_bone_global_pose(sk.find_bone("RightHand")).origin
	last_error = maxf(lh.distance_to(to_skel * low), rh.distance_to(to_skel * high))


func _reach(sk: Skeleton3D, side: String, target: Vector3, along: Vector3, pole: Vector3) -> void:
	var upper := sk.find_bone(side + "UpperArm")
	var lower := sk.find_bone(side + "LowerArm")
	var hand := sk.find_bone(side + "Hand")
	if upper < 0 or lower < 0 or hand < 0:
		return
	var gu := sk.get_bone_global_pose(upper)
	var gl := sk.get_bone_global_pose(lower)
	var gh := sk.get_bone_global_pose(hand)
	var s := gu.origin
	var a := s.distance_to(gl.origin)
	var b := gl.origin.distance_to(gh.origin)
	target = gh.origin.lerp(target, weight)
	var to := target - s
	var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.002)
	var u := to.normalized()
	var v := pole - u * pole.dot(u)
	if v.length_squared() < 0.0001:
		v = u.cross(Vector3.RIGHT)
	v = v.normalized()
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var elbow := s + (u * cos_a + v * sqrt(1.0 - cos_a * cos_a)) * a
	var wrist := s + u * d
	var q1 := Quaternion((gl.origin - s).normalized(), (elbow - s).normalized())
	sk.set_bone_global_pose(upper, Transform3D(Basis(q1) * gu.basis, s))
	gl = sk.get_bone_global_pose(lower)
	gh = sk.get_bone_global_pose(hand)
	var q2 := Quaternion((gh.origin - gl.origin).normalized(), (wrist - gl.origin).normalized())
	sk.set_bone_global_pose(lower, Transform3D(Basis(q2) * gl.basis, gl.origin))
	# The hand closes round the handle: knuckles across it, thumb toward the head.
	gh = sk.get_bone_global_pose(hand)
	var forearm := (wrist - elbow).normalized()
	var fingers := forearm - along * forearm.dot(along)
	if fingers.length_squared() < 0.0001:
		return
	fingers = fingers.normalized()
	var frame := _hand_frame(sk, hand)
	var want := Basis(fingers.cross(along), fingers, along)
	var grip_basis := (want * frame).orthonormalized()
	var now := gh.basis.orthonormalized()
	sk.set_bone_global_pose(hand, Transform3D(Basis(now.get_rotation_quaternion().slerp(grip_basis.get_rotation_quaternion(), weight)), gh.origin))
	_curl(sk, side, weight)


## Rest-pose hand axes: +Y runs along the hand; the handle of a held tool
## would run world +Z (front to back) through the T-posed fist.
func _hand_frame(sk: Skeleton3D, hand: int) -> Basis:
	if _hand_frames.has(hand):
		return _hand_frames[hand]
	var rest := sk.get_bone_global_rest(hand).basis.orthonormalized()
	var y_l := Vector3.UP
	var z_l := rest.inverse() * Vector3.BACK
	z_l = (z_l - y_l * z_l.dot(y_l)).normalized()
	var local := Basis(y_l.cross(z_l), y_l, z_l)
	_hand_frames[hand] = local.inverse()
	return _hand_frames[hand]


func _curl(sk: Skeleton3D, side: String, amount: float) -> void:
	var tag := "l" if side == "Left" else "r"
	# Curl toward the palm: about world -Z (left) or +Z (right) in the T-pose.
	var world_axis := Vector3.FORWARD if side == "Left" else Vector3.BACK
	var bend := deg_to_rad(float(_spec.get("curl", 75.0))) * amount
	for finger: String in FINGERS:
		for joint in [1, 2, 3]:
			var name := (finger % joint) + "_" + tag
			if finger == "middle_0%d" and joint == 1:
				name = side + "MiddleProximal"
			var bone := sk.find_bone(name)
			if bone < 0:
				continue
			if not _curl_axes.has(bone):
				_curl_axes[bone] = (sk.get_bone_global_rest(bone).basis.orthonormalized().inverse() * world_axis).normalized()
			var local := sk.get_bone_pose_rotation(bone)
			sk.set_bone_pose_rotation(bone, local * Quaternion(_curl_axes[bone], bend))


static func _vec(value: Variant) -> Vector3:
	var list: Array = value if value is Array else [0, 0, 0]
	return Vector3(float(list[0]), float(list[1]), float(list[2]))
