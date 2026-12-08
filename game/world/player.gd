extends CharacterBody3D

const SPEED := 4.0
const JUMP_SPEED := 5.5
const COLORS := [Color("#cf674d"), Color("#5598cc"), Color("#80ae71"), Color("#dfb95a")]

var stable_id: String
var player_name: String
var slot: int
var peer_id: int
var _from_position: Vector3
var _to_position: Vector3
var _from_yaw := 0.0
var _to_yaw := 0.0
var _blend := 1.0


func configure(data: Dictionary) -> void:
	slot = data.slot
	peer_id = data.peer
	player_name = data.display_name
	stable_id = "local-%d" % slot
	name = stable_id
	set_multiplayer_authority(peer_id)
	position = data.start
	_from_position = position
	_to_position = position
	var material := StandardMaterial3D.new()
	material.albedo_color = COLORS[slot - 1]
	$Capsule.material_override = material
	$Name.text = player_name


func _physics_process(delta: float) -> void:
	if not NetTransport.is_local_player(peer_id):
		return
	var direction := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_back")
	velocity.x = direction.x * SPEED
	velocity.z = direction.y * SPEED
	if is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_SPEED
	else:
		velocity.y -= 16.0 * delta
	if direction.length_squared() > 0.0:
		rotation.y = atan2(-direction.x, -direction.y)
	move_and_slide()
	position.x = clampf(position.x, -11.0, 11.0)
	position.z = clampf(position.z, -11.0, 11.0)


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
