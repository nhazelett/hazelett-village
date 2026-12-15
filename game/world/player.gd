extends CharacterBody3D

const Movement = preload("res://world/movement.gd")
const Footfalls = preload("res://world/footfalls.gd")
const Orbit = preload("res://world/orbit_camera.gd")
const Slots = preload("res://network/player_slots.gd")
const SwordPlay = preload("res://world/sword_play.gd")
const ShieldImpact = preload("res://world/shield_impact.gd")
const LightSweep = preload("res://world/light_sweep.gd")
const LockOn = preload("res://world/lock_on.gd")
const ComboPose = preload("res://world/combo_pose.gd")
# Only players belong directly in the network roster. CombatEffects is a
# top-level child so one-shot sounds and bursts stay where they started.
const Fx = preload("res://world/gather_effects.gd")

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
var garden_view: Node3D
var door_target := ""
var gather_input := preload("res://world/gather_input.gd").new()
var gather_target := ""
var _next_target_scan := 0
var _steps: Footfalls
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
## C4b sword and shield (sword_play.gd decides the move, lock_on.gd the target).
var sword := SwordPlay.new()
var light_effects: LightSweep
var gear := preload("res://world/gear.gd").starter()
var lock := LockOn.new()
var _sword_click := false
var _guarding := false
var _evade_until := -INF
var _evade_roll := false
var _evade_heading := Vector3.ZERO
var _block_until := -INF
var _extra_step := 0.0
var _parry_pose_until := 0.0
var _move_serial := 0
var _travel_last := Vector3.ZERO
var _travel_time := 0.0
var _ctrl_clean := false
var _shift_at := -INF
var _shift_clean := false


func apply_gear(record: Dictionary) -> void:
	gear = record
	if is_node_ready():
		_show_gear()


func _show_gear() -> void:
	sword.equip(gear.kind)
	$Settler.set_sword(gear.pick)
	$Settler.arm(SwordPlay.number("armed_seconds", 5.0), gear.kind)


func testing_swap(kind: String) -> void:
	if Preferences.testing_enabled() and not sword.busy(_clock) and not _guarding and sword.equip(kind):
		$Settler.arm(SwordPlay.number("armed_seconds", 5.0), sword.weapon)


func configure(data: Dictionary) -> void:
	gear = data.get("gear", gear)
	slot = data.slot
	peer_id = data.peer
	player_name = data.display_name
	stable_id = data.get("stable_id", "local-%d" % slot)
	name = stable_id
	set_multiplayer_authority(peer_id)
	position = data.start
	rotation.y = data.yaw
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
	_show_gear()
	_floor_probe.collision_mask = 1
	if DisplayServer.get_name() != "headless":
		_steps = Footfalls.new()
		_steps.setup(self,slot)
		if $Settler.sword_hand:
			light_effects = LightSweep.new()
			add_child(light_effects)
			light_effects.bind($Settler, peer_id, NetTransport.is_local_player(peer_id))
			NetTransport.critters.sword_contact.connect(light_effects.on_contact)
	if downed and not NetTransport.is_local_player(peer_id):
		$Name.text = player_name+" · Downed"
	if NetTransport.is_local_player(peer_id):
		add_to_group("local_player")
		orbit = Orbit.new()
		add_child(orbit)
		orbit.setup(self)
		NetTransport.combat.guard_event.connect(_on_guard)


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
		if _steps:
			_steps.tick(self,_remote_velocity,grounded and not downed,delta)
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
		if not using_help and Engine.get_physics_frames() > speaker_input_until:
			if not door_target.is_empty() and Input.is_action_just_pressed("gather_once"):
				NetTransport.build("door","",position,0,door_target)
				performed.emit("gather_once")
			elif not building:
				if is_instance_valid(garden_view) and garden_view.target!="" and Input.is_action_just_pressed("gather_once"):
					garden_view.use()
				else:
					_gather_input(direction != Vector2.ZERO or Input.is_action_just_pressed("jump"), not _sword_click and not sword.busy(_clock))
	var heading := Vector3(direction.x, 0.0, direction.y).rotated(Vector3.UP, orbit.yaw)
	if controls_enabled and not building and not using_help:
		_combat_input(direction, heading, delta)
	elif lock.locked():
		lock.release()
		in_combat = false
	var attacking := sword.busy(_clock)
	if attacking or _guarding:
		direction = direction if _guarding and not attacking else Vector2.ZERO
		if attacking:
			heading = Vector3.ZERO
	# Gathering and the hammer share the two_hand layer. Walking cancels
	# gathering, but the haft must stay up while moving in guard.
	if not _guarding and direction != Vector2.ZERO and $Settler.action in [Feel.clip("chop"), Feel.clip("mine")]:
		$Settler.release_action()
	var speed := Movement.sprint_speed() if Input.is_action_pressed("run") else Movement.jog_speed()
	speed *= Movement.surface_speed(position)
	if _guarding:
		speed = minf(speed, Movement.jog_speed()) * float(SwordPlay.number("block_speed", 0.45))
	velocity.x = heading.x * speed
	velocity.z = heading.z * speed
	if attacking:
		_walk_travel(delta)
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
	if _guarding and not attacking:
		rotation.y = lock.facing_yaw(position) if lock.locked() else orbit.yaw
	elif lock.locked() and dodging == &"sidestep" and not attacking:
		rotation.y = lerp_angle(rotation.y, lock.facing_yaw(position), 1.0 - exp(-12.0 * delta))
	elif heading.length_squared() > 0.0001 and dodging == &"":
		var facing := atan2(-heading.x, -heading.z)
		rotation.y = lerp_angle(rotation.y, facing, 1.0 - exp(-float(Feel.get_value("turn_speed")) * delta))
	if (is_on_floor() or _stepping) and velocity.y <= 0 and direction != Vector2.ZERO and dodging == &"" and not attacking:
		_step_onto_floor(Vector3(velocity.x,0,velocity.z)*delta)
	else:
		_stepping = false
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
	if _steps:
		_steps.tick(self,get_real_velocity(),is_on_floor(),delta)


## Nick 2026-12-11: Shift+Ctrl dodges (a roll, since Shift is held), in either
## press order. C still works. Ctrl alone stays free for lock-on (C4).
static func shift_ctrl_dodge() -> bool:
	return (Input.is_action_just_pressed("dodge_chord") and Input.is_action_pressed("run")) \
		or (Input.is_action_just_pressed("run") and Input.is_action_pressed("dodge_chord"))


## C1: Space (or C) sidesteps; with Shift held it rolls. The direction is the
## one you're pressing, or straight back when you press nothing. A sidestep
## keeps you facing forward; a roll turns you into it.
var _lift_tween: Tween
@onready var _grounded_visual_y: float = $Settler.position.y

func start_dodge(heading: Vector3, roll: bool) -> bool:
	var kind := &"roll" if roll else &"sidestep"
	if downed or dodging!=&"" or _clock<_dodge_ready or not heading.is_finite():
		return false
	if not sword.can_cancel(_clock):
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
	if _guarding:
		_set_guard(false, false)
		$Settler.end_move()
	if sword.busy(_clock):
		sword.cancel(_clock)
		$Settler.end_move()
		if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
			NetTransport.combat.show_move(self, "")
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
	$Settler.position.y = _grounded_visual_y
	if lift > 0.0:
		_lift_tween = create_tween()
		_lift_tween.tween_property($Settler, "position:y", _grounded_visual_y + lift, air * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_lift_tween.tween_property($Settler, "position:y", _grounded_visual_y, air * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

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


func _gather_input(interrupted: bool, allow_click := true) -> void:
	var gather := NetTransport.gathering
	if not gather:
		return
	var objects := NetTransport.registry.objects
	var now := Time.get_ticks_msec()
	var interact := Input.is_action_just_pressed("gather_once")
	var pressed := interact or (allow_click and Input.is_action_just_pressed("gather_click"))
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


# --- C4b sword and shield --------------------------------------------------

## Deliver outgoing hits before any input can replace the current move.
func _combat_input(direction: Vector2, heading: Vector3, delta: float) -> void:
	var now := _clock
	var sprinting := Input.is_action_pressed("run") and direction != Vector2.ZERO
	# Ctrl alone (pressed and let go without Shift) locks on or lets go.
	if Input.is_action_just_pressed("dodge_chord"):
		_ctrl_clean = not Input.is_action_pressed("run")
	if Input.is_action_pressed("dodge_chord") and Input.is_action_pressed("run"):
		_ctrl_clean = false
	if Input.is_action_just_released("dodge_chord") and _ctrl_clean:
		lock.toggle(get_tree(), position, orbit.yaw, now)
	if Input.is_action_just_pressed("lock_switch"):
		lock.switch(get_tree(), position, orbit.yaw)
	var away := false
	if lock.locked() and sprinting:
		away = heading.dot(lock.target.global_position - position) < 0.0
	lock.update(get_tree(), position, orbit.yaw, away, delta, now, bool(SwordPlay.rules().get("auto_lock", true)))
	in_combat = lock.locked()
	if in_combat and not sword.busy(now) and dodging == &"":
		orbit.yaw = lerp_angle(orbit.yaw, lock.facing_yaw(position), 1.0 - exp(-3.0 * delta))
	# Locked on, a quick tap of Shift dodges; holding it still sprints.
	var tap := false
	if Input.is_action_just_pressed("run"):
		_shift_at = now
		_shift_clean = true
	if Input.is_action_pressed("dodge_chord"):
		_shift_clean = false
	if in_combat and Input.is_action_just_released("run") and _shift_clean and now - _shift_at <= float(SwordPlay.number("tap_seconds", 0.2)):
		tap = true
	for beat: int in sword.due_hits(now):
		_land(beat)
	var buffer := maxf(0.3, Feel.number("combat_flow", "buffer", 0.35))
	if tap or shift_ctrl_dodge() or Input.is_action_just_pressed("dodge") or (in_combat and Input.is_action_just_pressed("jump")):
		_evade_until = now + buffer
		_evade_heading = heading
		_evade_roll = Input.is_action_pressed("run")
	if Input.is_action_just_pressed("block"):
		_block_until = now + buffer
	if now <= _evade_until and is_on_floor() and dodging == &"" and now >= _dodge_ready and sword.can_cancel(now):
		_evade_until = -INF
		if start_dodge(_evade_heading, _evade_roll):
			_block_until = -INF
			_sword_click = false
			return
	var held_guard := Input.is_action_pressed("block")
	var counter := _guarding and Input.is_action_just_pressed("gather_click")
	if not counter and (not _sword_click or now <= _block_until) and (held_guard or now <= _block_until) and dodging == &"" and sword.can_cancel(now):
		if sword.current != "":
			sword.cancel(now)
			$Settler.end_move()
		_sword_click = false
		if not _guarding:
			_set_guard(true, now <= _block_until)
			_block_until = -INF
		elif now >= _parry_pose_until and not $Settler.combo.frozen:
			_hold_block()
		elif sword.weapon == "sword":
			$Settler.arm(SwordPlay.number("armed_seconds", 5.0), sword.weapon)
		return
	if _guarding:
		_set_guard(false, false)
	# Weapons: 1 = sword and shield, 2 = two-handed hammer (between moves).
	for pick in [["weapon_sword", "sword"], ["weapon_hammer", "hammer"]]:
		if InputMap.has_action(pick[0]) and Input.is_action_just_pressed(pick[0]):
			testing_swap(pick[1])
	# Sword.
	if Input.is_action_just_pressed("gather_click"):
		_sword_click = _sword_owns_click()
		if _sword_click:
			sword.press(now, sprinting)
			cancel_gather()
	if _sword_click and Input.is_action_pressed("gather_click"):
		_start_move(sword.held(now), heading)
	if _sword_click and Input.is_action_just_released("gather_click"):
		_sword_click = false
		_start_move(sword.release(now, sprinting), heading)
	if Input.is_action_just_pressed("spell"):
		_start_move(sword.spell(now), heading)
	_start_move(sword.tick(now), heading)


## LMB goes to the sword when a fight is on, or when there's nothing to chop.
func _sword_owns_click() -> bool:
	if lock.locked():
		return true
	for node: Node3D in get_tree().get_nodes_in_group("critter"):
		if LockOn.alive(node) and node.global_position.distance_to(global_position) < 6.0:
			return true
	if gather_target.is_empty() or not NetTransport.gathering:
		return true
	return NetTransport.gathering.PICKUPS.has(NetTransport.registry.objects.get(gather_target, {}).get("kind"))


func _vitals_ok(action: String) -> bool:
	if action.is_empty():
		return true
	if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
		if NetTransport.combat.local_vitals().can_spend(action):
			return true
		NetTransport.combat.stamina_denied.emit()
		return false
	return _practice_vitals.spend(action)


func _start_move(move: String, heading: Vector3) -> void:
	if move.is_empty():
		return
	var stats := SwordPlay.stats(move)
	if downed or sword.combo.is_empty() or not _vitals_ok(str(stats.get("stamina", ""))):
		sword.cancel(_clock)
		return
	if lock.locked():
		rotation.y = lock.facing_yaw(position)
	elif heading.length_squared() > 0.0001:
		rotation.y = atan2(-heading.x, -heading.z)
	else:
		rotation.y = orbit.yaw
	cancel_gather()
	_guarding = false
	_extra_step = 0.0
	if lock.locked() and sword.weapon == "sword" and move in SwordPlay.lights_for("sword"):
		var offset: Vector3 = lock.target.global_position - position
		offset.y = 0.0
		# Assist toward visual contact before the wider damage arc is reached.
		var gap := offset.length() - _light_spacing() - 0.65
		_extra_step = clampf(gap, 0.0, Feel.number("combat_flow", "assist", 0.45))
	_move_serial += 1
	_travel_last = Vector3.ZERO
	_travel_time = 0.0
	$Settler.arm(SwordPlay.number("armed_seconds", 5.0) + sword.length, sword.weapon)
	if sword.combo.has("swing"):
		$Settler.play_weapon_swing(str(sword.combo.swing), sword.length)
	else:
		$Settler.play_move(sword.combo)
		if ComboPose.LightMotion.supports(sword.combo):
			$Settler.combo.pending_contact = float(sword.combo.beats[1].at)
	if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
		NetTransport.combat.show_move(self, move)
	Fx.sound($CombatEffects, global_position, "swing", -4.0)
	performed.emit("sword")


func _light_spacing() -> float:
	var spacing: Dictionary = SwordPlay.rules().get("light_spacing", {})
	return float(spacing.get(str(lock.target.get("species")), spacing.get("default", 1.18)))


## The body walks the move's travel (forward lunges, leaps, dashes).
func _walk_travel(delta: float) -> void:
	if sword.combo.has("swing"):
		var swing = $Settler.swing
		var first := float(sword.combo.beats[0].at)
		var elapsed := maxf(0.0,_clock-sword.started)
		# _land pins the beat before hit-stop shifts sword.started forward.
		if swing and swing.kind == sword.combo.swing:
			swing.sync_hammer(elapsed,first)
		var lunge := float(SwordPlay.stats(sword.current).get("lunge",0.0))
		# A planted step closes the last 30 cm on a locked Mossback.
		var approach := lock.locked() and str(lock.target.get("species")) == "mossback"
		if approach and lunge == 0.0:
			lunge = .30
		var travel := lunge*smoothstep(.22,.78,elapsed/first)
		var advance := maxf(0.0,travel-_travel_last.z)
		_travel_last.z = travel
		if lock.locked():
			var gap := lock.target.global_position-global_position
			gap.y = 0.0
			var space := 2.30 if approach else _light_spacing()
			advance = minf(advance,maxf(0.0,gap.length()-space))
		var step := Vector3.FORWARD.rotated(Vector3.UP,rotation.y)*advance/delta
		velocity.x = step.x
		velocity.z = step.z
		return
	var combo: ComboPose = $Settler.combo
	if not combo or delta <= 0.0:
		return
	var light := sword.weapon == "sword" and sword.current in SwordPlay.lights_for("sword")
	var travel: Vector3
	if light:
		# Walk up to the contact frame before the next physics tick can chain.
		var elapsed := maxf(0.0, _clock - sword.started + delta)
		var pose := ComboPose.sample(sword.combo, elapsed)
		travel = Vector3(float(pose.side), 0.0, maxf(_travel_last.z, float(pose.forward)))
		for beat: Dictionary in sword.combo.beats:
			if beat.hit:
				travel.z = maxf(_travel_last.z, float(pose.forward) + _extra_step * clampf(elapsed / maxf(float(beat.at), 0.001), 0.0, 1.0))
				break
	else:
		# Counters, spells and other authored steps used the last rendered
		# pose. At 30 fps that gave two physics ticks the same position.
		# Keep the 60 Hz cadence, including the first tick at time zero.
		var pose := ComboPose.sample(sword.combo, _travel_time)
		travel = Vector3(float(pose.side), 0.0, float(pose.forward))
		# A landed beat shifts started forward. Hold the current sample
		# until the move clock catches up, even on a reversing step.
		if _clock - sword.started >= _travel_time - 0.000001:
			_travel_time += delta
	var advance := travel - _travel_last
	if lock.locked() and light:
		var height := float(lock.target.call("contact_y")) if lock.target.has_method("contact_y") else INF
		combo.track_focus(height, delta)
		# Consume the authored travel even if the foe is already at our feet.
		# Never accumulate a debt that snaps the player forward on unlock.
		var gap := lock.target.global_position - global_position
		gap.y = 0.0
		advance.z = minf(advance.z, maxf(0.0, gap.length() - _light_spacing()))
	else:
		combo.track_focus(INF, delta)
	var step: Vector3 = $Settler.global_basis * advance
	_travel_last = travel
	velocity.x = step.x / delta
	velocity.z = step.z / delta


## A hit beat: the host decides damage; this screen gets the punch.
func _land(beat: int) -> void:
	if $Settler.combo:
		$Settler.combo.pending_contact = INF
	var stats := SwordPlay.stats(sword.current)
	if sword.combo.has("swing") and $Settler.swing:
		$Settler.swing.time = float(sword.combo.beats[beat].at)
	if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
		NetTransport.combat.strike(self, sword.current, beat, _move_serial)
	if stats.get("spell", false):
		_spell_flash()
	var targets := {}
	for node: Node3D in get_tree().get_nodes_in_group("critter"):
		if LockOn.alive(node):
			targets[node] = node.global_position
	var reached := SwordPlay.reached(targets, global_position, rotation.y, float(stats.get("reach", 2.0)), float(stats.get("arc", 90.0)))
	reached = SwordPlay.limit(reached, targets, global_position, int(stats.get("targets", 0)))
	if reached.is_empty():
		return
	var kind := str(stats.get("kind", "light"))
	var stop := SwordPlay.impact_pause(sword.current)
	if sword.current in SwordPlay.lights_for("sword"):
		$Settler.combo.time = float(sword.combo.beats[beat].at)
	$Settler.hit_stop(stop)
	sword.started += stop # the combo waits out the hit-stop too
	orbit.shake(float(SwordPlay.rules().get("shake", {}).get(kind, 0.05)))
	Fx.sound($CombatEffects, reached[0].global_position, "chop", -2.0)


func _set_guard(on: bool, parry: bool) -> void:
	_guarding = on
	if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
		NetTransport.combat.set_guard(self, on, parry)
	if not on:
		_parry_pose_until = 0.0
		if $Settler.combo and $Settler.combo.finish_sweep():
			if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
				NetTransport.combat.show_move(self, "")
			return
		if $Settler.combo and $Settler.combo.frozen and sword.weapon == "sword":
			$Settler.combo.lower_guard()
		else:
			$Settler.end_move()
		if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
			NetTransport.combat.show_move(self, "")
		return
	cancel_gather()
	$Settler.arm(SwordPlay.number("armed_seconds", 5.0), sword.weapon)
	var parry_move := SwordPlay.slot_for(sword.weapon, "parry")
	if parry and SwordPlay.stats(parry_move).has("swing"):
		_parry_pose_until = _clock + float(SwordPlay.stats(parry_move).get("seconds", 0.35))
		$Settler.play_weapon_swing(str(SwordPlay.stats(parry_move).swing), 0.2, _parry_pose_until - _clock)
		if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
			NetTransport.combat.show_move(self, parry_move)
	else:
		_hold_block()


func _shield_sweep() -> void:
	var item := SwordPlay.punch()
	if item.is_empty():
		return
	_parry_pose_until = _clock + ComboPose.length_of(item)
	$Settler.play_move(item)


func _hold_block() -> void:
	var block_move := SwordPlay.slot_for(sword.weapon, "block")
	$Settler.arm(SwordPlay.number("armed_seconds", 5.0), sword.weapon)
	if SwordPlay.stats(block_move).has("swing"):
		$Settler.play_weapon_swing(str(SwordPlay.stats(block_move).swing), 0.2, 0.5)
	else:
		var item := SwordPlay.combo_for(block_move)
		var beats: Array = item.get("beats", [])
		if beats.is_empty():
			return
		$Settler.hold_move(item, float(beats[0].at))
	if NetTransport.state in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
		NetTransport.combat.show_move(self, block_move, true)


## Remote impacts never trigger a local counter, camera kick or sound.
func show_shield_impact(kind: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var plate := get_node_or_null("Settler/Model/Rig/GeneralSkeleton/ShieldArm/Shield") as Node3D
	var camera := get_viewport().get_camera_3d()
	if not plate or not plate.is_visible_in_tree() or not camera:
		return # A two-handed brace has no shield.
	if not orbit and camera.global_position.distance_squared_to(global_position) > 28.0 * 28.0:
		return
	var parry := kind == "parried"
	if not parry:
		$Settler.combo.absorb_block()
	var hit := ShieldImpact.new()
	$CombatEffects.add_child(hit)
	hit.start(plate.global_transform, camera, parry, orbit != null)
	# The host's guard result reaches every viewer. Start the remote
	# animation here instead of waiting for another trip via the defender.
	if parry and not orbit and $Settler.combo and $Settler.combo.frozen:
		_shield_sweep()
		$Settler.hit_stop(float(SwordPlay.rules().get("hitstop", {}).get("parry", 0.14)))


## The host says a foe's strike was parried, perfectly dodged or blocked.
func _on_guard(kind: String) -> void:
	match kind:
		"parried":
			sword.open_window("parry", _clock)
			var pause := float(SwordPlay.rules().get("hitstop", {}).get("parry", 0.14))
			if _guarding and sword.weapon == "sword" and not sword.busy(_clock) and dodging == &"":
				_shield_sweep()
				# Keep the pause out of the time available to sweep.
				_parry_pose_until += pause
			$Settler.hit_stop(pause)
			orbit.shake(float(SwordPlay.rules().get("shake", {}).get("parry", 0.1)))
			Fx.sound($CombatEffects, global_position + Vector3.UP * 0.4, "mine", 2.0)
			if sword.weapon != "sword":
				_flash(Color(1.0, 0.82, 0.3), 0.9)
		"dodged":
			sword.open_window("dodge", _clock)
			_flash(Color(0.6, 0.85, 1.0), 0.6)
		"blocked":
			orbit.shake(0.04)
			Fx.sound($CombatEffects, global_position + Vector3.UP * 0.4, "chop", -4.0)


## Others see this player's move (sent through the host).
func show_move(move: String, held := false) -> void:
	if move.is_empty():
		if $Settler.combo and $Settler.combo.finish_sweep():
			return
		if $Settler.combo and $Settler.combo.frozen:
			$Settler.combo.lower_guard()
		else:
			$Settler.end_move()
		return
	var item := SwordPlay.punch() if move == SwordPlay.slot("parry") else SwordPlay.timing(move)
	if item.is_empty():
		return
	$Settler.arm(SwordPlay.number("armed_seconds", 5.0) + ComboPose.length_of(item), SwordPlay.weapon_of(move))
	if item.has("swing"):
		$Settler.play_weapon_swing(str(item.swing), ComboPose.length_of(item), 0.6 if held else 0.0)
	elif held:
		$Settler.hold_move(item, float(item.beats[0].at))
	else:
		$Settler.play_move(item)
		if SwordPlay.stats(move).get("spell", false):
			get_tree().create_timer(float(item.beats[0].at)).timeout.connect(_spell_flash)


## The spell: a burst of light pushed out in front of the hand.
func _spell_flash() -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var burst := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	burst.mesh = ball
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = Color(0.55, 0.8, 1.0, 0.8)
	burst.material_override = glow
	$CombatEffects.add_child(burst)
	burst.global_position = global_position + Vector3.FORWARD.rotated(Vector3.UP, rotation.y) * 1.4 + Vector3.UP * 0.3
	burst.scale = Vector3.ONE * 0.3
	var light := OmniLight3D.new()
	light.light_color = glow.albedo_color
	light.light_energy = 4.0
	light.omni_range = 7.0
	burst.add_child(light)
	var grow := burst.create_tween().set_parallel()
	grow.tween_property(burst, "scale", Vector3.ONE * 3.2, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	grow.tween_property(glow, "albedo_color:a", 0.0, 0.35)
	grow.tween_property(light, "light_energy", 0.0, 0.35)
	grow.chain().tween_callback(burst.queue_free)
	Fx.sound($CombatEffects, burst.global_position, "swing", 2.0)


## A quick colored flash round the player (parry gold, perfect dodge blue).
func _flash(color: Color, energy: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy * 4.0
	light.omni_range = 4.0
	add_child(light)
	light.position = Vector3.UP * 0.4
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.3)
	fade.tween_callback(light.queue_free)

# The normal 18 cm slab can catch the rounded foot of the capsule. Only
# assist an actual floor edge, never a wall, prop, jump or tall foundation.
const MAX_FLOOR_STEP := 0.26
var _stepping := false
var _edge_hit := KinematicCollision3D.new()

func _step_onto_floor(stride: Vector3) -> void:
	_stepping = false
	if not test_move(global_transform,stride,_edge_hit):
		return
	var tile := _edge_hit.get_collider() as StaticBody3D
	if not tile or not tile.is_in_group("cabin_floor"):
		return
	var rise := tile.global_position.y - (global_position.y - Movement.HALF_HEIGHT)
	if rise <= .001 or rise > MAX_FLOOR_STEP:
		return
	var lift := Vector3.UP * (rise + .002)
	if test_move(global_transform,lift):
		return
	var over := global_transform.translated(lift)
	if test_move(over,stride):
		return
	# Follow the curve of the capsule so a glancing step doesn't pop up.
	if test_move(over.translated(stride),-lift,_edge_hit) and _edge_hit.get_collider() == tile:
		_stepping = true
		global_position.y += maxf(0.0,lift.y + _edge_hit.get_travel().y)
