extends Node3D
## Import Mixamo characters with mixamo_humanoid.tres on their Skeleton3D.
## Their canonical bone rests accept the same Godot animation library as the cast.
const Model = preload("res://art/meshy/meshy_model.gd")
const CLIPS = preload("res://characters/villager_clips.res")
const FacePaint = preload("res://characters/face_paint.gd")
var skeleton: Skeleton3D
var animation: AnimationPlayer
var face: Node # A20 painted expressions, when this character has them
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
	skeleton = model.find_children("*","Skeleton3D",true,false)[0]
	assert(skeleton.find_bone("Hips") >= 0,"Import the character with the shared Mixamo BoneMap")
	animation = AnimationPlayer.new()
	# The shared library addresses the unique skeleton within the imported scene.
	model.get_child(0).add_child(animation)
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation.add_animation_library("",CLIPS)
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
		pose_sampled.emit()
