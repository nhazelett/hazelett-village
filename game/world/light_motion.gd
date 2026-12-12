extends RefCounted
## One Blender action for the four default lights. F6 supplies the clock.
## Custom arm/body keyframes take precedence over this track.
const DATA := "res://world/data/light_motion.json"
static var _clip: Dictionary
static var _defaults := {}


static func register(item: Dictionary) -> void:
	if str(item.name).begins_with("Sword light "):
		_defaults[item.name] = item.beats.duplicate(true)


static func supports(item: Dictionary) -> bool:
	var name := str(item.get("name", ""))
	if not _defaults.has(name):
		return false
	var original: Array = _defaults[name]
	var beats: Array = item.beats
	if beats.size() != 3 or not beats[1].hit or float(beats[1].at) <= 0.0:
		return false
	for i in 3:
		if beats[i].pose != original[i].pose or beats[i].hit != original[i].hit or beats[i].type != original[i].type:
			return false
	return true


static func sample(item: Dictionary, t: float, pose: Dictionary) -> void:
	if _clip.is_empty():
		_clip = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var index := int(str(item.name).right(1))
	var hit := float(item.beats[1].at)
	var end := float(item.beats[-1].at) + float(item.recover)
	var phase := clampf(t / hit, 0.0, 1.0)
	var tail := maxf(0.001, end - hit)
	var recovery := clampf((t - hit) / tail, 0.0, 1.0)
	var from := float(_clip.contacts[index - 1])
	var to := float(_clip.contacts[index])
	var previous: Dictionary = item.get("_from", {})
	var prior := int(previous.get("light_index", 0))
	var connected := prior == index - 1 and index > 1
	var looping := prior == 4 and index == 1
	# Continue past a hit for a single tap. For a late second click, enter
	# the next section at the frame the previous follow-through reached.
	if connected:
		from = maxf(from, float(previous.motion_frame))
	var frame := lerpf(from, to, phase)
	var carry := 12.0 if index == 4 else 5.0
	if t > hit:
		frame += minf((t - hit) * 100.0, carry)
	var low := floori(frame)
	var high := mini(low + 1, _clip.frames.size() - 1)
	# Start settling as soon as the unchained follow-through runs out.
	# Waiting a fixed share of recovery gave long Studio tails a second freeze.
	var release := minf(0.28, carry / (100.0 * tail))
	var weight := 1.0 - smoothstep(release, 1.0, recovery)
	var enter := smoothstep(0.0, 0.34, phase)
	if connected or looping:
		weight *= lerpf(float(previous.motion_weight), 1.0, enter)
	else:
		weight *= enter
	pose.motion_weight = weight
	pose.motion_frame = frame
	pose.phase = phase + recovery
	pose.light_index = index
	for k in _clip.channels.size():
		var key: String = _clip.channels[k]
		var value := lerpf(float(_clip.frames[low][k]), float(_clip.frames[high][k]), frame - low)
		if key in ["crouch", "sway", "drive", "lift_l", "pass_l", "lift_r", "pass_r"]:
			value *= 0.01
		# On a held chain the last hit can feed light one again. Keep the
		# outgoing hand position and blend into the new windup instead of
		# passing through idle for a single frame.
		if key in ["twist", "pelvis", "bend", "lean", "crouch", "sway", "head", "drive"]:
			value *= weight
			if looping:
				value = lerpf(float(previous[key]), value, enter)
			elif not connected:
				value += float(previous.get(key, 0.0)) * (1.0 - enter)
		elif looping:
			value = lerpf(float(previous[key]), value, enter)
		pose[key] = value
	pose.hip_lead = pose.pelvis - pose.twist * 0.25
	pose.forward = float(item.beats[1].pose.forward) * smoothstep(0.05, 1.0, phase)
	if index == 4:
		pose.spin_y = smoothstep(0.09, 0.96, phase)
		pose.height = 0.045 * sin(PI * clampf((phase - 0.26) / 0.52, 0.0, 1.0))


## Targets relative to the two shoulders adapt to limb lengths and torso shape.
static func arms(modifier, sk: Skeleton3D, axes: Basis, pose: Dictionary, visual: Node3D, torso: Basis) -> void:
	var weight := float(pose.motion_weight)
	if weight <= 0.0:
		return
	# Raise or lower the arc near contact. Resetting or changing target
	# must not affect the root, animation clock, or hit-test dimensions.
	var correction := 0.0
	if is_finite(modifier.focus_y):
		var height: float = (modifier.focus_y - visual.global_position.y) / modifier.base.basis.x.length()
		var forward := 1.0 - smoothstep(12.0, 72.0, absf(float(pose.yaw)))
		correction = clampf(height - 1.10, -0.6, 0.78) * forward
	for side in ["Right", "Left"]:
		var right: bool = side == "Right"
		var upper := sk.find_bone(side + "UpperArm")
		var lower := sk.find_bone(side + "LowerArm")
		var hand := sk.find_bone(side + "Hand")
		var a := sk.get_bone_global_pose(upper)
		var b := sk.get_bone_global_pose(lower)
		var c := sk.get_bone_global_pose(hand)
		var reach := a.origin.distance_to(b.origin) + b.origin.distance_to(c.origin)
		var offset := Vector3(pose.rx, pose.ry, pose.rz) if right else Vector3(pose.lx, pose.ly, pose.lz)
		if right:
			offset.y += correction * 34.0
		# Let the shoulder blade travel on the ribs before solving the elbow.
		# The wrist still aims at the authored target, independent of the shrug.
		var goal := a.origin + axes * offset * (reach / 49.0)
		var chest := axes * torso
		_shoulder(sk, sk.find_bone(side + "Shoulder"), chest,
				torso.transposed() * offset.normalized(), -1.0 if right else 1.0, weight)
		var pole := axes * Vector3(-0.88 if right else 1.0, -1.0, -0.4)
		modifier._two_bone(sk, side + "UpperArm", side + "LowerArm", side + "Hand", goal, pole)
		if right and visual.get("sword_hand"):
			var socket: Transform3D = visual.sword_hand.socket
			var direction := Basis(Vector3.UP, deg_to_rad(pose.yaw)) * Basis(Vector3.RIGHT, -deg_to_rad(pose.pitch + correction * 44.0))
			var palm := direction * Basis(Vector3.BACK, deg_to_rad(pose.roll)) * Basis(Vector3.DOWN, Vector3.BACK, Vector3.LEFT)
			var wrist := sk.get_bone_global_pose(hand)
			wrist.basis = axes * palm * socket.basis.transposed()
			sk.set_bone_global_pose(hand, wrist)
		if weight < 1.0:
			var solved := [sk.get_bone_global_pose(upper), sk.get_bone_global_pose(lower), sk.get_bone_global_pose(hand)]
			var original := [a, b, c]
			var indices := [upper, lower, hand]
			for i in 3:
				var blended := sk.get_bone_global_pose(indices[i])
				blended.basis = original[i].basis.slerp(solved[i].basis, weight)
				sk.set_bone_global_pose(indices[i], blended)

## Reach across the body with the clavicle, lift it on the upswing and
## let it drop as the arm passes the waist. Both sides follow the same rule.
static func _shoulder(sk: Skeleton3D, index: int, chest: Basis, aim: Vector3,
		side: float, weight: float) -> void:
	if index < 0:
		return
	var reach := clampf(aim.z - side * aim.x * 0.45, -0.55, 1.0)
	var lift := smoothstep(-0.35, 0.85, aim.y)
	var yaw := Basis(Vector3.UP, -side * weight * deg_to_rad(14.0) * reach)
	var roll := Basis(Vector3.BACK, side * weight * deg_to_rad(lerpf(-4.0, 18.0, lift)))
	var shoulder := sk.get_bone_global_pose(index)
	shoulder.basis = chest * yaw * roll * chest.transposed() * shoulder.basis
	sk.set_bone_global_pose(index, shoulder)
