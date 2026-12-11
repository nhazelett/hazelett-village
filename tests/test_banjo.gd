extends GutTest

const Musician = preload("res://world/evening/musician.gd")
# Measurements of banjo.glb, independent of the hand targets. Correct the
# baked angle so XY is the drum face, Y along the neck, +Z towards the crowd.
const CENTER := Vector3(0, -.29, .15)
const RADIUS := .232
const FRONT := .066
const BRIDGE := Vector3(0, -.04, .064)
const NECK := Vector3(0, .20, .061)
const FRAMES := 120 # Two seconds at 60 fps, including both stroke reversals.


func _player() -> Musician:
	var actor := Musician.new()
	add_child_autofree(actor)
	actor.position = Vector3(3, 0, -4)
	actor.rotation.y = -1.82
	actor.bench = Musician.Props.kit(actor, "bench", Vector3.ZERO)
	actor.setup("bramble")
	actor.playing = true
	for frame in 30:
		_step(actor)
	return actor


func _step(actor: Musician) -> void:
	actor._process(1.0 / 60)
	actor.model._process(1.0 / 60)


func _drum(actor: Musician) -> Transform3D:
	var instrument := actor.global_transform.affine_inverse() * actor.instrument.global_transform
	return instrument * Transform3D(Basis(Vector3.RIGHT, -.49), CENTER)


func test_forearm_crosses_over_the_rim_outside_the_drum() -> void:
	var actor := _player()
	var nearest := INF
	var scale_m := actor.instrument.global_basis.x.length()
	for frame in FRAMES:
		_step(actor)
		var local := _drum(actor).affine_inverse()
		var elbow := local * actor._joint("RightLowerArm")
		var wrist := local * actor._joint("RightHand")
		# The projected forearm must enter the circle through its upper arc,
		# while the sleeve passes in front of the lip. A side reach fails too.
		var crossing := Geometry2D.segment_intersects_circle(
			Vector2(elbow.x, elbow.y), Vector2(wrist.x, wrist.y), Vector2.ZERO, RADIUS)
		assert_between(crossing, 0.0, 1.0, "Forearm crosses the rim")
		var rim := elbow.lerp(wrist, crossing)
		assert_lt(rim.x, -.19, "Crosses the top of the drum")
		assert_gt(rim.z, FRONT, "Passes in front of the lip")
		# Distance from the entire forearm to a cylinder enclosing the pot.
		for i in 33:
			var p := elbow.lerp(wrist, i / 32.0)
			var radial := maxf(0, Vector2(p.x, p.y).length() - RADIUS)
			var forward := maxf(0, p.z - FRONT)
			nearest = minf(nearest, Vector2(radial, forward).length() * scale_m)
	print("Minimum forearm clearance %.4f m" % nearest)
	assert_gt(nearest, .04, "Room for the forearm outside the pot")


func test_picking_pad_stays_within_three_cm_of_strings() -> void:
	var actor := _player()
	var farthest := 0.0
	var low := INF
	var high := -INF
	var scale_m := actor.instrument.global_basis.x.length()
	for frame in FRAMES:
		_step(actor)
		var local := _drum(actor).affine_inverse()
		var tip := local * actor._joint("mixamorig_RightHandMiddle4")
		var string := Geometry3D.get_closest_point_to_segment(tip, BRIDGE, NECK)
		assert_between(tip.y, BRIDGE.y, NECK.y, "Picks between bridge and neck")
		assert_gt(tip.z, string.z, "Fingers on the audience side")
		farthest = maxf(farthest, tip.distance_to(string) * scale_m)
		low = minf(low, tip.x * scale_m)
		high = maxf(high, tip.x * scale_m)
	print("Maximum tip gap %.4f m, stroke %.4f m" % [farthest, high - low])
	assert_lt(farthest, .03, "Picking fingertip within 3 cm throughout")
	assert_gt(high - low, .018, "Fingers actually travel across the strings")


func test_fretting_hand_wraps_high_on_the_neck() -> void:
	var actor := _player()
	for frame in FRAMES:
		_step(actor)
		var local := _drum(actor).affine_inverse()
		var index := local * actor._joint("mixamorig_LeftHandIndex4")
		var thumb := local * actor._joint("LeftThumbDistal")
		assert_between(index.y, .50, .68, "High on the neck")
		assert_gt(index.z, .05, "Finger over the board")
		assert_lt(thumb.z, 0.0, "Thumb behind the neck")


func test_drum_rests_on_right_thigh_outside_legs_and_belly() -> void:
	var actor := _player()
	var gap := INF
	for frame in FRAMES:
		_step(actor)
		var drum := _drum(actor)
		var neck := drum.basis.y.normalized()
		assert_between(rad_to_deg(asin(neck.y)), 25.0, 30.0, "Neck rises to his left")
		assert_gt(neck.x, .8)
		assert_gt(drum.basis.z.normalized().z, .9, "Head faces the audience")
		assert_gt(drum.basis.z.y, 0.0, "Tilted up")
		var thigh := Geometry3D.get_closest_point_to_segment(drum.origin,
			actor._joint("RightUpperLeg"), actor._joint("RightLowerLeg"))
		assert_between(drum.origin.y - thigh.y, .28, .33, "Drum rests above right thigh")
		assert_lt(absf(drum.origin.x - thigh.x), .04)
		if frame % 30 == 0:
			gap = minf(gap, _body_gap(actor, drum))
	assert_true(is_finite(gap), "Sampled the clothed mesh")
	assert_gte(gap, 0.0, "No thigh or torso vertices inside the drum")


# Skin the trousers and coat in drum space at four points in the sway.
# The solid barrel is slightly smaller than the protruding metal rim.
func _body_gap(actor: Musician, drum: Transform3D) -> float:
	var view := actor.model._outfit
	var arrays := view.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var poses: Array[Transform3D] = []
	var body: Array[bool] = []
	for b in view.skin.get_bind_count():
		var idx := actor.skeleton.find_bone(view.skin.get_bind_name(b))
		if idx < 0:
			idx = view.skin.get_bind_bone(b)
		var joint := actor.skeleton.get_bone_name(idx)
		body.append(joint in [&"Hips", &"Spine", &"Chest", &"UpperChest", &"RightUpperLeg", &"LeftUpperLeg"])
		var pose := actor.skeleton.get_bone_global_pose(idx) * view.skin.get_bind_pose(b)
		poses.append(drum.affine_inverse() * actor._rig * pose)
	var gap := INF
	var count := weights.size() / vertices.size()
	for i in vertices.size():
		var owner := i * count
		for k in range(1, count):
			if weights[i * count + k] > weights[owner]:
				owner = i * count + k
		if not body[bones[owner]]:
			continue
		var p := Vector3.ZERO
		for k in range(i * count, (i + 1) * count):
			p += (poses[bones[k]] * vertices[i]) * weights[k]
		gap = minf(gap, maxf(Vector2(p.x, p.y).length() - .22, absf(p.z + .01) - .07))
	return gap


func test_right_shoulder_stays_at_seated_idle_height() -> void:
	var actor := _player()
	# Sample the unmodified Sit clip before the hand targets are applied.
	actor.model.animation.seek(.5, true)
	var idle := actor._joint("RightUpperArm").y
	var collar := actor._joint("RightShoulder").y
	var joint := actor.skeleton.find_bone("RightShoulder")
	var rest := actor.skeleton.get_bone_rest(joint).basis.get_rotation_quaternion()
	var height := 0.0
	var turn := 0.0
	for frame in FRAMES:
		_step(actor)
		height = maxf(height, absf(actor._joint("RightUpperArm").y - idle))
		height = maxf(height, absf(actor._joint("RightShoulder").y - collar))
		turn = maxf(turn, rest.angle_to(actor.skeleton.get_bone_pose_rotation(joint)))
	print("Shoulder height change %.4f m, turn %.3f degrees" % [height, rad_to_deg(turn)])
	assert_lt(height, .03)
	assert_lte(rad_to_deg(turn), 15.01)


func test_right_elbow_and_both_arms_clear_the_coat_throughout() -> void:
	var actor := _player()
	var worst_body := 0.0
	var right := 0.0
	assert_true(actor.model.guard.ready)
	for frame in FRAMES:
		_step(actor)
		worst_body = maxf(worst_body, actor.model.guard.worst())
		for point in actor.model.guard.arm_points("Right"):
			right = maxf(right, actor.model.guard.depth(point).depth)
	print("Right arm penetration %.4f m, both arms %.4f m" % [right, worst_body])
	assert_lt(right, .006, "Picking arm clears the coat")
	assert_lt(worst_body, .006, "Neither arm enters the torso")


func test_grip_without_extra_mixamo_fingertips() -> void:
	var actor := _player()
	for bone in ["mixamorig_RightHandMiddle4", "mixamorig_LeftHandThumb4", "mixamorig_RightHandThumb4"]:
		actor._bone.erase(bone)
	actor._pick_tip = actor._finger_end("Right", "Middle")
	assert_eq(actor._pick_tip, "RightMiddleDistal")
	for side in ["Right", "Left"]:
		actor._thumb_tip[side] = actor._finger_end(side, "Thumb")
		assert_eq(actor._thumb_tip[side], side + "ThumbDistal")
	_step(actor)
	assert_true(actor._joint(actor._pick_tip).is_finite())
