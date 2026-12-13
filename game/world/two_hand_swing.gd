extends SkeletonModifier3D
## C2 round 2 (Nick's playtest): chopping and mining swing the tool with BOTH
## hands. The axe swings sideways from the waist and stops dead in the trunk;
## the pickaxe goes up over the head and comes straight down.
##
## Hammer moves use HammerMotion and HammerRig. Gathering
## follows key poses from feel.json swings.<tool> (Settler space: the
## body faces +Z, its left is +X). Each key turns the waist (twist, degrees,
## + is to the body's left), bends it (bend, + is forward), and places the
## lower hand's grip and the handle's direction in front of the chest before
## that turn. Both arms then reach their grips with a two-bone solve, the
## hands close round the handle, and the body clip underneath keeps the legs.

const Feel = preload("res://world/feel.gd")
## Bone, share of the waist turn/bend, how far ahead in the swing it moves
## (the hips lead and the chest follows, so the power comes up from the legs).
const SPINE := [["Hips", 0.3, 0.06], ["Spine", 0.25, 0.03], ["Chest", 0.25, 0.0], ["UpperChest", 0.2, -0.02]]
const LEGS := [["Left", 0], ["Right", 1]]
const PIVOT := Vector3(0, 1.05, -0.02)
const BLEND_IN := 0.08
const BLEND_OUT := 0.18
const FINGERS := ["index_0%d", "middle_0%d", "ring_0%d", "pinky_0%d"]

var hammer := preload("res://world/hammer_rig.gd").new()
var carrying := false
var settler: Node3D
var _shown := "" # the tools entry the visible tool came from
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
var _palm_points := {}
var _palms := {}
var last_error := 0.0 # farthest hand from its grip on the last frame (tests)
var foot_error := 0.0 # farthest foot from where it was planted (tests)


## Swing `tool_kind` over `swing_seconds`, then hold the ready pose for
## `hold` seconds. Returns the seconds until the tool lands.
func start(tool_kind: String, swing_seconds: float, hold: float) -> float:
	var spec: Variant = Feel.get_value("swings", tool_kind)
	var heavy := tool_kind.begins_with("hammer_")
	if not (spec is Dictionary) or (not heavy and (spec.get("keys", []) as Array).is_empty()):
		stop()
		return 0.0
	_spec = spec
	# Several swings can share one tool (the hammer's moves): "tool" names it.
	var shown := str(spec.get("tool", tool_kind))
	if shown != _shown or not is_instance_valid(tool):
		_set_tool(shown)
		_shown = shown
	var previous := hammer.track.sample(time) if heavy and swinging() and kind.begins_with("hammer_") else {}
	kind = tool_kind
	seconds = maxf(swing_seconds, 0.2)
	time = 0.0
	hold_left = hold
	_freeze = 0.0
	active = true
	carrying = false
	if heavy:
		hammer.start(self,previous)
		weight = 1.0
		return hammer.track.contact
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


## The attacking player supplies its hit-stop-aware combat clock. Remote
## copies and holds still advance at physics cadence, never per render.
func _physics_process(delta: float) -> void:
	if not is_instance_valid(settler):
		return
	if kind.is_empty():
		_carry_hammer()
		return
	if not active or not kind.begins_with("hammer_") or hammer.synced_tick == Engine.get_physics_frames():
		return
	if kind == "hammer_brace" and swinging():
		# Keep the guard alive across the short underlying Idle clip. A
		# walking player would otherwise cancel it and re-wind every .2 s.
		if settler.action == settler.TWO_HAND:
			settler._action_left = maxf(settler._action_left,hold_left)
		hammer.guard_step(settler,delta)
		# An early parry can start hit-stop before the hands are in place.
		if _freeze > 0.0 and time < hammer.track.contact:
			time = minf(time+delta,hammer.track.contact)
	if _freeze > 0.0:
		_freeze -= delta
	else:
		if time < seconds:
			time = minf(time+delta, seconds)
		else:
			hold_left = maxf(hold_left-delta,0.0)
	if kind == "hammer_brace" and swinging() and settler._tool_kind == "hammer":
		# A guard can outlast the underlying Idle action.
		settler._tool.hide()


# The default tool attachment is one-handed. While armed, keep the
# equipment timer and attachment but let this modifier draw the only mesh.
func _carry_hammer() -> void:
	var ready: bool = settler._tool_kind == "hammer" and settler.action == &""
	if ready:
		settler._tool.hide()
		if _shown != "hammer" or not is_instance_valid(tool):
			_set_tool("hammer")
			_shown = "hammer"
		if not carrying:
			carrying = true
			active = true
			hammer.rest(self)
	elif carrying:
		carrying = false
		active = false
		if is_instance_valid(tool):
			tool.hide()


func sync_hammer(elapsed: float, beat: float) -> void:
	hammer.synced_tick = Engine.get_physics_frames()
	hammer.track.contact = beat
	time = maxf(time,elapsed)
	_freeze = 0.0


func _process_modification_with_delta(delta: float) -> void:
	if carrying:
		if is_instance_valid(tool):
			tool.visible = true
		hammer.pose(self,get_skeleton())
		return
	if kind.begins_with("hammer_"):
		if is_instance_valid(tool):
			tool.visible = swinging()
		if swinging():
			hammer.pose(self,get_skeleton())
		else:
			kind = ""
			active = false
			weight = 0.0
			_carry_hammer()
		return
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
	apply(minf(time / seconds, 1.0))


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
	var gap := lerpf(float(a.get("gap", _spec.get("gap", 0.24))), float(b.get("gap", _spec.get("gap", 0.24))), f)
	var drop := lerpf(float(a.get("drop", 0)), float(b.get("drop", 0)), f)
	var shift := _vec(a.get("shift", [0, 0, 0])).lerp(_vec(b.get("shift", [0, 0, 0])), f)
	# Grips ride with the hips: keys are placed relative to the body.
	return {"twist": twist, "bend": bend, "turn": turn, "grip": PIVOT + turn * (grip - PIVOT) + shift + Vector3(0, -drop, 0), "dir": (turn * dir).normalized(),
		"gap": gap, "drop": drop, "shift": shift}


func apply(u: float) -> void:
	var sk := get_skeleton()
	if not sk or not is_instance_valid(settler):
		return
	var pose := sample(u)
	# Settler space -> skeleton space (the model and rig are identity today).
	var body = settler.physique
	var to_skel := (settler.global_transform.affine_inverse() * sk.global_transform).affine_inverse()
	# The animation keys live in the bind body's coordinates. Foot offsets,
	# stance and reach follow the character, not the world-sized tool.
	to_skel.basis = to_skel.basis.orthonormalized()
	# 0. Where the feet stand before the hips move: planted, set wider apart.
	var feet: Array[Transform3D] = []
	var stance: Array = _spec.get("feet", [[0, 0], [0, 0]])
	for leg in LEGS:
		var foot := sk.find_bone(leg[0] + "Foot")
		var g := sk.get_bone_global_pose(foot) if foot >= 0 else Transform3D()
		var step: Array = stance[leg[1]]
		g.origin += to_skel.basis * Vector3(float(step[0])*.68, 0, float(step[1])*.68) * weight
		feet.append(g)
	# 1. The hips drop and carry the weight forward or back, then the waist
	# turns and bends, hips first and chest last.
	var hips := sk.find_bone("Hips")
	if hips >= 0:
		var g := sk.get_bone_global_pose(hips)
		var move: Vector3 = pose.shift + Vector3(0, -pose.drop, 0)
		sk.set_bone_global_pose(hips, Transform3D(g.basis, g.origin + to_skel.basis * move * weight))
	for entry in SPINE:
		var bone := sk.find_bone(entry[0])
		if bone < 0:
			continue
		var at := sample(clampf(u + float(entry[2]), 0.0, 1.0)) if u < 1.0 else pose
		var share: float = entry[1] * weight
		var r := Basis(Vector3.UP, deg_to_rad(at.twist * share)) * Basis(Vector3.RIGHT, deg_to_rad(at.bend * share))
		var g := sk.get_bone_global_pose(bone)
		sk.set_bone_global_pose(bone, Transform3D(to_skel.basis * r * to_skel.basis.inverse() * g.basis, g.origin))
	# 2. Legs reach back down to the planted feet: knees bend, feet stay flat.
	for leg in LEGS:
		var side: String = leg[0]
		var knee := to_skel.basis * Vector3(0.25 if side == "Left" else -0.25, 0, 1)
		_two_bone(sk, side + "UpperLeg", side + "LowerLeg", side + "Foot", feet[leg[1]].origin, knee)
		var foot := sk.find_bone(side + "Foot")
		if foot >= 0:
			var now := sk.get_bone_global_pose(foot)
			sk.set_bone_global_pose(foot, Transform3D(feet[leg[1]].basis, now.origin))
	# 3. The tool, then both hands on its handle.
	var dir: Vector3 = pose.dir
	var low: Vector3 = pose.grip
	var gap := float(pose.gap)
	# Both clavicles roll forward as the hands come together. A wide frame
	# needs a larger inward arc, especially with a projecting waist.
	var broad: float = maxf(body.span,0)
	for side in ["Left","Right"]:
		var shoulder := sk.find_bone(side+"UpperArm")
		var joint := sk.get_bone_global_pose(shoulder)
		var arc := .015 + broad*.45
		joint.origin += pose.turn * Vector3(-arc if side=="Left" else arc,0,.075 + broad*.97 + body.belly*.055 + body.frame*.06) * weight
		sk.set_bone_global_pose(shoulder,joint)
	var head := sk.get_bone_global_pose(sk.find_bone("Head")) * Vector3(0,.09,0)
	var forward: Vector3 = pose.turn * Vector3.BACK
	var clearance: float = .12 + .145*body.belly + .045*maxf(0,body.build)
	var chest := sk.get_bone_global_pose(sk.find_bone("UpperChest")).origin
	var local: Vector3 = pose.turn.inverse() * (low - chest)
	local.y = maxf(local.y,-.116+clearance*.38)
	local.z = maxf(local.z,.30+clearance)
	low = (chest + pose.turn*local).lerp(low+forward*.14,smoothstep(.06,.21,low.y-chest.y))
	# Keep the whole handle beyond the face, then project BOTH wrist targets
	# into reach. Shift the tool as one piece so the grip spacing survives.
	var offsets := {}
	for step in 8:
		var near := Geometry3D.get_closest_point_to_segment(head,low-dir*.07,low+dir*.82/body.size)
		var away := head.direction_to(near)
		if near.distance_to(head) < .186:
			low += (away if away.dot(forward)>0.0 or away.y>.3 else forward) * (.19 - near.distance_to(head))
		for side in ["Right","Left"]:
			var upper := sk.get_bone_global_pose(sk.find_bone(side+"UpperArm")).origin
			var elbow := sk.get_bone_global_pose(sk.find_bone(side+"LowerArm")).origin
			var hand := sk.find_bone(side+"Hand")
			var reach := upper.distance_to(elbow) + elbow.distance_to(sk.get_bone_global_pose(hand).origin) - .016
			var to := low + (dir*gap if side=="Right" else Vector3.ZERO) - upper
			var fingers := to.slide(dir).normalized()
			if fingers.length_squared() < .01:
				fingers = dir.cross(Vector3.RIGHT).normalized()
			var basis := Basis(fingers.cross(dir),fingers,dir) * _hand_frame(sk,hand)
			offsets[side] = basis
			var wrist := to - basis * _palm(sk,side,hand)
			if wrist.length() > reach:
				low += wrist.limit_length(reach) - wrist
	var high := low + dir * gap
	var axis := _vec(_spec.get("axis", [0, 1, 0]))
	var edge: Vector3 = (pose.turn * axis).cross(dir)
	if edge.length_squared() < 0.0001:
		edge = dir.cross(Vector3.RIGHT)
	edge = edge.normalized()
	if is_instance_valid(tool):
		var basis := Basis(dir.cross(edge), dir, edge).orthonormalized()
		basis = basis * Basis(Vector3.UP, deg_to_rad(float(_spec.get("roll", 0))))
		tool.transform = Transform3D(basis, low * float(body.size))
	last_error = 0.0
	for side in ["Left","Right"]:
		var pole: Vector3 = pose.turn * Vector3(1.5 if side=="Left" else -1.5,-1.0,-.35)
		var target := low if side=="Left" else high
		var hand := sk.find_bone(side+"Hand")
		var basis: Basis = offsets[side]
		var palm := _palm(sk,side,hand)
		var current := sk.get_bone_global_pose(hand)
		var goal := current.origin.lerp(target - basis*palm,weight)
		_two_bone(sk,side+"UpperArm",side+"LowerArm",side+"Hand",goal,pole)
		body.guard.swivel_clear(side)
		var at := sk.get_bone_global_pose(hand).origin
		var grip := current.basis.orthonormalized().slerp(basis.orthonormalized(),weight)
		sk.set_bone_global_pose(hand,Transform3D(grip,at))
		_curl(sk,side,weight)
		_palms[side] = at + grip*palm
		last_error = maxf(last_error,target.distance_to(_palms[side]))
	foot_error = 0.0
	for leg in LEGS:
		var foot := sk.find_bone(leg[0] + "Foot")
		if foot >= 0:
			foot_error = maxf(foot_error, sk.get_bone_global_pose(foot).origin.distance_to(feet[leg[1]].origin))


## Two-bone reach: bend the middle joint toward `pole` so the end lands on target.
func _two_bone(sk: Skeleton3D, upper_name: String, lower_name: String, end_name: String, target: Vector3, pole: Vector3) -> Array:
	var upper := sk.find_bone(upper_name)
	var lower := sk.find_bone(lower_name)
	var end := sk.find_bone(end_name)
	if upper < 0 or lower < 0 or end < 0:
		return []
	var gu := sk.get_bone_global_pose(upper)
	var gl := sk.get_bone_global_pose(lower)
	var ge := sk.get_bone_global_pose(end)
	var s := gu.origin
	var a := s.distance_to(gl.origin)
	var b := gl.origin.distance_to(ge.origin)
	var to := target - s
	var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.002)
	var u := to.normalized()
	var v := pole - u * pole.dot(u)
	if v.length_squared() < 0.0001:
		v = u.cross(Vector3.RIGHT)
	v = v.normalized()
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var middle := s + (u * cos_a + v * sqrt(1.0 - cos_a * cos_a)) * a
	var tip := s + u * d
	var q1 := Quaternion((gl.origin - s).normalized(), (middle - s).normalized())
	sk.set_bone_global_pose(upper, Transform3D(Basis(q1) * gu.basis, s))
	gl = sk.get_bone_global_pose(lower)
	ge = sk.get_bone_global_pose(end)
	var q2 := Quaternion((ge.origin - gl.origin).normalized(), (tip - gl.origin).normalized())
	sk.set_bone_global_pose(lower, Transform3D(Basis(q2) * gl.basis, gl.origin))
	return [middle, tip]


## Where the closed fist holds a handle, in the hand bone's own space: most of
## the way to the knuckles and a little toward the palm.
func _palm(sk: Skeleton3D, side: String, hand: int) -> Vector3:
	if _palm_points.has(hand):
		return _palm_points[hand]
	var rest := sk.get_bone_global_rest(hand)
	var knuckle := sk.find_bone(side + "MiddleProximal")
	var reach := 0.1 if knuckle < 0 else rest.origin.distance_to(sk.get_bone_global_rest(knuckle).origin)
	var down := (rest.basis.orthonormalized().inverse() * Vector3.DOWN).normalized()
	_palm_points[hand] = Vector3.UP * reach * float(_spec.get("palm", 0.8)) + down * 0.03
	return _palm_points[hand]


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
