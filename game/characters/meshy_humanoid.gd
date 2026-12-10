extends Node3D
## Import Mixamo characters with mixamo_humanoid.tres on their Skeleton3D.
## Their canonical bone rests accept the same Godot animation library as the cast.
const Model = preload("res://art/meshy/meshy_model.gd")
const CLIPS = preload("res://characters/villager_clips.res")
const FacePaint = preload("res://characters/face_paint.gd")
var skeleton: Skeleton3D
var animation: AnimationPlayer
var face: Node # A20 painted expressions, when this character has them
var _elapsed := 0.0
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

func play(clip: StringName) -> void:
	if animation.assigned_animation != clip:
		animation.play(clip)

func _process(delta: float) -> void:
	if animation and is_visible_in_tree():
		_elapsed += delta
		if _elapsed < 1.0 / 60.0:
			return
		animation.advance(_elapsed)
		_elapsed = 0
		pose_sampled.emit()
