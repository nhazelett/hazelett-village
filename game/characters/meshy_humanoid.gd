extends Node3D
## Import Mixamo characters with mixamo_humanoid.tres on their Skeleton3D.
## Their canonical bone rests accept the same Godot animation library as the cast.
const Model = preload("res://art/meshy/meshy_model.gd")
const CLIPS = preload("res://characters/villager_clips.res")
var skeleton: Skeleton3D
var animation: AnimationPlayer
var _hand_tips: PackedInt32Array
var _elapsed := 0.0
signal pose_sampled

func setup(glb_path: String, height_m: float) -> void:
	var model := Model.fit(load(glb_path),height_m)
	add_child(model)
	skeleton = model.find_children("*","Skeleton3D",true,false)[0]
	assert(skeleton.find_bone("Hips") >= 0,"Import the character with the shared Mixamo BoneMap")
	# On the reduced Meshy rigs Middle4 is the tip of the entire sculpted hand.
	# The importer names it MiddleProximal. Curling it folds the weighted fingertips.
	for side in ["Left","Right"]:
		var index := skeleton.find_bone(side+"MiddleProximal")
		if index >= 0 and skeleton.get_bone_children(index).is_empty() and skeleton.find_bone(side+"IndexProximal") < 0:
			_hand_tips.append(index)
	animation = AnimationPlayer.new()
	# The shared library addresses the unique skeleton within the imported scene.
	model.get_child(0).add_child(animation)
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation.add_animation_library("",CLIPS)
	play(&"Idle")
	animation.advance(0)
	relax_fingers()

func relax_fingers() -> void:
	for index in _hand_tips:
		skeleton.reset_bone_pose(index)

func play(clip: StringName) -> void:
	if animation.assigned_animation != clip:
		animation.play(clip)

func _process(delta: float) -> void:
	if animation and is_visible_in_tree():
		_elapsed += delta
		if _elapsed < 1.0 / 60.0:
			return
		animation.advance(_elapsed)
		relax_fingers()
		_elapsed = 0
		pose_sampled.emit()
