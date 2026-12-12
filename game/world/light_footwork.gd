extends RefCounted
## Live lights alternate the leading leg. Keep plants in world space so a
## shorter step at a close target doesn't pull the supporting boot forward.

# Settler's shared bind mesh. The sole sits 4 mm below the model origin.
const SOLE_OFFSET := 0.004
const TOE_FORWARD := 0.231
const ANKLE_HEIGHT := 0.090

var _index := 0
var _origin := Vector3.ZERO
var _start := {}
var _last := {}
var _landed := {}


func reset() -> void:
	_index = 0
	_start.clear()
	_last.clear()
	_landed.clear()


func apply(modifier, sk: Skeleton3D, feet: Dictionary, pose: Dictionary) -> bool:
	var index := int(pose.get("light_index", 0))
	if not modifier.body_travel or index < 1 or index > 4 or feet.size() != 2:
		if _index != 0:
			reset()
		return false
	var phase := float(pose.phase)
	var model: Node3D = modifier.model
	var actor := model.get_parent_node_3d().global_transform
	var base: Transform3D = modifier.base
	# Model.transform is committed after the bone pass. Solve against this
	# frame's yaw and lift rather than the previous frame's model transform.
	var rig_in_model := model.global_transform.affine_inverse() * sk.global_transform
	var flat := actor * base * rig_in_model
	var pivot := flat * sk.get_bone_global_rest(sk.find_bone("Hips")).origin
	var spin := Basis(actor.basis.y.normalized(), TAU * float(pose.get("spin_y", 0.0)))
	var lift_y := actor.basis.y * float(pose.get("height", 0.0))
	var turn := Transform3D(spin, pivot - spin * pivot + lift_y)
	var world := turn * flat
	var to_rig := world.affine_inverse()
	var axes := actor.basis.orthonormalized()
	var size := base.basis.x.length()
	if index != _index:
		_index = index
		_origin = actor.origin
		_start = _last.duplicate()
		_landed.clear()
	var delta := actor.origin - _origin
	for side: String in feet:
		var ankle := sk.find_bone(side + "Foot")
		var sign_x := 1.0 if side == "Left" else -1.0
		var lead := (side == "Right") == (index % 2 == 1)
		var animated: Transform3D = feet[side]
		var idle := (flat * animated).orthonormalized()
		# Idle already staggers the ankles by 41 cm. Land relative to the
		# level bind stance, otherwise the right leg never passes the left.
		var rest := (flat * sk.get_bone_global_rest(ankle)).orthonormalized()
		rest.origin += axes.y * SOLE_OFFSET * size
		if not _start.has(side):
			_start[side] = idle
		var goal: Transform3D
		if _landed.has(side):
			goal = _landed[side]
		elif index < 4 and not lead:
			goal = _push_off(_start[side], rest, axes, size, actor.origin, phase)
		else:
			goal = _step(_start[side], rest, axes, size, sign_x, delta, phase, lead, turn)
		if phase >= 1.0 and not _landed.has(side):
			_landed[side] = goal
		# If the next light wasn't queued, gather the rear foot first, then
		# settle the front one. A queued light instead inherits the live pair.
		var knee := flat.basis.inverse() * axes * Vector3(0.23 * sign_x, 0, 1)
		if phase > 1.0:
			var settle := smoothstep(1.48, 2.0, phase) if lead else smoothstep(1.08, 1.60, phase)
			var lift := minf(0.075 * size, goal.origin.distance_to(idle.origin) * 0.32)
			goal = goal.interpolate_with(idle, settle)
			goal.origin += axes.y * (sin(PI * settle) * lift)
			var thigh := sk.get_bone_global_pose(sk.find_bone(side + "UpperLeg")).origin
			var shin := sk.get_bone_global_pose(sk.find_bone(side + "LowerLeg")).origin
			knee = knee.lerp((shin - thigh).normalized(), settle)
		modifier._two_bone(sk, side + "UpperLeg", side + "LowerLeg", side + "Foot",
				to_rig * goal.origin, knee)
		var foot := sk.get_bone_global_pose(ankle)
		foot.basis = (to_rig.basis * goal.basis).orthonormalized()
		sk.set_bone_global_pose(ankle, foot)
		# On a long assist the IK may have reached the leg's limit. Pass on
		# the actual endpoint rather than a target the foot never reached.
		_last[side] = (world * foot).orthonormalized()
	return true


func _push_off(plant: Transform3D, rest: Transform3D, axes: Basis,
		size: float, root: Vector3, phase: float) -> Transform3D:
	# A late input can catch the new support foot mid-recovery. Set it
	# down without snapping its heading or moving its horizontal plant.
	var heading := (plant.basis * rest.basis.inverse() * axes.z).slide(axes.y).normalized()
	if heading.is_zero_approx():
		heading = axes.z
	var level := Basis(axes.y, axes.z.signed_angle_to(heading, axes.y)) * rest.basis
	var settle := smoothstep(0.0, 0.27, phase)
	plant.basis = plant.basis.slerp(level, settle)
	plant.origin.y = lerpf(plant.origin.y, rest.origin.y, settle)
	# Roll onto the ball of the trailing boot. Keep its pivot fixed.
	var lag := (root - plant.origin).dot(axes.z) / size
	var roll := Basis(axes.y.cross(heading), 0.58 * settle * smoothstep(0.17, 0.46, lag))
	var toe := (heading * TOE_FORWARD - axes.y * ANKLE_HEIGHT) * size
	return Transform3D(roll * plant.basis, plant.origin + toe - roll * toe)


func _step(start: Transform3D, rest: Transform3D, axes: Basis, size: float, sign_x: float,
		delta: Vector3, phase: float, lead: bool, turn: Transform3D) -> Transform3D:
	var finish := _index == 4
	var reach := 0.15 + 0.09 * smoothstep(0.02, 0.36, delta.length() / size)
	var landing := rest
	landing.origin += axes * Vector3(0.085 * sign_x, 0, reach if lead else -0.16) * size
	landing.basis = Basis(axes.y, sign_x * 0.13) * rest.basis
	# Carry the airborne leg with the moving root, independent of step length.
	start.origin += delta * smoothstep(0.0, 0.3, phase)
	var progress := smoothstep(0.1, 0.89, phase) if finish else smoothstep(0.0, 1.0, phase)
	var foot := start.interpolate_with(landing, progress)
	var arc := sin(PI * progress)
	var height := 0.11 if _index == 3 else 0.08
	if finish:
		height = 0.15 if lead else 0.09
		foot.origin += axes.z * (0.08 if lead else -0.10) * arc * size
	foot.origin += axes.y * height * arc * size
	foot.basis = Basis(axes.x, (0.39 if finish else 0.21) * arc) * foot.basis
	if finish:
		# Both feet leave the floor during the turn. Catch the lead foot on
		# landing while the torso completes the last few degrees of rotation.
		var contact := smoothstep(0.76, 0.90, phase) if lead else smoothstep(0.82, 1.0, phase)
		var airborne := smoothstep(0.04, 0.18, phase) * (1.0 - contact)
		foot = foot.interpolate_with(turn * foot, airborne)
	return foot
