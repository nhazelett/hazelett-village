extends CharacterBody3D

const Movement = preload("res://world/movement.gd")
const Sounds = preload("res://world/camp_sounds.gd")
const Orbit = preload("res://world/orbit_camera.gd")
const Slots = preload("res://network/player_slots.gd")

signal performed(action: String)
var color: Color
var stable_id: String
var player_name: String
var requested_color := 0
var look := {}
var first_visit := false
var world_stamp := ""
var slot: int
var peer_id: int
const PoseBuffer = preload("res://network/pose_buffer.gd")
var _poses := PoseBuffer.new()
var orbit: Orbit
var controls_enabled := true
var building := false
var speaker_input_until := -1
var door_target := ""
var gather_input := preload("res://world/gather_input.gd").new()
var gather_target := ""
var _next_target_scan := 0
var step_distance := 0.0
var last_step_position: Vector3
var step_index := 0
var _remote_velocity := Vector3.ZERO
var _floor_probe := PhysicsRayQueryParameters3D.new()
const Feel = preload("res://world/feel.gd")
## C1 dodges. in_combat is set by lock-on (C4): then Space dodges instead of jumping.
var in_combat := false
var dodging: StringName = &"" # &"sidestep" or &"roll" while one is moving the body
var _dodge_left := 0.0
var _dodge_ready := 0.0
var _dodge_velocity := Vector3.ZERO
var _step_left := 0.0 # C2: stepping to striking distance
var _step_velocity := Vector3.ZERO
var _safe_until := 0.0
var _clock := 0.0
var downed := false
var _down_fall := ""
var motion_revision := 0
var respawn_at := Vector3.INF
var _practice_vitals := preload("res://world/vitals.gd").new()


func configure(data: Dictionary) -> void:
	slot = data.slot
	peer_id = data.peer
	player_name = data.display_name
	stable_id = data.get("stable_id", "local-%d" % slot)
	name = stable_id
	set_multiplayer_authority(peer_id)
	position = data.start
	rotation.y = data.yaw
	last_step_position = position
	look = data.get("look",{})
	requested_color = data.get("preferred",0)
	first_visit = data.get("welcome",false)
	world_stamp = data.get("world_stamp","")
	color = Color.from_string(data.color, Slots.color_for(slot))
	$Name.modulate = color.lightened(.22)
	$Name.text = player_name


func apply_card(label: String,shade: int,requested: int, appearance := {}) -> void:
	look = appearance
	player_name = label
	color = Slots.color_for(shade)
	requested_color = requested
	$Name.text = label
	$Name.modulate = color.lightened(.22)
	if is_node_ready():
		$Settler.set_shape(look)
		$Settler.tint_clothing(color)

func _ready() -> void:
	$Settler.set_shape(look)
	$Settler.tint_clothing(color)
	$Settler.set_downed(downed,_down_fall,true)
	_floor_probe.collision_mask = 1
	if DisplayServer.get_name() != "headless":
		$Footstep.stream = Sounds.footstep()
	if downed and not NetTransport.is_local_player(peer_id):
		$Name.text = player_name+" · Downed"
	if NetTransport.is_local_player(peer_id):
		add_to_group("local_player")
		orbit = Orbit.new()
		add_child(orbit)
		orbit.setup(self)


func _unhandled_input(event: InputEvent) -> void:
	if orbit and (controls_enabled or downed) and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		orbit.rotate_view(event.screen_relative)


func _physics_process(delta: float) -> void:
	if not orbit:
		# Remote bodies interpolate instead of calling move_and_slide(). Probe the
		# floor locally so standing on a boulder also counts as grounded.
		_floor_probe.from = global_position
		_floor_probe.to = global_position - Vector3.UP * (Movement.HALF_HEIGHT + 0.12)
		var grounded := not get_world_3d().direct_space_state.intersect_ray(_floor_probe).is_empty()
		$Settler.update_motion(_remote_velocity, grounded, delta)
		_footfalls(grounded)
		return
	_clock += delta
	_practice_vitals.tick(delta)
	var using_help := false
	if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
		using_help = NetTransport.combat.input_tick(self,delta)
	if downed:
		velocity = Vector3.ZERO
		orbit.follow(self,delta)
		$Settler.update_motion(Vector3.ZERO,true,delta)
		return
	var direction := Vector2.ZERO
	if controls_enabled:
		direction = Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_back")
		if not building and not using_help and Engine.get_physics_frames() > speaker_input_until:
			if not door_target.is_empty() and Input.is_action_just_pressed("gather_once"):
				NetTransport.build("door","",position,0,door_target)
				performed.emit("gather_once")
			else:
				_gather_input(direction != Vector2.ZERO or Input.is_action_just_pressed("jump"))
	var heading := Vector3(direction.x, 0.0, direction.y).rotated(Vector3.UP, orbit.yaw)
	if direction != Vector2.ZERO and $Settler.action in [Feel.clip("chop"), Feel.clip("mine")]:
		$Settler.release_action()
	var speed := Movement.sprint_speed() if Input.is_action_pressed("run") else Movement.jog_speed()
	speed *= Movement.surface_speed(position)
	velocity.x = heading.x * speed
	velocity.z = heading.z * speed
	var dodge_key := Input.is_action_just_pressed("dodge") or (in_combat and Input.is_action_just_pressed("jump")) or shift_ctrl_dodge()
	if controls_enabled and is_on_floor() and dodge_key and dodging == &"" and _clock >= _dodge_ready:
		start_dodge(heading, Input.is_action_pressed("run"))
	if _step_left > 0.0:
		_step_left -= delta
		if direction == Vector2.ZERO and dodging == &"":
			velocity.x = _step_velocity.x
			velocity.z = _step_velocity.z
	if dodging != &"":
		_dodge_left -= delta
		velocity.x = _dodge_velocity.x
		velocity.z = _dodge_velocity.z
		if _dodge_left <= 0.0:
			_dodge_ready = _clock + float(Feel.get_value(String(dodging), "cooldown"))
			dodging = &""
	if controls_enabled and is_on_floor() and Input.is_action_just_pressed("jump") and not in_combat and dodging == &"":
		velocity.y = Movement.JUMP
		performed.emit("jump")
	else:
		velocity.y = maxf(-Movement.FALL_LIMIT, velocity.y - Movement.GRAVITY * delta)
	if heading.length_squared() > 0.0001 and dodging == &"":
		var facing := atan2(-heading.x, -heading.z)
		rotation.y = lerp_angle(rotation.y, facing, 1.0 - exp(-float(Feel.get_value("turn_speed")) * delta))
	var before := position
	move_and_slide()
	if direction!=Vector2.ZERO and Vector2(position.x-before.x,position.z-before.z).length_squared()>.000001:
		performed.emit("walk")
		if Input.is_action_pressed("run"):
			performed.emit("run")
	position.x = clampf(position.x, -Movement.EDGE, Movement.EDGE)
	position.z = clampf(position.z, -Movement.EDGE, Movement.EDGE)
	orbit.follow(self, delta)
	$Settler.update_motion(get_real_velocity(), is_on_floor(), delta)
	_footfalls(is_on_floor())


## Nick 2026-12-11: Shift+Ctrl dodges (a roll, since Shift is held), in either
## press order. C still works. Ctrl alone stays free for lock-on (C4).
static func shift_ctrl_dodge() -> bool:
	return (Input.is_action_just_pressed("dodge_chord") and Input.is_action_pressed("run")) \
		or (Input.is_action_just_pressed("run") and Input.is_action_pressed("dodge_chord"))


## C1: Space (or C) sidesteps; with Shift held it rolls. The direction is the
## one you're pressing, or straight back when you press nothing. A sidestep
## keeps you facing forward; a roll turns you into it.
var _lift_tween: Tween

func start_dodge(heading: Vector3, roll: bool) -> bool:
	var kind := &"roll" if roll else &"sidestep"
	if downed or dodging!=&"" or _clock<_dodge_ready or not heading.is_finite():
		return false
	if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
		if not NetTransport.combat.begin_dodge(self,heading,roll):
			return false
	elif not _practice_vitals.spend(String(kind)):
		return false
	var way := heading.normalized() if heading.length_squared() > 0.0001 else Vector3.BACK.rotated(Vector3.UP, rotation.y)
	var seconds := float(Feel.get_value(String(kind), "seconds"))
	dodging = kind
	_dodge_left = seconds
	_dodge_velocity = way * float(Feel.get_value(String(kind), "metres")) / seconds
	_safe_until = _clock + float(Feel.get_value(String(kind), "safe_seconds"))
	if roll:
		rotation.y = atan2(-way.x, -way.z)
	cancel_gather()
	show_dodge(String(kind))
	performed.emit(String(kind))
	return true

func show_dodge(kind: String) -> void:
	$Settler.play_action(Feel.clip(kind),float(Feel.get_value(kind,"anim_seconds")))
	# Nick 2026-12-11: dodges lift the body off the ground. Visual only, so the
	# collision capsule and network position stay exactly where they were.
	var lift := Feel.number(kind, "lift", 0.0)
	var air := maxf(Feel.number(kind, "air_seconds", 0.3), 0.05)
	if _lift_tween:
		_lift_tween.kill()
	$Settler.position.y = 0.0
	if lift > 0.0:
		_lift_tween = create_tween()
		_lift_tween.tween_property($Settler, "position:y", lift, air * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_lift_tween.tween_property($Settler, "position:y", 0.0, air * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func cancel_dodge() -> void:
	dodging = &""
	_dodge_left = 0.0
	_safe_until = 0.0
	_dodge_velocity = Vector3.ZERO
	if $Settler.action in [Feel.clip("roll"),Feel.clip("sidestep")]:
		$Settler.release_action()

func apply_combat_state(vitals, revision: int, action: String, placement: Array, initial := false) -> void:
	var previous_fall := _down_fall
	downed = vitals.is_down()
	_down_fall = vitals.fall
	motion_revision = revision
	respawn_at = vitals.respawn_at
	if not placement.is_empty():
		_poses = PoseBuffer.new()
		_remote_velocity = Vector3.ZERO
		correct_pose(Vector3(placement[0],placement[1],placement[2]),placement[3])
	if not is_node_ready():
		return
	if downed or action in ["heavy","get_up"]:
		cancel_dodge()
		cancel_gather()
	$Settler.set_downed(downed,vitals.fall,initial or action.is_empty())
	$Name.text = player_name+" · Downed" if downed and not orbit else player_name
	match action:
		"light": $Settler.play_action(Feel.clip("hit_light"),float(Feel.get_value("health","light_seconds")))
		"heavy": $Settler.play_action(Feel.clip("hit_heavy"),float(Feel.get_value("health","heavy_seconds")))
		"get_up":
			$Settler.play_action(get_up_clip(previous_fall),float(Feel.get_value("health","get_up_seconds")))


## Down3 (and its picks) end crumpled face-down: those stand up with get_up_front.
func get_up_clip(fall: String) -> StringName:
	var front: bool = fall in Feel.get_value("health","front_falls") and $Settler.has_clip(Feel.clip("get_up_front"))
	return Feel.clip("get_up_front") if front else Feel.clip("get_up")


## C2: swing the tool at a tree or rock. Turns to face it, plays the chop or
## mine clip with the tool in hand, and returns the seconds until the tool
## connects (effects, hit-stop and shake wait for it).
func play_gather(tool: String, target: Vector3, radius := 0.0) -> float:
	var slot := "mine" if tool == "stone_pick" else "chop"
	var seconds := Feel.number("gather", slot + "_seconds", 1.0)
	var from := Feel.number("gather", slot + "_from", 0.0)
	var clip := Feel.clip(slot)
	var away := target - global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		rotation.y = atan2(-away.x, -away.z)
		# Step in (or back) so the tool really lands on the trunk or rock.
		var stand := radius + Feel.number("gather", slot + "_stand", 0.0)
		var off := away.length() - stand
		if orbit and stand > 0.0 and absf(off) > 0.12 and absf(off) < 1.8:
			_step_left = 0.2
			_step_velocity = away.normalized() * off / _step_left
	if downed:
		return 0.0
	if clip == $Settler.TWO_HAND:
		return $Settler.play_two_hand(tool, seconds, Feel.number("gather", "rest_seconds", 1.4))
	if not $Settler.has_clip(clip):
		return 0.0
	var length: float = $Settler.animation.get_animation(clip).length
	$Settler.play_action(clip, seconds, 0.06, false, from)
	$Settler.hold_tool(tool, seconds + Feel.number("gather", "rest_seconds", 1.4))
	var contact := Feel.number("gather", slot + "_contact", length * 0.5)
	return clampf((contact - from) / maxf(length - from, 0.01), 0.0, 1.0) * seconds


## C2: the moment the tool lands. Only the swinger's own screen freezes and shakes.
func gather_contact() -> void:
	if not orbit:
		return
	$Settler.hit_stop(Feel.number("gather", "hitstop_seconds", 0.07))
	orbit.shake(Feel.number("gather", "shake", 0.08))


## True during a dodge's safe window (C3 damage skips hits while this is on).
func is_dodge_safe() -> bool:
	return _clock < _safe_until or (NetTransport.state==NetTransport.State.HOST and NetTransport.combat.dodge_safe(peer_id))


func cancel_gather() -> void:
	gather_input.locked = ""
	gather_target = ""
	_next_target_scan = 0


func _gather_input(interrupted: bool) -> void:
	var gather := NetTransport.gathering
	if not gather:
		return
	var objects := NetTransport.registry.objects
	var now := Time.get_ticks_msec()
	var interact := Input.is_action_just_pressed("gather_once")
	var pressed := interact or Input.is_action_just_pressed("gather_click")
	if not gather_input.locked.is_empty():
		var id := gather_input.locked
		gather_target = id if gather.can_swing_at(position, id, objects.get(id, {})) else ""
	elif pressed or now >= _next_target_scan:
		gather_target = gather.closest(objects, position, NetTransport.registry.nearby(position))
		_next_target_scan = now + 100
	var loose := gather.PICKUPS.has(objects.get(gather_target, {}).get("kind"))
	if loose:
		if interact:
			NetTransport.gather(gather_target, true)
			performed.emit("gather_once")
			gather_target = ""
			_next_target_scan = 0
	elif gather_input.swing_due(gather_target, pressed, interrupted, now):
		if not NetTransport.gather(gather_input.locked):
			# The host also says no while the last swing is still recovering
			# (and while stamina refills). That must not end a one-click chop:
			# keep the lock and try again shortly. Only a first swing that is
			# refused outright drops it.
			if gather_input.refused():
				cancel_gather()
			return
		gather_input.accepted()
		if pressed:
			performed.emit("gather_once" if interact else "gather_click")


func _footfalls(grounded: bool) -> void:
	if not $Footstep.stream:
		return
	var stride := Vector2(position.x - last_step_position.x, position.z - last_step_position.z).length()
	last_step_position = position
	step_distance += minf(stride, 0.25)
	if step_distance < 1.6:
		return
	step_distance = 0.0
	if not grounded:
		return
	step_index += 1
	$Footstep.pitch_scale = 0.95 + 0.09 * sin(step_index * 2.4 + slot)
	$Footstep.play()


func _process(delta: float) -> void:
	if orbit or delta <= 0.0:
		return
	var previous := position
	if _poses.has_pose():
		var pose := _poses.sample(Time.get_ticks_msec())
		position = Vector3(pose.x, pose.y, pose.z)
		rotation.y = pose.w
	# Smooth frame-to-frame displacement across the existing 20 Hz pose stream.
	_remote_velocity = _remote_velocity.lerp((position - previous) / delta, 1.0 - exp(-16.0 * delta))


func receive_pose(next: Vector3, angle: float, stamp: int, arrival: int) -> void:
	_poses.push(stamp, arrival, next, angle)


func correct_pose(next: Vector3, angle: float) -> void:
	position = next
	rotation.y = angle
	velocity = Vector3.ZERO
