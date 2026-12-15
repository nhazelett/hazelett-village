extends Node3D

const Data = preload("res://world/critter_data.gd")
const Poses = preload("res://network/pose_buffer.gd")
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Ground = preload("res://world/ground.gd")
const FoeGlow = preload("res://world/foe_glow.gdshader")
static var P: Dictionary = Data.rules.presentation
static var TELL: Dictionary = Data.rules.foes.tell

var _oak: Array[Node3D] = []
var critter_id: String
var species: String
var state := "idle"
var target := 0
var health := 0.0
var latest_action := ""
var attack_id := ""
var attack_phase := ""
var telegraph_kind := ""
var variant_path := ""
var _phase_at := 0.0
var _phase_duration := 0.0
var _impact := 0.0
var _swipe_reach := 0.0
var _swipe_contact := -INF
var _swipe_hold := -INF
var _swipe_pause := 0.0
var _deflect_side := 0.0
var _radius := 0.0
var _action_serial := -1
var _profile: Dictionary
var _sample := Poses.new()
var _visual := Node3D.new()
var _model_mount: Node3D
var _legs: Array[Node3D] = []
var _neck: Array[Node3D] = []
var _materials: Array[StandardMaterial3D] = []
var _meshes: Array[Node] = []
var _glow: ShaderMaterial
var _slam_ring: MeshInstance3D
var _ring_material: StandardMaterial3D
var _ring_center := Vector3.INF
var _ring_radius := 0.0
var _animation: AnimationPlayer
var _contact_rig: Skeleton3D
var _contact_bone := -1
var _bar: Sprite3D
var _state_at := 0.0
var _last_hit := -INF
var _stagger := 0.0
var _once_until := 0.0
var _pending_clip := ""
var _pending_at := 0.0
var _pending_speed := 1.0
var _clock := 0.0
var _viewer: Node3D


static func loot_bundle() -> Node3D:
	var bag := Node3D.new()
	for part: Array in P.loot_shape:
		var geometry := SphereMesh.new()
		geometry.radius = 0.5
		geometry.height = 1.0
		geometry.radial_segments = P.mesh_segments
		geometry.rings = P.mesh_rings
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(part[0])
		var mesh := MeshInstance3D.new()
		mesh.mesh = geometry
		mesh.material_override = material
		mesh.position = Data.point(part[1])
		mesh.scale = Data.point(part[2])
		bag.add_child(mesh)
	return bag


func configure(animal: String) -> void:
	species = animal
	_profile = Data.rules.species[animal]
	_sample.delay_ms = int(Data.rules.ticks.interpolation_ms)
	variant_path = Data.model_path(species, critter_id)
	add_child(_visual)
	add_to_group("critter")
	if DisplayServer.get_name() == "headless":
		return
	var original := load(variant_path) as PackedScene if ResourceLoader.exists(variant_path,"PackedScene") else null
	if original:
		var body := original.instantiate() as Node3D if species=="old_stump" else Meshy.fit(original,_profile.height)
		if species=="old_stump":
			for part in ["Heartwood","ReachLeft","ReachRight"]:
				_oak.append(body.find_child(part,true,false) as Node3D)
		_visual.add_child(body)
		_model_mount = body
		for node in body.find_children("*","AnimationPlayer",true,false):
			_animation = node
			break
		if species == "mossback":
			for rig: Skeleton3D in body.find_children("*", "Skeleton3D", true, false):
				_contact_bone = rig.find_bone("neck1")
				if _contact_bone >= 0:
					_contact_rig = rig
					break
		_own_materials(body)
	else:
		_placeholder()
	if _profile.get("foe", false):
		_meshes = _visual.find_children("*", "MeshInstance3D", true, false)
		_glow = ShaderMaterial.new()
		_glow.shader = FoeGlow
		_glow.set_shader_parameter("rim_power",TELL.rim_power)
		if species in ["mossback","old_stump"]:
			_make_slam_ring()
	_bar = Sprite3D.new()
	_bar.pixel_size = P.bar_pixel_size
	_bar.position.y = float(_profile.height)+float(P.bar_margin)
	_bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bar.visible = false
	add_child(_bar)

## The rendered silhouette can rise far above the gameplay origin during
## a tell. Only the character animation uses this, never the hit resolver.
func contact_y() -> float:
	if is_instance_valid(_contact_rig):
		var mark := _contact_rig.to_global(_contact_rig.get_bone_global_pose(_contact_bone).origin)
		return mark.y + 0.22
	return global_position.y + float(_profile.height) * 0.68


func _own_materials(body: Node3D) -> void:
	for mesh: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.get_active_material(surface) as StandardMaterial3D
			if original:
				var material := original.duplicate() as StandardMaterial3D
				mesh.set_surface_override_material(surface,material)
				_materials.append(material)

func _placeholder() -> void:
	var mapping: Dictionary = Data.rules.placeholder
	var parts: Array = mapping.deer.duplicate() if _profile.shape == "stag" else mapping[_profile.shape]
	if _profile.shape == "stag":
		parts.append_array(mapping.antlers)
	var size := Data.point(_profile.size)
	var proportions := Vector3(size.x,_profile.height,size.z)
	for part: Array in parts:
		var mesh := SphereMesh.new()
		mesh.radial_segments = P.mesh_segments
		mesh.rings = P.mesh_rings
		mesh.radius = 0.5
		mesh.height = 1.0
		var model := MeshInstance3D.new()
		model.mesh = mesh
		model.position = Data.point(part[1])*proportions
		model.scale = Data.point(part[2])*size
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		material.albedo_color = Color(_profile.color if part[3] == "fur" else P.colors[part[3]])
		model.material_override = material
		_materials.append(material)
		_visual.add_child(model)
		if part[0] == "leg":
			_legs.append(model)
		elif part[0] in ["head","snout","ear","antler","tusk"]:
			_neck.append(model)

func sample_pose(stamp: int, at: Vector3, yaw: float) -> void:
	if not _sample.has_pose():
		position = at
		rotation.y = yaw
	_sample.push(stamp,Time.get_ticks_msec(),at,yaw)

func update_state(stamp: int, row: Dictionary) -> void:
	sample_pose(stamp,row.at,row.yaw)
	state = row.state
	target = row.target
	var old_health := health
	health = row.health
	_state_at = _clock-float(row.age)
	_last_hit = _clock-float(row.hurt_age)
	# Even an uninterruptible attack shows contact without changing its clock.
	_stagger = maxf(float(row.stagger), float(Data.rules.behavior.light_stagger_seconds))
	attack_id = row.get("attack_id", "")
	attack_phase = row.get("phase", "")
	_phase_at = _clock - float(row.get("phase_age", 0.0))
	_phase_duration = row.get("phase_duration", 0.0)
	_impact = row.get("impact", 0.0)
	_radius = row.get("radius", 0.0)
	telegraph_kind = ""
	if attack_id == "mossback_swipe" and attack_phase == "active":
		_swipe_contact = _phase_at + _phase_duration * _impact
		_swipe_hold = -INF
		_swipe_reach = 0.0
		var defender := NetTransport._bodies.get(target) as Node3D
		if is_instance_valid(defender):
			var forward := global_basis.z.dot(defender.global_position - global_position)
			_swipe_reach = swipe_extension(forward)
	if attack_phase in ["windup", "active"]:
		telegraph_kind = "gold" if row.parry else "red"
	var hostile: bool = (_profile.get("foe", false) and health > 0) or (target != 0 and state in ["chase","attack"])
	if hostile and not is_in_group("hostile"):
		add_to_group("hostile")
	elif not hostile and is_in_group("hostile"):
		remove_from_group("hostile")
	if DisplayServer.get_name() == "headless":
		latest_action = row.action
		return
	if old_health != health and health > 0:
		_draw_bar()
	if _action_serial != int(row.serial):
		_action_serial = int(row.serial)
		latest_action = row.action
		if latest_action == "Hit" and attack_phase.is_empty() and row.hurt_age < float(Data.rules.behavior.heavy_stagger_seconds):
			_play("Hit",true)
		elif latest_action in ["Attack", "AttackHeavy"] and state == "attack":
			_play_strike(latest_action)
		elif latest_action == "Die" and state == "dead":
			_play("Die",true)

## Line the clip's own contact frame up with the host's impact moment: a clip
## whose hit comes early waits out the start of the wind-up (the glow builds
## meanwhile); one whose hit comes late plays faster. critters.json "clip_contact".
func _play_strike(clip: String) -> void:
	var contact := float(Data.rules.get("clip_contact", {}).get(_profile.animal, {}).get(clip, -1.0))
	var attack: Dictionary = Data.rules.attacks.get(attack_id, {})
	if contact <= 0.0 or attack.is_empty() or not _animation or not _animation.has_animation(clip):
		_play(clip, true)
		return
	var elapsed := maxf(0.0, _clock - _phase_at) if attack_phase == "windup" else 0.0
	var hit_in := maxf(0.05, float(attack.windup) + float(attack.impact) * float(attack.active) - elapsed)
	var speed := maxf(1.0, contact / hit_in)
	_pending_clip = clip
	_pending_speed = speed
	_pending_at = _clock + maxf(0.0, hit_in - contact / speed)
	_once_until = INF # hold the current pose until the strike starts

## Only the creature the host identified pauses. Keep simulation time running.
func pause_swipe(seconds: float, defender: Node3D = null) -> void:
	if attack_id == "mossback_swipe" and attack_phase == "active" and _animation:
		_swipe_hold = _clock + seconds
		_swipe_pause = seconds
		_deflect_side = 0.0
		if is_instance_valid(defender):
			var plate := defender.get_node_or_null("Settler/Model/Rig/GeneralSkeleton/ShieldArm/Shield") as Node3D
			if plate and plate.is_visible_in_tree():
				_deflect_side = global_basis.x.dot(-defender.global_basis.x)
		_animation.pause()


## The muzzle turns first. The shoulders follow and settle a little later.
## This is local to the rendered model, never the host's position or aim.
static func deflection(age: float) -> Vector2:
	var turn := smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(0.20, 0.52, age))
	var weight := smoothstep(0.045, 0.22, age) * (1.0 - smoothstep(0.22, 0.54, age))
	return Vector2(turn, weight)


func _start_pending() -> void:
	if _pending_clip.is_empty() or _clock < _pending_at:
		return
	if _pending_clip == "Hit":
		_play("Hit", true)
		return
	if state == "attack" and _animation:
		_animation.play(_pending_clip, -1, _pending_speed)
		_once_until = _clock + _animation.get_animation(_pending_clip).length / _pending_speed
	else:
		_once_until = 0.0
	_pending_clip = ""

func _play(animation: StringName, once := false) -> void:
	_pending_clip = ""
	if _animation and _animation.has_animation(animation):
		if animation == &"Hit" and _clock < _swipe_hold:
			_pending_clip = "Hit"
			_pending_at = _swipe_hold
			_once_until = INF
			return
		var deflected := animation == &"Hit" and absf(_clock - _swipe_hold) < 0.05
		_animation.play(animation, 0.08 if deflected else -1.0)
		if once and animation == &"Hit":
			_animation.seek(0.0, true)
		if once:
			_once_until = _clock+_animation.get_animation(animation).length

func _draw_bar() -> void:
	var width := int(P.bar_size[0])
	var height := int(P.bar_size[1])
	var image := Image.create_empty(width,height,false,Image.FORMAT_RGBA8)
	image.fill(Color(P.bar_border))
	image.fill_rect(Rect2i(1,1,width-2,height-2),Color(P.bar_track))
	image.fill_rect(Rect2i(1,1,roundi((width-2)*health/float(_profile.health)),height-2),Color(P.bar_fill))
	_bar.texture = ImageTexture.create_from_image(image)

func _process(delta: float) -> void:
	_clock += delta
	if _sample.has_pose():
		var pose := _sample.sample(Time.get_ticks_msec())
		position = Vector3(pose.x,pose.y,pose.z)
		rotation.y = pose.w
	if DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(_viewer):
		_viewer = get_tree().get_first_node_in_group("local_player") as Node3D
	visible = is_instance_valid(_viewer) and position.distance_to(_viewer.position) <= float(Data.rules.ticks.render_range)
	if _animation and _animation.active != visible:
		_animation.active = visible
	if not visible:
		return
	if state == "dead":
		_bar.hide()
		_visual.rotation.x = 0.0
		if _glow:
			_draw_tell()
		_ground_model()
		_draw_death()
		return
	var opacity := 0.0 if species=="old_stump" else clampf((float(P.bar_seconds)-(_clock-_last_hit))/float(P.bar_fade_seconds),0,1)
	_bar.visible = opacity > 0
	_bar.modulate.a = opacity
	var running := state in ["flee","chase"]
	var moving := running or state in ["wander", "circle", "return"]
	var reacting := _clock-_last_hit < _stagger
	if state == "attack" or not _animation or not _animation.has_animation(&"Hit"):
		var hit_age := _clock-_last_hit
		var heavy := _stagger > float(Data.rules.behavior.light_stagger_seconds)
		var angle: float = P.heavy_flinch_degrees if heavy else P.light_flinch_degrees
		_visual.rotation.x = deg_to_rad(angle)*sin(PI*hit_age/_stagger) if reacting else 0.0
	else:
		_visual.rotation.x = 0.0
	if _animation:
		_start_pending()
		if state != "attack" and _pending_clip not in ["", "Hit"]:
			_pending_clip = ""
			_once_until = 0.0
		# The late part of the Mossback Hit clip tumbles away from its
		# stationary hurt volume. Blend off the grounded recoil during
		# long stuns without shortening the host's stun or suppressing AI.
		var grounded_recoil := species == "mossback" and reacting and state != "attack" and _stagger >= 1.0
		if grounded_recoil and _animation.assigned_animation == &"Hit" and _animation.current_animation_position >= .48:
			if _animation.has_animation(&"Idle"):
				_animation.play(&"Idle",.13)
			else:
				_animation.pause()
		if _clock >= _once_until and not grounded_recoil:
			var idle_clip := &"Run" if running else (&"Walk" if moving else &"Idle")
			if reacting and _animation.has_animation(&"Alert"):
				idle_clip = &"Alert"
			elif state == "graze" and _animation.has_animation(&"Graze"):
				idle_clip = &"Graze"
			elif state == "alert" and _animation.has_animation(&"Alert"):
				idle_clip = &"Alert"
			if _glow and not _animation.has_animation(idle_clip):
				if moving and _animation.has_animation(&"Walking"):
					idle_clip = &"Walking"
				elif _animation.is_playing():
					_animation.pause()
			if _animation.assigned_animation != idle_clip or (_glow and not _animation.is_playing()):
				_play(idle_clip)
		_ground_model()
	else:
		var speed: float = P.run_frequency if running else P.walk_frequency
		var stride: float = P.run_oscillation if running else P.walk_oscillation
		for index in _legs.size():
			_legs[index].rotation.x = sin(_clock*speed+index*PI)*stride if moving else 0.0
		for piece in _neck:
			piece.rotation.x = deg_to_rad(P.graze_degrees) if state == "graze" else 0.0
	if _glow:
		_draw_tell()
	_hop(moving, running, reacting)
	if not _oak.is_empty():
		_oak_pose(false)

## Thornlings have no skeleton (Meshy bramble ball): bounce while moving,
## squash on landing and when hit, spin through a red attack. All numbers in
## critters.json "hop".
func _hop(moving: bool, running: bool, reacting: bool) -> void:
	if _profile.get("motion", "") != "hop" or not _model_mount:
		return
	var H: Dictionary = Data.rules.hop
	var height := float(_profile.height)
	var lift := 0.0
	var squash := 0.0
	if moving:
		var phase := fmod(_clock * float(H.run_hops if running else H.walk_hops), 1.0)
		lift = sin(PI * phase) * float(H.run_height if running else H.walk_height) * height
		squash = float(H.squash) * maxf(0.0, 1.0 - phase * 6.0) # just landed
	else:
		lift = (0.5 + 0.5 * sin(_clock * 2.7)) * float(H.idle_bob) * height
	if reacting:
		squash = maxf(squash, float(H.hit_squash) * sin(PI * clampf((_clock - _last_hit) / maxf(_stagger, 0.01), 0.0, 1.0)))
	var spin := 0.0
	if telegraph_kind == "red" and attack_phase == "active" and _phase_duration > 0.0:
		spin = TAU * float(H.spin_turns) * clampf((_clock - _phase_at) / _phase_duration, 0.0, 1.0)
	_model_mount.position.y = lift
	_model_mount.rotation.y = spin
	_model_mount.scale = Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5)

func _make_slam_ring() -> void:
	_slam_ring = MeshInstance3D.new()
	_slam_ring.top_level = true
	_slam_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_slam_ring.material_override = _ring_material
	_slam_ring.hide()
	add_child(_slam_ring)
	_slam_ring.global_transform = Transform3D.IDENTITY

func _draw_slam_ring(strength: float) -> void:
	if not _ring_center.is_equal_approx(position) or not is_equal_approx(_ring_radius,_radius):
		_ring_center = position
		_ring_radius = _radius
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var segments := int(TELL.ring_segments)
		for i in range(segments+1):
			var radial := Vector3.BACK.rotated(Vector3.UP,TAU*i/segments)
			for range_m: float in [_radius-float(TELL.ring_width),_radius]:
				var point := _ring_center+radial*range_m
				point.y = Ground.height_at(point.x,point.z)+float(TELL.ring_lift)
				mesh.surface_add_vertex(point)
		mesh.surface_end()
		_slam_ring.mesh = mesh
	var color := Color(TELL.red)
	color.a = strength
	_ring_material.albedo_color = color

## The swipe clip rises in place. Bridge only the last airborne stretch
## along the committed heading, without moving the brain or its hit box.
static func swipe_extension(forward: float) -> float:
	# At impact the snout reaches 1.12 m and a raised shield sits 0.5 m out.
	return clampf(forward - 1.62, 0.0, 0.78)


static func swipe_weight(seconds: float) -> float:
	return smoothstep(-0.18, -0.012, seconds) * (1.0 - smoothstep(0.012, 0.235, seconds))


func _draw_tell() -> void:
	var power := 0.0
	var lean := 0.0
	var thrust := 0.0
	var phase_age := maxf(0.0, _clock - _phase_at)
	if attack_phase == "windup":
		lean = smoothstep(0.0, 1.0, clampf(phase_age / _phase_duration, 0.0, 1.0))
		power = lerpf(float(TELL.minimum), float(TELL.maximum), lean)
	elif attack_phase == "active":
		var since_impact := phase_age - _phase_duration * _impact
		if since_impact < 0.0:
			power = float(TELL.maximum)
			lean = clampf(-since_impact / (_phase_duration * _impact), 0.0, 1.0)
		else:
			thrust = 1.0 - clampf(since_impact / float(TELL.flash_seconds), 0.0, 1.0)
			power = float(TELL.flash) * thrust
	if not telegraph_kind.is_empty():
		_glow.set_shader_parameter("tint",Color(TELL[telegraph_kind]))
		_glow.set_shader_parameter("strength",power)
	for mesh: MeshInstance3D in _meshes:
		mesh.material_overlay = _glow if power > 0.0 else null
	if species == "mossback" and _animation and _animation.has_animation(&"Attack"):
		var extension := _swipe_reach * swipe_weight(_clock - _swipe_contact)
		if is_finite(_swipe_hold):
			# The frozen airborne pose projects the snout another 8 cm.
			# Keep the muzzle against the plate as it gives, then peel away.
			var age := _clock - _swipe_hold
			var press := smoothstep(0.018, 0.105, age + _swipe_pause) * (1.0 - smoothstep(0.0, 0.09, age))
			extension = maxf(0.0, _swipe_reach - 0.08) * (1.0 - smoothstep(-0.018, 0.135, age))
			extension += minf(0.105, _swipe_reach) * absf(_deflect_side) * press
		_visual.position.z = extension if state != "dead" else 0.0
		var reel := Vector2.ZERO
		if is_finite(_swipe_hold) and state != "dead":
			reel = deflection(_clock - _swipe_hold) * _deflect_side
		_visual.rotation.y = 0.49 * reel.x
		_visual.position.x = 0.14 * reel.y
		if state != "dead":
			_visual.rotation.z = -0.085 * reel.y
	var strike_clip := &"Attack" if telegraph_kind == "gold" else &"AttackHeavy"
	if not _animation or not _animation.has_animation(strike_clip):
		if lean > 0.0 or thrust > 0.0:
			_visual.rotation.x = deg_to_rad(float(TELL.lean_degrees)) * (thrust - lean)
		_visual.scale.y = 1.0 - float(TELL.squash) * lean
		if state != "dead":
			_visual.position.z = float(TELL.follow_through) * thrust
	if _slam_ring:
		_slam_ring.visible = _radius > 0.0 and thrust > 0.0
		if _slam_ring.visible:
			_draw_slam_ring(thrust)

func _ground_model() -> void:
	if not _model_mount or not _animation:
		return
	var calibration: Dictionary = Data.rules.art_ground.get(_profile.animal,{})
	var correction := float(calibration.get("idle",0.0))
	var clip := _animation.assigned_animation
	var samples: Array = calibration.get(String(clip),[])
	if not samples.is_empty() and _animation.has_animation(clip):
		var duration := _animation.get_animation(clip).length
		var moving_or_held := _animation.is_playing() or _pending_clip == "Hit"
		var progress := _animation.current_animation_position/duration if moving_or_held else 1.0
		var index := clampf(progress,0.0,1.0)*(samples.size()-1)
		correction = lerpf(samples[floori(index)],samples[ceili(index)],fmod(index,1.0))
	_model_mount.position.y = float(_profile.height)*correction


func _draw_death() -> void:
	var decay: Dictionary = Data.rules.death
	var age := _clock-_state_at
	var fall := smoothstep(0.0,float(decay.fall_seconds),age)
	if _profile.get("motion", "") == "hop" and _model_mount:
		# A thornling collapses into itself instead of rolling over.
		var shrink := 1.0 - float(Data.rules.hop.die_shrink) * fall
		_model_mount.scale = Vector3(1.0 + 0.3 * fall, shrink * (1.0 - 0.35 * fall), 1.0 + 0.3 * fall)
		_model_mount.rotation.y = 0.0
		_model_mount.position.y = 0.0
	elif not _animation or not _animation.has_animation(&"Die"):
		_visual.rotation.z = deg_to_rad(P.corpse_roll_degrees)*fall
		_visual.position.y = float(_profile.size[0])*float(P.corpse_lift)*fall
	if not _oak.is_empty():
		_oak_pose(true)
	var fade_start: float = decay.fall_seconds+decay.rest_seconds
	if age >= fade_start:
		var alpha := clampf(1.0-(age-fade_start)/float(decay.fade_seconds),0,1)
		for material in _materials:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color.a = alpha

# Separate pivots in the oak keep the buttress roots fixed to the ground.
func _oak_pose(dead: bool) -> void:
	var age := _clock-_state_at
	var phase := clampf((_clock-_phase_at)/maxf(.01,_phase_duration),0,1)
	var pose := 0.0
	if attack_phase=="windup":
		pose = smoothstep(0,1,phase)
	elif attack_phase=="active":
		pose = 1.0-smoothstep(0,_impact,phase)*1.65
	elif attack_phase=="recover":
		pose = -.65*(1.0-smoothstep(0,.58,phase))
	var fallen := smoothstep(.13,1.95,age) if dead else 0.0
	var stunned := 0.0
	if not dead and _stagger>1.0:
		var left := _stagger-(_clock-_last_hit)
		stunned = smoothstep(0,.42,left)*smoothstep(0,.32,_clock-_last_hit)
	var breath := .025*sin(_clock*(2.5 if health<240 else 1.45))*(1.0-fallen)
	var quake := attack_id=="stump_quake"
	_visual.position = Vector3.ZERO
	_visual.scale = Vector3.ONE
	_visual.rotation = Vector3.ZERO
	_oak[0].rotation.x = breath - pose*.13 + stunned*.235 - fallen*.91
	_oak[0].rotation.z = fallen*.45
	_oak[0].position.y = .38 - .33*stunned - 1.27*fallen
	for i in 2:
		var arm: Node3D = _oak[i+1]
		var side := -1.0 if i==0 else 1.0
		var lift := pose if quake or i==0 else pose*.25
		arm.rotation.z = side*(lift*1.02+.12+breath-.48*stunned-.86*fallen)
		arm.rotation.x = -.48*lift+stunned*.36
		arm.rotation.y = side*(pose*.81 if not quake else -.18)
		arm.position.y = 2.12-.39*stunned-1.56*fallen
	if quake and attack_phase=="windup":
		_slam_ring.visible = true
		_draw_slam_ring(.36+.62*phase)

func is_reeling() -> bool:
	return _stagger>1 and _clock<_last_hit+_stagger
