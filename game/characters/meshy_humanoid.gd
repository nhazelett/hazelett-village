extends Node3D
## Import Mixamo characters with mixamo_fingers.tres (full fingers) or mixamo_humanoid.tres on their Skeleton3D.
## Their canonical bone rests accept the same Godot animation library as the cast.
const Model = preload("res://art/meshy/meshy_model.gd")
const CLIPS = preload("res://characters/villager_clips.res")
const FacePaint = preload("res://characters/face_paint.gd")
const Dance = preload("res://characters/hearth_dance.gd")
const BodyGuard = preload("res://characters/body_guard.gd")
var skeleton: Skeleton3D
var animation: AnimationPlayer
var face: Node # A20 painted expressions, when this character has them
var guard: RefCounted # keeps this body's arms out of its own torso
var keep_clear := true # false only for before/after captures
## While sitting: the global height of the seat's top surface. The hips are
## placed on it whatever the Sit clip or the body's size (NAN = not on a seat).
var seat_y := NAN
var seat_depth := 0.0 # center to front lip, metres
var _outfit: MeshInstance3D
var _seated_material: ShaderMaterial
const SEAT_GAP := 0.03
var _pivot: Node3D
## Finger curl per hand, 0 = flat, 1 = closed fist. Re-applied every frame,
## because the shared clips carry no finger tracks.
var curl := {"Left": 0.3, "Right": 0.3}
var _fingers := {} # side -> [[bone, local axis], ...]
## Nick 2026-12-11: nobody should stand like a statue. Breathing, a slow
## weight shift and small head turns run on top of every clip. `groove` adds
## sway and head nods to a beat (musicians playing: 0 = still, 1 = lively).
var alive := true
var unfocused := false # Mayor Hale between conversations and scripted scenes.
var _idle_mix := 0.0
var groove := 0.0
var fiddle_expression := false # Musician sets this only for Clem, seated at the Hearth.
var banjo_time := NAN # Includes the unmapped solo.
var body_motion := 1.0 # Rest the instrument without freezing head turns or nods.
const Movement = preload("res://characters/movement_personality.gd")
var movement_profile: StringName = &""
var movement_amount := 1.0
var movement_mood: StringName = &"auto"
var movement_fade := 1.0
var movement_lift := 0.0
var movement_prepare := 0.0
var movement_blocked := false
var bpm := 112.0
var beat_time := NAN # Song seconds since downbeat. Breathing still uses local time.
var _life_t := 0.0
var _seed := 0.0
var _life_before := {}
var _life_written := {}
var dancing := false
var arms_busy := false # A21: musicians hold their instruments, so no waving or pointing
var _holding := false
var _elapsed := 0.0
var _elapsed_last := 0.0
var _base: StringName = &"Idle"
var _gesture: StringName = &""
var _gesture_left := 0.0
const GESTURE_BLEND := 0.3
signal pose_sampled

func setup(glb_path: String, height_m: float) -> void:
	var model := Model.fit(load(glb_path),height_m)
	add_child(model)
	_pivot = model
	skeleton = model.find_children("*","Skeleton3D",true,false)[0]
	assert(skeleton.find_bone("Hips") >= 0,"Import the character with the shared Mixamo BoneMap")
	animation = AnimationPlayer.new()
	# The shared library addresses the unique skeleton within the imported scene.
	model.get_child(0).add_child(animation)
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation.add_animation_library("",CLIPS)
	var views := model.find_children("*","MeshInstance3D",true,false)
	for view: MeshInstance3D in views:
		if view.skin:
			_outfit = view
			guard = BodyGuard.build(skeleton, view)
			break
	_find_fingers()
	_seed = float(hash(glb_path) % 1000) / 1000.0 * TAU
	play(&"Idle")
	animation.advance(0)
	face = FacePaint.attach(self, model, glb_path)
	add_to_group("hearth_villagers")
	add_to_group("speaker_" + glb_path.get_file().get_basename())

## The base clip this villager should be in (Idle, Walk, Sit...). A gesture
## plays over Idle or Sit and hands back to it when done.
func play(clip: StringName) -> void:
	_base = clip
	var target := clip
	if _gesture != &"":
		if clip == &"Idle":
			target = _gesture
		elif clip == &"Sit":
			target = StringName(str(_gesture) + "Sit")
		else:
			_gesture = &"" # walking or running cancels a gesture
	if animation.assigned_animation != target:
		var from_gesture := str(animation.assigned_animation) in GESTURE_NAMES or str(animation.assigned_animation).trim_suffix("Sit") in GESTURE_NAMES
		animation.play(target, GESTURE_BLEND if _gesture != &"" or from_gesture else -1.0)

const GESTURE_NAMES := ["Talk","Nod","Wave","Laugh","Shrug","Point","Think","Proud"]

## A21: nod, wave, laugh... while talking. Ignored while walking.
func gesture(name: StringName) -> void:
	if arms_busy and name in [&"Wave", &"Point"]:
		name = &"Nod"
	if not animation or not animation.has_animation(name) or _base not in [&"Idle", &"Sit"]:
		return
	_gesture = name
	_gesture_left = animation.get_animation(name).length - GESTURE_BLEND
	play(_base)

func _process(delta: float) -> void:
	if animation and is_visible_in_tree():
		_elapsed += delta
		# A short render frame can straddle a release. Sample both edges
		# of the hold immediately even if the 60 Hz pose is not due yet.
		var hold := arms_busy and _base == &"Sit" and _gesture == &"" and body_motion == 0.0
		if _elapsed < 1.0 / 60.0 and hold == _holding:
			return
		if _gesture != &"":
			_gesture_left -= _elapsed
			if _gesture_left <= 0.0:
				_gesture = &""
				play(_base)
		# Keep the Sit clip itself from nudging the instrument through a rest.
		_holding = hold
		animation.advance(0.0 if hold else _elapsed)
		_elapsed_last = _elapsed
		_elapsed = 0
		curl_hands()
		# Ease out promptly when a line, gesture, or dance takes over.
		var relax := (unfocused and alive and not arms_busy and not dancing and groove <= 0.0
			and _gesture == &"" and _base in [&"Idle", &"Sit"])
		_idle_mix = move_toward(_idle_mix, 1.0 if relax else 0.0, _elapsed_last * (1.1 if relax else 4.0))
		_life_t += _elapsed_last
		add_life(_life_t)
		if dancing and not arms_busy and _gesture == &"" and _base in [&"Idle", &"Sit"]:
			Dance.pose(skeleton, beat_time * bpm / 60.0, groove)
		keep_arms_clear()
		pose_sampled.emit()


## Characters re-rigged with fingers (mixamo_fingers.tres) curl them here.
## The curl axis runs across the knuckles (index to little finger).
func _find_fingers() -> void:
	for side in ["Left", "Right"]:
		var chain := []
		var index := skeleton.find_bone(side + "IndexProximal")
		var little := skeleton.find_bone(side + "LittleProximal")
		var thumb := skeleton.find_bone(side + "ThumbDistal")
		if index < 0 or little < 0 or thumb < 0:
			continue
		var across := (skeleton.get_bone_global_rest(little).origin - skeleton.get_bone_global_rest(index).origin).normalized()
		# Anatomy fixes the palm side: curling about Index->Little closes a left
		# hand with a positive angle and a right hand with a negative one.
		var sign := 1.0 if side == "Left" else -1.0
		for finger in ["Index", "Middle", "Ring", "Little"]:
			for part in ["Proximal", "Intermediate", "Distal"]:
				var bone := skeleton.find_bone(side + finger + part)
				if bone >= 0:
					var local := skeleton.get_bone_global_rest(bone).basis.orthonormalized().inverse() * across * sign
					chain.append([bone, local.normalized()])
		_fingers[side] = chain


func curl_hands() -> void:
	for side in _fingers:
		var amount: float = curl[side]
		for pair in _fingers[side]:
			var bone: int = pair[0]
			var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			skeleton.set_bone_pose_rotation(bone, rest * Quaternion(pair[1], amount * 1.35))


## Small living motion on top of the sampled clip, at time t (seconds).
## Bones the clip does not key keep their last pose, so the offset from the
## previous frame is taken back off first: the motion never piles up.
func add_life(t: float) -> void:
	if not alive or not skeleton:
		return
	var k := t + _seed * 3.0
	var rest_weight := smoothstep(0.0, 1.0, _idle_mix)
	var breath := sin(k * TAU / 4.2 + rest_weight * .45 * sin(k * TAU / 13.0))
	var turns := {}
	_add(turns, &"Chest", Vector3.RIGHT, -0.018 * breath)
	_add(turns, &"UpperChest", Vector3.RIGHT, -0.022 * breath)
	_add(turns, &"Spine", Vector3.FORWARD, 0.022 * sin(k * TAU / 7.3))
	_add(turns, &"Spine", Vector3.UP, 0.035 * sin(k * TAU / 9.1 + 1.0))
	_add(turns, &"Neck", Vector3.UP, (1.0 - rest_weight) * 0.07 * sin(k * TAU / 11.0 + 2.0))
	if rest_weight > 0.0:
		# Look to one side, linger, then return. The sternum turns with the gaze.
		var phase := fposmod(k, 15.0)
		var glance := smoothstep(1.0, 1.65, phase) - smoothstep(3.1, 4.0, phase)
		glance -= .78 * (smoothstep(9.0, 9.8, phase) - smoothstep(10.55, 11.4, phase))
		var lean := rest_weight * (.010 if _base == &"Sit" else .030) * sin(k * TAU / 7.3)
		_add(turns, &"Spine", Vector3.FORWARD, lean)
		_add(turns, &"Neck", Vector3.BACK, lean * .75)
		_add(turns, &"Chest", Vector3.UP, .038 * rest_weight * glance)
		_add(turns, &"Neck", Vector3.UP, .137 * rest_weight * glance)
		_add(turns, &"Head", Vector3.RIGHT, .035 * rest_weight * absf(glance))
	_add(turns, &"Head", Vector3.RIGHT, 0.025 * sin(k * TAU / 6.4 + 0.5))
	if fiddle_expression:
		# Look across the fire, then glance down toward the fingerboard.
		_add(turns, &"Head", Vector3.RIGHT, .205 + .072 * sin(k * TAU / 5.8))
		_add(turns, &"Head", Vector3.BACK, -.11)
		_add(turns, &"Neck", Vector3.UP, .12 * sin(k * TAU / 6.9))
	if groove > 0.0:
		var clock := banjo_time if not is_nan(banjo_time) else beat_time
		var beat := (t if is_nan(clock) else clock) * bpm / 60.0 * TAU
		_add(turns, &"Spine", Vector3.FORWARD, 0.07 * groove * sin(beat * 0.5))
		_add(turns, &"Chest", Vector3.RIGHT, 0.05 * groove * (0.5 + 0.5 * sin(beat)))
		_add(turns, &"Chest", Vector3.UP, 0.06 * groove * sin(beat * 0.25 + 0.7))
		_add(turns, &"Head", Vector3.RIGHT, 0.08 * groove * maxf(0.0, sin(beat)))
		_add(turns, &"Neck", Vector3.FORWARD, 0.06 * groove * sin(beat * 0.5 + 1.2))
		if not is_nan(banjo_time):
			# Easy half-time rocking. Let the hat follow a little later.
			_add(turns, &"Spine", Vector3.RIGHT, groove * .051 * cos(beat * .5 - .36))
			_add(turns, &"Chest", Vector3.FORWARD, groove * .058 * sin(beat * .25 - .6))
			_add(turns, &"Neck", Vector3.UP, groove * .11 * cos(beat * .125))
			_add(turns, &"Head", Vector3.RIGHT, groove * (.106 * cos(beat * .5 - .88) - .1))
		if fiddle_expression:
			# Compress into a beat, rebound through the sternum, then let the
			# head catch up. All rotations precede instrument and hand IK.
			var pulse := cos(beat - .34) * .72 + cos(2.0 * beat - .68) * .28
			var accent := groove
			_add(turns, &"Spine", Vector3.RIGHT, accent * (.055 + .060 * pulse))
			_add(turns, &"UpperChest", Vector3.FORWARD, accent * .043 * sin(beat * .5 - .52))
			_add(turns, &"Chest", Vector3.UP, accent * .045 * sin(beat * .5 + .36))
			_add(turns, &"Neck", Vector3.RIGHT, accent * .035 * cos(beat - .80))
			_add(turns, &"Head", Vector3.RIGHT, accent * (.073 + .054 * cos(beat - 1.01)))
	if movement_profile != &"":
		Movement.apply(turns, self, t)
	for bone_name: StringName in [&"Spine", &"Chest", &"UpperChest", &"Neck", &"Head"]:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var current := skeleton.get_bone_pose_rotation(bone)
		if _life_written.has(bone) and current.is_equal_approx(_life_written[bone]):
			current = _life_before[bone]
		_life_before[bone] = current
		var turn: Vector3 = turns.get(bone_name, Vector3.ZERO)
		if bone_name in [&"Spine", &"Chest", &"UpperChest"]:
			turn *= body_motion
		var next := current
		if turn.length() > 0.00001:
			# Axis given in the character's own space, turned into the parent's.
			var parent := skeleton.get_bone_parent(bone)
			var parent_basis := Basis()
			while parent >= 0:
				parent_basis = skeleton.get_bone_pose(parent).basis * parent_basis
				parent = skeleton.get_bone_parent(parent)
			var local := parent_basis.orthonormalized().inverse() * turn
			next = (Quaternion(local.normalized(), local.length()) * current).normalized()
		skeleton.set_bone_pose_rotation(bone, next)
		_life_written[bone] = next


func _add(turns: Dictionary, bone_name: StringName, axis: Vector3, angle: float) -> void:
	turns[bone_name] = turns.get(bone_name, Vector3.ZERO) + axis * angle


## Call after sampling a pose by hand (seek, advance) to push arms out of the body.
func keep_arms_clear() -> void:
	if guard and keep_clear:
		guard.apply()
	sit_on_seat()


## Rest the hips on seat_y (see above). Safe to call every frame.
func sit_on_seat() -> void:
	if not _pivot:
		return
	_pivot.position = Vector3.ZERO
	if is_nan(seat_y) or _base != &"Sit" or not is_inside_tree():
		if seat_depth > 0.0:
			clear_seat()
			seat_depth = 0.0
		return
	var hips := skeleton.find_bone("Hips")
	var t := skeleton.get_bone_pose(hips)
	var parent := skeleton.get_bone_parent(hips)
	while parent >= 0:
		t = skeleton.get_bone_pose(parent) * t
		parent = skeleton.get_bone_parent(parent)
	var hips_y := (skeleton.global_transform * t.origin).y
	_pivot.position.y = (seat_y + SEAT_GAP - hips_y) / maxf(global_basis.get_scale().y, 0.001)
	if seat_depth > 0.0:
		_pivot.position.z = seat_depth - .03
		var edge := global_position + global_basis.z * seat_depth
		edge.y = seat_y
		if guard and keep_clear and not arms_busy:
			guard.clear_seat(skeleton.to_local(edge), skeleton.global_basis.inverse() * global_basis.z)
		fit_seat(edge)


func fit_seat(edge: Vector3) -> void:
	if not _outfit:
		return
	if not _seated_material:
		var base := _outfit.mesh.surface_get_material(0) as StandardMaterial3D
		if not base:
			return
		_seated_material = ShaderMaterial.new()
		_seated_material.shader = preload("res://characters/seat_contact.gdshader")
		_seated_material.set_shader_parameter("cloth", base.albedo_texture)
		_seated_material.set_shader_parameter("tint", base.albedo_color)
	_seated_material.set_shader_parameter("edge", edge)
	_seated_material.set_shader_parameter("forward", global_basis.z.normalized())
	if _outfit.material_override != _seated_material:
		_outfit.material_override = _seated_material


func clear_seat() -> void:
	if _outfit and _seated_material and _outfit.material_override == _seated_material:
		_outfit.material_override = null


## The log ends stand higher than the middle. Measure the surface under
## the sitter in seat space once, independent of the bench's world yaw.
static func seat_edge(seat: Node3D) -> Vector3:
	var edge := Vector3.ZERO
	for view: MeshInstance3D in seat.find_children("*", "MeshInstance3D", true, false):
		var local := seat.global_transform.affine_inverse() * view.global_transform
		for surface in view.mesh.get_surface_count():
			var vertices: PackedVector3Array = view.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point in local * vertices:
				if absf(point.x) < .22:
					edge.y = maxf(edge.y, point.y)
					edge.z = maxf(edge.z, point.z)
	return edge


## Top of a seat's mesh (global y): the highest point of its meshes' bounds.
static func seat_top(seat: Node3D) -> float:
	var top := -INF
	for view: MeshInstance3D in seat.find_children("*", "MeshInstance3D", true, false):
		var box := view.global_transform * view.get_aabb()
		top = maxf(top, box.end.y)
	if seat is MeshInstance3D:
		top = maxf(top, ((seat as MeshInstance3D).global_transform * (seat as MeshInstance3D).get_aabb()).end.y)
	return top
