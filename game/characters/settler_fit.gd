extends SkeletonModifier3D
## Runs after the clip and before Combo Studio / two-hand IK. Moving the
## shoulder joint carries the whole arm, including its hand attachment.
var visual: Node3D

func _process_modification_with_delta(_delta: float) -> void:
	apply()


func apply() -> void:
	var body = visual.physique
	var sk := get_skeleton()
	for side in ["Left","Right"]:
		var bone := sk.find_bone(side+"UpperArm")
		var rest := sk.get_bone_rest(bone).origin
		sk.set_bone_pose_position(bone,rest + rest.normalized()*body.span)
	if visual.animation.assigned_animation in [&"Idle",&"move/Jog",&"move/Walk",&"move/SprintB"]:
		var hips := sk.find_bone("Hips")
		var at := sk.get_bone_global_pose(hips)
		at.origin.y -= minf(.055,preload("res://characters/body_contact.gd").floor_y(sk,visual.mesh))
		sk.set_bone_global_pose(hips,at)
	if not visual.swing.active and not visual.combo.active:
		body.guard.apply()
