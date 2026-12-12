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
var _knee_from := {}
var _knees := {}


func reset() -> void:
	_index = 0
	_start.clear()
	_last.clear()
	_knee_from.clear()
	_knees.clear()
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
	var pivot := flat * sk.get_bone_global_pose(sk.find_bone("Hips")).origin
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
		_knee_from = _knees.duplicate()
		_landed.clear()
	var delta := actor.origin - _origin
	var stride := delta.dot(axes.z) / size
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
		var angle := _turn_angle(phase, lead) if index == 4 else 0.0
		var goal: Transform3D
		if _landed.has(side):
			goal = _landed[side]
		elif index < 4 and not lead:
			goal = _push_off(_start[side], rest, axes, size, actor.origin, phase)
		else:
			goal = _step(_start[side], rest, axes, size, sign_x, delta, stride, pose, lead, pivot, angle, lift_y)
		if phase >= 1.0 and not _landed.has(side):
			_landed[side] = goal
		# Carry the supporting knee across the handoff. During the turn,
		# draw the knees forward under the chest as the boots tuck in.
		var pole := Vector3((0.24 if lead else 0.49) * sign_x, 0, 1)
		if _knee_from.has(side):
			pole = Vector3(_knee_from[side]).lerp(pole, smoothstep(0.0, 0.34, phase))
		if index == 4:
			pole.x = lerpf(pole.x, 0.07 * sign_x, _tuck(phase))
		var knee := flat.basis.inverse() * axes * pole
		if phase > 1.0:
			# An unqueued attack gathers the rear foot, then the front.
			var settle := smoothstep(1.48, 2.0, phase) if lead else smoothstep(1.08, 1.60, phase)
			var lift := minf(0.075 * size, goal.origin.distance_to(idle.origin) * 0.32)
			goal = goal.interpolate_with(idle, settle)
			goal.origin += axes.y * (sin(PI * settle) * lift)
			var thigh := sk.get_bone_global_pose(sk.find_bone(side + "UpperLeg")).origin
			var shin := sk.get_bone_global_pose(sk.find_bone(side + "LowerLeg")).origin
			knee = knee.lerp((shin - thigh).normalized(), settle)
		_knees[side] = axes.inverse() * flat.basis * knee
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


static func _tuck(phase: float) -> float:
	return smoothstep(0.13, 0.44, phase) * (1.0 - smoothstep(0.59, 0.84, phase))


# A full rotation needs an unwrapped angle. Interpolating two transforms
# instead would switch to the shortest arc halfway through the jump.
static func _turn_angle(phase: float, lead: bool) -> float:
	return TAU * (smoothstep(0.09, 0.81, phase) if lead else smoothstep(0.195, 0.94, phase))


func _step(start: Transform3D, rest: Transform3D, axes: Basis, size: float, sign_x: float,
		delta: Vector3, stride: float, pose: Dictionary, lead: bool,
		pivot: Vector3, angle: float, lift_y: Vector3) -> Transform3D:
	var finish := _index == 4
	var phase := float(pose.phase)
	var left := sign_x > 0.0
	var lift := float(pose.lift_l if left else pose.lift_r)
	var swing := float(pose.pass_l if left else pose.pass_r)
	# If we run out of room, the second step opens to the side and back.
	# The third can then drive off this foot rather than marching on the spot.
	var retreat := 0.0
	if _index == 2:
		retreat = 1.0 - smoothstep(0.17, 0.39, stride)
	var reach := 0.31 if _index == 1 else 0.35
	if not lead:
		reach = -0.21
	elif _index == 2:
		reach = lerpf(0.30, -0.18, retreat)
	var spread := (0.11 if lead else 0.085) + 0.05 * retreat
	var landing := rest
	landing.origin += axes * Vector3(spread * sign_x, 0, reach) * size
	landing.basis = Basis(axes.y, sign_x * (0.10 + retreat * 0.49)) * rest.basis
	var progress := smoothstep(0.02, 0.91, phase)
	if finish:
		# Split take-off and touchdown across the turn. Let the back foot
		# stay on its plant while the forward knee comes up.
		progress = smoothstep(0.05, 0.82, phase) if lead else smoothstep(0.23, 0.95, phase)
	start.origin += delta * smoothstep(0.0, 0.35, phase)
	var foot := start.interpolate_with(landing, progress)
	foot.origin += (axes.y * lift + axes.z * swing) * size
	foot.basis = Basis(axes.x, minf(lift * (3.6 if finish else 2.0), 0.60)) * foot.basis
	if finish:
		var rotate := Basis(axes.y, angle)
		var offset := foot.origin - pivot
		offset -= offset.slide(axes.y) * (0.32 * _tuck(phase))
		foot.origin = pivot + rotate * offset + lift_y
		foot.basis = rotate * foot.basis
	return foot
