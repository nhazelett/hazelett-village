extends SkeletonModifier3D
## The sword socket and the closed hand use the same coordinate system.
## The combo layer owns the wrist. Only the digits are posed here, including
## during idle and locomotion, while the sword is actually visible.

# Segment directions around the handle in degrees from the knuckles toward
# the palm. Each chain bends independently to suit the settler's finger lengths.
const FINGERS := {
	"index_01_r": [64, 98, 145],
	"RightMiddleProximal": [75, 108, 157],
	"ring_01_r": [80, 106, 155],
	"pinky_01_r": [65, 100, 142],
}
const THUMB := [Vector3(27, 21, -31), Vector3(23, 8, -31), Vector3(32, -11, -16)]

# In RightHand space. +X points out toward the knuckles, +Y through the
# closed fist toward the index finger, +Z out of the back of the hand.
var socket := Transform3D.IDENTITY
var blade_span := 0.0
var _rotations: Dictionary[int, Quaternion] = {}
var _shield_rotations: Dictionary[int, Quaternion] = {}
var _hand := -1
var _model: Node3D
var _grip := Vector3.ZERO
var _palm := Vector3.ZERO
var left_socket := Transform3D.IDENTITY


func setup(sk: Skeleton3D) -> void:
	_hand = sk.find_bone("RightHand")
	if _hand < 0:
		return
	_cache_hand(sk, false)
	_cache_hand(sk, true)


func _other(finger: String, left: bool) -> String:
	return finger.replace("_r", "_l").replace("Right", "Left") if left else finger


func _cache_hand(sk: Skeleton3D, left: bool) -> void:
	var knuckles := {}
	var centre := Vector3.ZERO
	for finger: String in FINGERS:
		var bone := sk.find_bone(_other(finger, left))
		if bone < 0:
			return
		var point := sk.get_bone_rest(bone).origin
		knuckles[finger] = point
		centre += point * 0.25
	var y: Vector3 = (knuckles.index_01_r - knuckles.pinky_01_r).normalized()
	var x := centre.slide(y).normalized()
	var z := x.cross(y)
	# Measured on the shared settler hand. Body scaling also scales this socket.
	if left:
		left_socket = Transform3D(Basis(x, y, z), centre - x * 0.023 + z * 0.037)
	else:
		socket = Transform3D(Basis(x, y, z), centre - x * 0.023 - z * 0.037)
	# Reflect the curl on the shield side. Never drive either hand without
	# the corresponding item.
	var frame := Basis(x, y, -z if left else z)
	var rotations := _shield_rotations if left else _rotations
	for finger: String in FINGERS:
		var directions: Array[Vector3] = []
		for angle: int in FINGERS[finger]:
			directions.append(Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(angle)))
		_pose_chain(sk, sk.find_bone(_other(finger, left)), directions, frame, rotations)
	_pose_chain(sk, sk.find_bone(_other("thumb_01_r", left)), THUMB, frame, rotations)


# Cache absolute joint rotations from the rest pose once. The imported idle
# and walk clips must not add their own bends to the closed fist.
func _pose_chain(sk: Skeleton3D, bone: int, directions: Array, frame: Basis, rotations: Dictionary) -> void:
	var parent := Basis.IDENTITY
	for direction: Vector3 in directions:
		if bone < 0:
			return
		var children := sk.get_bone_children(bone)
		if children.is_empty():
			return
		var rest := parent * sk.get_bone_rest(bone).basis.orthonormalized()
		var before := rest * sk.get_bone_rest(children[0]).origin.normalized()
		var target := frame * direction.normalized()
		var posed := Basis(Quaternion(before, target)) * rest
		rotations[bone] = (parent.transposed() * posed).get_rotation_quaternion()
		parent = posed
		bone = children[0]


func equip(holder: Node3D, model: Node3D, grip: Vector3) -> void:
	holder.transform = socket * holder.transform
	_model = model
	_grip = grip
	active = _hand >= 0


func release() -> void:
	active = false
	_model = null


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	for bone: int in _rotations:
		sk.set_bone_pose_rotation(bone, _rotations[bone])
	if sk.has_node("ShieldArm"):
		for joint: int in _shield_rotations:
			sk.set_bone_pose_rotation(joint, _shield_rotations[joint])
	_palm = sk.get_bone_global_pose(_hand) * socket.origin


## The two-hand modifier supplies both wrists. Reuse the bind-calibrated
## finger and thumb rotations without equipping a sword or a shield.
func close_both(sk: Skeleton3D) -> void:
	for poses in [_rotations, _shield_rotations]:
		for bone: int in poses:
			sk.set_bone_pose_rotation(bone, poses[bone])


func joint_count() -> int:
	return _rotations.size()


## Sample after the skeleton and its BoneAttachment3D have updated.
## This tests the model's grip point against the final palm, not mesh clipping.
func contact_error() -> float:
	if not active or not is_instance_valid(_model):
		return INF
	return _model.to_global(_grip).distance_to(get_skeleton().to_global(_palm))
