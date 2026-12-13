extends RefCounted
## A temporary layer over the settler's normal breathing and body fit. The
## skeleton discards modifier changes after each frame, including on a seek.
const ComboPose = preload("res://world/combo_pose.gd")


static func apply(body: Node3D, weight: float) -> void:
	if not is_instance_valid(body):
		return
	# Smoke echoes have the same visual as the player, without its node name.
	for visual in body.get_children():
		var sk := visual.get_node_or_null("Model/Rig/GeneralSkeleton") as Skeleton3D
		if not sk:
			continue
		var pose := sk.get_node_or_null("StagCrouch") as Crouch
		if weight <= 0.0:
			if pose:
				sk.remove_child(pose)
				pose.queue_free()
			return
		if not pose:
			var combo := sk.get_node_or_null("ComboPose") as ComboPose
			if not combo:
				return
			pose = Crouch.new()
			pose.name = "StagCrouch"
			pose.solver = combo
			sk.add_child(pose)
		pose.amount = minf(weight, 1.0)
		return


class Crouch extends SkeletonModifier3D:
	var solver: ComboPose
	var amount: float

	func _process_modification_with_delta(_delta: float) -> void:
		var sk := get_skeleton()
		var visual := solver.model.get_parent()
		if solver.active or visual.swing.active or visual.action != &"" or visual._downed:
			return
		var left := sk.get_bone_global_pose(sk.find_bone("LeftFoot"))
		var right := sk.get_bone_global_pose(sk.find_bone("RightFoot"))
		var hips := sk.find_bone("Hips")
		var pelvis := sk.get_bone_global_pose(hips)
		pelvis.origin += Vector3(-0.02, -0.41, -0.24) * amount
		sk.set_bone_global_pose(hips, pelvis)
		# Sit back over the trailing heel. Let the chin lift toward the stag.
		for entry in [["Hips", 16.0], ["Spine", 11.0], ["Chest", 6.0], ["Neck", -27.0], ["Head", -25.0]]:
			var bone := sk.find_bone(entry[0])
			var at := sk.get_bone_global_pose(bone)
			at.basis = Basis(Vector3.RIGHT, deg_to_rad(entry[1]) * amount) * at.basis
			sk.set_bone_global_pose(bone, at)
		_place(sk, "Left", left, 1.0)
		_place(sk, "Right", right, -1.0)
		visual.physique.guard.apply()

	func _place(sk: Skeleton3D, side: String, foot: Transform3D, sign_x: float) -> void:
		# Reuse the existing leg and arm solver, preserving both sole angles.
		var knee := side + "LowerLeg"
		var ankle := side + "Foot"
		var pole := Vector3(0.32, 0.0, 1.0) if side == "Left" else Vector3(-0.94, 0.0, 1.0)
		_bend(sk, side + "UpperLeg", knee, ankle, foot.origin, pole)
		sk.set_bone_global_pose(sk.find_bone(ankle), foot)

		# Rest one hand over the forward knee, offer the other gently.
		var upper := side + "UpperArm"
		var hand := side + "Hand"
		var shoulder := sk.get_bone_global_pose(sk.find_bone(upper)).origin
		var wrist := sk.get_bone_global_pose(sk.find_bone(hand))
		var target := sk.get_bone_global_pose(sk.find_bone(knee)).origin + Vector3(0.035, 0.11, -0.02)
		var palm := Basis(Vector3.UP, -0.18) * Basis(Vector3.RIGHT, 1.92)
		if side == "Right":
			target = shoulder + Vector3(-0.04, -0.166, 0.422)
			palm = Basis(Vector3.RIGHT, 1.52) * Basis(Vector3.UP, 2.4)
		target = wrist.origin.lerp(target, amount)
		if side == "Left":
			# Clear the rising knee before settling on it.
			target += Vector3(0.03, 0.12, 0.09) * sin(PI * amount)
		_bend(sk, upper, side + "LowerArm", hand, target, Vector3(sign_x * 0.75, -0.65, -1.0))
		var at := sk.get_bone_global_pose(sk.find_bone(hand))
		at.basis = wrist.basis.slerp(palm, amount)
		sk.set_bone_global_pose(sk.find_bone(hand), at)

	# Blend the bend plane from the animation too, so a tiny weight doesn't
	# suddenly turn an elbow or knee toward its resting direction.
	func _bend(sk: Skeleton3D, top: String, joint: String, tip: String, target: Vector3, pole: Vector3) -> void:
		var start := sk.get_bone_global_pose(sk.find_bone(top)).origin
		var axis := start.direction_to(sk.get_bone_global_pose(sk.find_bone(tip)).origin)
		var delta := sk.get_bone_global_pose(sk.find_bone(joint)).origin - start
		var bend := delta.slide(axis).normalized().lerp(pole, amount)
		solver._two_bone(sk, top, joint, tip, target, bend)
