extends GutTest
const Human = preload("res://characters/meshy_humanoid.gd")
const Musician = preload("res://world/evening/musician.gd")
const Wagon = preload("res://world/evening/evening_wagon.gd")

func test_every_villager_uses_the_same_humanoid_library_and_moves_in_idle() -> void:
	for id: String in ["bramble","clem","mayor"]:
		var actor := Human.new()
		add_child_autofree(actor)
		actor.setup("res://art/meshy/characters/%s.glb" % id,1.8)
		assert_not_null(actor.skeleton,id)
		for bone: String in ["Hips","Head","LeftHand","RightHand"]:
			assert_gte(actor.skeleton.find_bone(bone),0,id+" "+bone)
		assert_same(actor.animation.get_animation_library(""),Human.CLIPS)
		assert_eq(actor.animation.current_animation,&"Idle")
		var hip := actor.skeleton.find_bone("Hips")
		var before := actor.skeleton.get_bone_global_pose(hip)
		actor.animation.advance(.45)
		assert_false(before.is_equal_approx(actor.skeleton.get_bone_global_pose(hip)))
		for clip in ["Walk","Sit"]:
			actor.play(clip)
			actor.animation.advance(.2)
			assert_eq(actor.animation.current_animation,StringName(clip))

func test_seated_feet_and_instrument_contacts_across_a_stroke() -> void:
	for id: String in ["bramble","clem"]:
		var actor := Musician.new()
		add_child_autofree(actor)
		actor.setup(id)
		actor.playing = true
		for t: float in [0,.22,.65]:
			actor.set_pose(t)
			for side in ["Left","Right"]:
				var ankle := actor._joint(side+"Foot")
				assert_gt(actor._joint(side+"LowerLeg").y-ankle.y,.24,id+" shin")
			assert_lt(actor._joint("LeftHand").distance_to(actor.instrument.to_global(actor._left_grip)),.14,id+" left grip")
			if id=="clem":
				assert_true(actor.bow.get_parent() is BoneAttachment3D)
				assert_eq(actor.bow.get_parent().bone_name,&"RightHand")
				var bridge := actor.instrument.to_global(actor._bridge)
				var nearest := Geometry3D.get_closest_point_to_segment(bridge,actor.bow.to_global(Vector3.ZERO),actor.bow.to_global(Vector3.RIGHT*.54))
				assert_lt(nearest.distance_to(bridge),.10,"Bow crosses the strings")
			else:
				assert_lt(actor._joint("RightHand").distance_to(actor.instrument.to_global(actor._bridge)),.14,"Strumming hand")
		assert_true(actor.instrument.get_parent() is BoneAttachment3D)

func test_wagon_ox_walks_by_distance_and_parks_at_the_first_frame() -> void:
	var wagon := Wagon.new()
	add_child_autofree(wagon)
	assert_true(wagon.gait.has_animation("Walking"))
	var sk := wagon.ox.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var toe := sk.find_bone("frontToe.L")
	wagon.place_on_road(0,true)
	var start := sk.get_bone_global_pose(toe)
	wagon.place_on_road(.38,true)
	assert_false(start.is_equal_approx(sk.get_bone_global_pose(toe)))
	wagon.place_on_road(0,false)
	assert_false(wagon.gait.is_playing())
	assert_true(start.is_equal_approx(sk.get_bone_global_pose(toe)))
