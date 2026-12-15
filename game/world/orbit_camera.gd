extends Node3D

const LENGTH := 4.0 # Nick feel lab 2026-12-11
const MIN_DISTANCE := 1.15
const CAMERA_BLOCKERS := 4
const RADIUS := 0.23
const LOOK_AHEAD := 0.85
const RETRACT_RATE := 12.0
const EXTEND_RATE := 5.0
# Over-the-shoulder framing (Nick 2026-12-10): the reticle sits beside the
# head, not on it. h_offset slides the view without moving the camera, so the
# boom, collision and aim ray math stay the same.
const SHOULDER := 1.2
const Feel = preload("res://world/feel.gd")

var yaw := 0.0
var pitch := -0.13
var camera := Camera3D.new()
# Hear the world from the character, not the camera (Nick 2026-12-10).
var listener := AudioListener3D.new()
var _distance := LENGTH
var _build_eye := false
var _indoors := false
var _shoulder_room := INF
var _shake := 0.0 # C2/C4 camera punch, metres; fades out quickly
var _sweep := PhysicsShapeQueryParameters3D.new()


func setup(body: CharacterBody3D) -> void:
	top_level = true
	yaw = body.rotation.y + 0.43
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	_sweep.shape = sphere
	_sweep.collision_mask = CAMERA_BLOCKERS
	camera.near = 0.07
	camera.fov = 66.0
	add_child(camera)
	camera.make_current()
	add_child(listener)
	listener.make_current()
	global_position = body.global_position + Vector3.UP * 0.58
	rotation.y = yaw
	_place_camera(Vector3.BACK.rotated(Vector3.RIGHT, pitch) * LENGTH)


func rotate_view(motion: Vector2) -> void:
	var gain := .0028*float(Preferences.values.sensitivity)
	yaw = wrapf(yaw - motion.x * gain, -PI, PI)
	pitch = clampf(pitch + motion.y * gain * (1 if Preferences.values.invert_y else -1), -1.12, 1.49)


func follow(body: CharacterBody3D, delta: float) -> void:
	# Feel lab (F7) can change these while Nick plays; defaults in feel.json.
	var length := Feel.number("camera","distance",LENGTH)
	camera.fov = Feel.number("camera","fov",66.0)
	global_position = body.global_position + Vector3.UP * Feel.number("camera","height",0.58)
	rotation.y = yaw
	# At a steep angle a third-person boom runs into the floor. Sight along
	# the player's eye line so a ceiling can be picked from either side.
	var building: bool = body.get("building") == true
	var direction := Vector3.BACK.rotated(Vector3.RIGHT, pitch)
	var clearance := _clear_distance(direction * (length + LOOK_AHEAD))
	var target := clampf(clearance - LOOK_AHEAD, 0.0, length)
	# Both views measure the same boom. Previously a wall 2.4 m behind us
	# could alternate between 2.4 and 1.55 m, switching views every few frames.
	# Under a low roof the raised boom would hit the ceiling and swap to
	# a side or front view. Stay on the player's heading through the doorway.
	var roof := _clear_distance(Vector3.UP * 1.45) if target < 2.35 or _indoors else INF
	if _indoors:
		_indoors = roof < 1.4 and target < 2.35
	else:
		_indoors = roof < MIN_DISTANCE and target < 1.4
	if not building:
		_build_eye = false
		_shoulder_room = INF
	elif _build_eye:
		_build_eye = pitch > .30 or target < minf(2.35, length)
	else:
		_build_eye = pitch > .38 or target < minf(2.0, length)
	var eye: bool = _indoors or _build_eye or (not building and (Input.is_action_pressed("build_pickup") or pitch > .54) and (pitch > .38 or _distance < 2.0))
	for node_name in ["Settler","Name"]:
		var visual := body.get_node_or_null(NodePath(node_name)) as Node3D
		if visual:
			visual.visible = not eye
	if eye:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		camera.position = Vector3.ZERO
		camera.rotation = Vector3(pitch,0,0)
		RenderingServer.global_shader_parameter_set("orbit_pivot", global_position)
		_distance = target if building or _indoors else minf(clearance, length)
		return
	var rate := RETRACT_RATE if target < _distance else EXTEND_RATE
	_distance = minf(lerpf(_distance, target, 1.0 - exp(-rate * delta)), clearance)
	var offset := direction * _distance
	if _distance < MIN_DISTANCE * 3.0:
		# Rise gradually as the boom retracts, even when the mouse is aimed up.
		# In a tight corner, finish the orbit above the capsule at its minimum radius.
		offset.y += MIN_DISTANCE * (1.0 - smoothstep(0.0, MIN_DISTANCE * 3.0, _distance))
		if offset.z < MIN_DISTANCE:
			var min_y := sqrt(MIN_DISTANCE * MIN_DISTANCE - offset.z * offset.z)
			offset.y = maxf(offset.y, min_y)
		var available := _clear_distance(offset)
		if available < offset.length() - 0.001:
			offset = offset.normalized() * available
			if available < MIN_DISTANCE:
				# A lip can obstruct the raised position. Check the previous
				# viewing direction and open sides before placing the camera.
				offset = Vector3.UP * MIN_DISTANCE
				for axis: Vector3 in [camera.position.normalized(), Vector3.UP, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
					var alternate := axis * MIN_DISTANCE
					if _clear_distance(alternate) >= MIN_DISTANCE - 0.001:
						offset = alternate
						break
	_place_camera(offset)
	camera.h_offset = Feel.number("camera","shoulder",SHOULDER) * smoothstep(MIN_DISTANCE, length * 0.6, _distance)
	if building and absf(camera.h_offset) > .001:
		# A clear boom alone doesn't ensure the shoulder is on this side of a wall.
		var side := Vector3.RIGHT * camera.h_offset
		var room := _clear_distance(side, offset)
		# Never ease through timber. Let the shoulder slide back out like the boom.
		if room < _shoulder_room:
			_shoulder_room = room
		else:
			_shoulder_room = lerpf(_shoulder_room, room, 1.0-exp(-EXTEND_RATE*delta))
		camera.h_offset = signf(camera.h_offset) * _shoulder_room
	camera.v_offset = 0.0
	if _shake > 0.001:
		camera.h_offset += randf_range(-1.0, 1.0) * _shake
		camera.v_offset = randf_range(-1.0, 1.0) * _shake
		_shake = move_toward(_shake, 0.0, delta * maxf(_shake * 9.0, 0.2))


## A short camera punch (hits, chops). Bigger kicks replace smaller ones.
func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _clear_distance(local_offset: Vector3, start := Vector3.ZERO) -> float:
	_sweep.transform = Transform3D(Basis.IDENTITY, to_global(start))
	_sweep.motion = global_basis * local_offset
	var fractions := get_world_3d().direct_space_state.cast_motion(_sweep)
	return local_offset.length() * fractions[0]


func _place_camera(offset: Vector3) -> void:
	camera.position = offset
	var horizontal := Vector2(offset.x, offset.z).length()
	camera.rotation = Vector3(-atan2(offset.y, horizontal), atan2(offset.x, offset.z), 0)
	if camera.current:
		RenderingServer.global_shader_parameter_set("orbit_pivot", global_position)
