extends GutTest

const Musician = preload("res://world/evening/musician.gd")
# Measurements of banjo.glb, independent of the hand targets. Correct the
# baked angle so XY is the drum face, Y along the neck, +Z towards the crowd.
const CENTER := Vector3(0, -.29, .15)
const RADIUS := .232
const FRONT := .066
const BRIDGE := Vector3(0, -.04, .064)
const NECK := Vector3(0, .20, .061)


func test_bramble_reaches_over_the_rim_and_picks_a_whole_strum() -> void:
	var actor := Musician.new()
	add_child_autofree(actor)
	actor.position = Vector3(3, 0, -4)
	actor.rotation.y = -1.82
	actor.bench = Musician.Props.kit(actor, "bench", Vector3.ZERO)
	actor.setup("bramble")
	actor.playing = true
	var nearest := INF
	var farthest := 0.0
	var low := INF
	var high := -INF
	var worst_body := 0.0
	var scale_m := actor.instrument.global_basis.x.length()
	# Settle into Sit. Run the actual animation, sway, IK and body guard.
	# Two seconds covers two full strokes, including both reversals.
	for frame in 150:
		actor._process(1.0 / 60)
		actor.model._process(1.0 / 60)
		if frame < 30:
			continue
		var instrument := actor.global_transform.affine_inverse() * actor.instrument.global_transform
		var drum := instrument * Transform3D(Basis(Vector3.RIGHT, -.49), CENTER)
		var local := drum.affine_inverse()
		if frame == 30:
			var neck := drum.basis.y.normalized()
			assert_between(rad_to_deg(asin(neck.y)), 25.0, 30.0, "Neck rises to his left")
			assert_gt(neck.x, .8)
			assert_gt(drum.basis.z.normalized().z, .9, "Head faces the audience")
			assert_gt(drum.basis.z.y, 0.0, "Tilted up")
			var thigh := Geometry3D.get_closest_point_to_segment(drum.origin,
				actor._joint("RightUpperLeg"), actor._joint("RightLowerLeg"))
			assert_between(drum.origin.y - thigh.y, .28, .33, "Drum rests above right thigh")
			assert_lt(absf(drum.origin.x - thigh.x), .04)
		var index := local * actor._joint("mixamorig_LeftHandIndex4")
		var thumb := local * actor._joint("LeftThumbDistal")
		assert_between(index.y, .50, .68, "High on the neck")
		assert_gt(index.z, .05, "Finger over the board")
		assert_lt(thumb.z, 0.0, "Thumb behind the neck")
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
		var tip := local * actor._joint("mixamorig_RightHandMiddle4")
		var string := Geometry3D.get_closest_point_to_segment(tip, BRIDGE, NECK)
		assert_between(tip.y, BRIDGE.y, NECK.y, "Picks between bridge and neck")
		assert_gt(tip.z, string.z, "Fingers on the audience side")
		farthest = maxf(farthest, tip.distance_to(string) * scale_m)
		low = minf(low, tip.x * scale_m)
		high = maxf(high, tip.x * scale_m)
		worst_body = maxf(worst_body, actor.model.guard.worst())
	print("Banjo in metres | arm clearance %.4f | tip gap %.4f | stroke %.4f" % [nearest, farthest, high - low])
	assert_gt(nearest, .04, "Room for the forearm outside the pot")
	assert_lt(farthest, .03, "Picking fingertip within 3 cm throughout")
	assert_gt(high - low, .018, "Fingers actually travel across the strings")
	assert_lt(worst_body, .006, "Neither arm enters the torso")
