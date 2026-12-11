extends Node3D
## Import Mixamo characters with mixamo_humanoid.tres on their Skeleton3D.
## Their canonical bone rests accept the same Godot animation library as the cast.
const Model = preload("res://art/meshy/meshy_model.gd")
const CLIPS = preload("res://characters/villager_clips.res")
const FacePaint = preload("res://characters/face_paint.gd")
const BodyGuard = preload("res://characters/body_guard.gd")
var skeleton: Skeleton3D
var animation: AnimationPlayer
var face: Node # A20 painted expressions, when this character has them
var guard: RefCounted # keeps this body's arms out of its own torso
var keep_clear := true # false only for before/after captures
## While sitting: the global height of the seat's top surface. The hips are
## placed on it whatever the Sit clip or the body's size (NAN = not on a seat).
var seat_y := NAN
const SEAT_GAP := 0.03
var _pivot: Node3D
var arms_busy := false # A21: musicians hold their instruments, so no waving or pointing
var _elapsed := 0.0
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
			guard = BodyGuard.build(skeleton, view)
			break
	play(&"Idle")
	animation.advance(0)
	face = FacePaint.attach(self, model, glb_path)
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
		if _elapsed < 1.0 / 60.0:
			return
		if _gesture != &"":
			_gesture_left -= _elapsed
			if _gesture_left <= 0.0:
				_gesture = &""
				play(_base)
		animation.advance(_elapsed)
		_elapsed = 0
		keep_arms_clear()
		pose_sampled.emit()


## Call after sampling a pose by hand (seek, advance) to push arms out of the body.
func keep_arms_clear() -> void:
	if guard and keep_clear:
		guard.apply()
	sit_on_seat()


## Rest the hips on seat_y (see above). Safe to call every frame.
func sit_on_seat() -> void:
	if not _pivot:
		return
	_pivot.position.y = 0.0
	if is_nan(seat_y) or _base != &"Sit" or not is_inside_tree():
		return
	var hips := skeleton.find_bone("Hips")
	var t := skeleton.get_bone_pose(hips)
	var parent := skeleton.get_bone_parent(hips)
	while parent >= 0:
		t = skeleton.get_bone_pose(parent) * t
		parent = skeleton.get_bone_parent(parent)
	var hips_y := (skeleton.global_transform * t.origin).y
	_pivot.position.y = (seat_y + SEAT_GAP - hips_y) / maxf(global_basis.get_scale().y, 0.001)


## Top of a seat's mesh (global y): the highest point of its meshes' bounds.
static func seat_top(seat: Node3D) -> float:
	var top := -INF
	for view: MeshInstance3D in seat.find_children("*", "MeshInstance3D", true, false):
		var box := view.global_transform * view.get_aabb()
		top = maxf(top, box.end.y)
	if seat is MeshInstance3D:
		top = maxf(top, ((seat as MeshInstance3D).global_transform * (seat as MeshInstance3D).get_aabb()).end.y)
	return top
