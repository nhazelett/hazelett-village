extends RefCounted
## Four beats, two shoulder lifts and a double bounce. Each half-beat key
## aims the elbow and wrist (out, up, forward). The opposite hand answers
## one beat later. Keep feet and hips on the underlying Idle or Sit clip.
const ELBOW := [
	Vector3(.46, -.78, .55), Vector3(.61, -.59, .52),
	Vector3(.65, -.38, .59), Vector3(.51, -.67, .58),
	Vector3(.4, -.8, .5), Vector3(.56, -.68, .56),
	Vector3(.69, -.49, .46), Vector3(.56, -.65, .47),
]
const WRIST := [
	Vector3(-.24, .05, .96), Vector3(-.28, .59, .77),
	Vector3(.05, .83, .55), Vector3(-.08, .25, .96),
	Vector3(-.24, .03, .93), Vector3(-.13, .56, .81),
	Vector3(-.08, .21, .94), Vector3(-.18, .51, .75),
]


static func pose(rig: Skeleton3D, beat: float, energy: float) -> void:
	for side in ["Right", "Left"]:
		var phase := fposmod(beat * 2.0 + (2 if side == "Left" else 0), ELBOW.size())
		var i := floori(phase)
		var j := (i + 1) % ELBOW.size()
		var f := smoothstep(0, 1, phase - i)
		var mirror := Vector3(-1 if side == "Right" else 1, 1, 1)
		var upper := rig.find_bone(side + "UpperArm")
		var lower := rig.find_bone(side + "LowerArm")
		var hand := rig.find_bone(side + "Hand")
		var weight := smoothstep(0.0, 1.35, energy)
		_aim(rig, upper, lower, ELBOW[i].lerp(ELBOW[j], f) * mirror, weight)
		_aim(rig, lower, hand, WRIST[i].lerp(WRIST[j], f) * mirror, weight)


static func _aim(rig: Skeleton3D, bone: int, child: int, direction: Vector3, weight: float) -> void:
	var current := rig.get_bone_global_pose(bone)
	var axis := current.origin.direction_to(rig.get_bone_global_pose(child).origin)
	var rotation := Quaternion(axis, direction.normalized())
	var parent := rig.get_bone_global_pose(rig.get_bone_parent(bone)).basis.get_rotation_quaternion()
	var goal := parent.inverse() * rotation * current.basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(goal.normalized(), weight))
