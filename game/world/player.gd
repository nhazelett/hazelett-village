extends CharacterBody3D

const Movement = preload("res://world/movement.gd")
const Sounds = preload("res://world/camp_sounds.gd")
const Orbit = preload("res://world/orbit_camera.gd")
const COLORS := [Color("#cf674d"), Color("#5598cc"), Color("#80ae71"), Color("#dfb95a")]

var color: Color
var stable_id: String
var player_name: String
var slot: int
var peer_id: int
var _from_position: Vector3
var _to_position: Vector3
var _from_yaw := 0.0
var _to_yaw := 0.0
var _blend := 1.0
var orbit: Orbit
var controls_enabled := true
var step_distance := 0.0
var last_step_position: Vector3
var step_index := 0


func configure(data: Dictionary) -> void:
	slot = data.slot
	peer_id = data.peer
	player_name = data.display_name
	stable_id = "local-%d" % slot
	name = stable_id
	set_multiplayer_authority(peer_id)
	position = data.start
	rotation.y = data.yaw
	_from_yaw = rotation.y
	_to_yaw = rotation.y
	last_step_position = position
	_from_position = position
	_to_position = position
	var material := StandardMaterial3D.new()
	color = Color.from_string(data.color, COLORS[slot - 1])
	material.albedo_color = color
	$Capsule.material_override = material
	$Name.text = player_name


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		$Footstep.stream = Sounds.footstep()
	if NetTransport.is_local_player(peer_id):
		add_to_group("local_player")
		orbit = Orbit.new()
		add_child(orbit)
		orbit.setup(self)


func _unhandled_input(event: InputEvent) -> void:
	if orbit and controls_enabled and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		orbit.rotate_view(event.screen_relative)


func _physics_process(delta: float) -> void:
	if not orbit:
		_footfalls(false)
		return
	var direction := Vector2.ZERO
	if controls_enabled:
		direction = Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_back")
	var heading := Vector3(direction.x, 0.0, direction.y).rotated(Vector3.UP, orbit.yaw)
	var speed := Movement.RUN if Input.is_action_pressed("run") else Movement.WALK
	velocity.x = heading.x * speed
	velocity.z = heading.z * speed
	if controls_enabled and is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = Movement.JUMP
	else:
		velocity.y = maxf(-Movement.FALL_LIMIT, velocity.y - Movement.GRAVITY * delta)
	if heading.length_squared() > 0.0001:
		var facing := atan2(-heading.x, -heading.z)
		rotation.y = lerp_angle(rotation.y, facing, 1.0 - exp(-14.0 * delta))
	move_and_slide()
	position.x = clampf(position.x, -Movement.EDGE, Movement.EDGE)
	position.z = clampf(position.z, -Movement.EDGE, Movement.EDGE)
	orbit.follow(self)
	_footfalls(true)


func _footfalls(local: bool) -> void:
	if not $Footstep.stream:
		return
	var stride := Vector2(position.x - last_step_position.x, position.z - last_step_position.z).length()
	last_step_position = position
	step_distance += minf(stride, 0.25)
	if step_distance < 1.6:
		return
	step_distance = 0.0
	if local:
		if not is_on_floor():
			return
	else:
		var query := PhysicsRayQueryParameters3D.create(global_position, global_position - Vector3.UP * 1.04, 1)
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			return
	step_index += 1
	$Footstep.pitch_scale = 0.95 + 0.09 * sin(step_index * 2.4 + slot)
	$Footstep.play()


func _process(delta: float) -> void:
	if NetTransport.is_local_player(peer_id) or _blend >= 1.0:
		return
	_blend = minf(_blend + delta / NetTransport.SEND_INTERVAL, 1.0)
	position = _from_position.lerp(_to_position, _blend)
	rotation.y = lerp_angle(_from_yaw, _to_yaw, _blend)


func receive_pose(next: Vector3, angle: float) -> void:
	_from_position = position
	_from_yaw = rotation.y
	_to_position = next
	_to_yaw = angle
	_blend = 0.0


func correct_pose(next: Vector3, angle: float) -> void:
	position = next
	rotation.y = angle
	velocity = Vector3.ZERO
