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
				# The bow is its own stick lying on the strings: its hair never
				# sinks below the fiddle top, and the right hand holds the frog.
				var top := actor.instrument.to_global(actor.STRINGS)
				var face := actor.instrument.global_transform.basis.z.normalized()
				for along in [0.0,.15,.3,.45,.54]:
					var hair := actor.bow.to_global(Vector3(along,-.017,0))
					var ahead := (hair-top).dot(actor.instrument.global_transform.basis.y.normalized())
					if absf(ahead) < .02:
						assert_gt((hair-top).dot(face),-.004,"Bow rides over the strings, not through the fiddle")
				assert_lt(actor._joint("RightHand").distance_to(actor.bow.to_global(Vector3(.05,0,0))),.14,"Bow hand on the frog")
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

func test_playing_for_a_full_song_preserves_the_imported_bone_scales() -> void:
	for id: String in ["bramble","clem"]:
		var actor := Musician.new()
		add_child_autofree(actor)
		actor.setup(id)
		# Reproduce long performances and transitions without waiting on wall time.
		var palms := [actor.skeleton.find_bone("LeftHand"),actor.skeleton.find_bone("RightHand")]
		var start_scales := {}
		for palm: int in palms:
			start_scales[palm] = actor.skeleton.get_bone_global_pose(palm).basis.get_scale()
		for frame in 9000:
			actor.playing = frame % 260 < 200
			if frame % 211 == 0:
				actor.seated = not actor.seated
				actor.set_pose(frame/60.0)
			actor._process(1.0/60)
			actor.model._process(1.0/60)
		for palm: int in palms:
			var pose := actor.skeleton.get_bone_global_pose(palm)
			assert_true(pose.is_finite(),id+" palm")
			assert_lt(pose.basis.get_scale().distance_to(start_scales[palm]),.001,id+" palm scale")

func test_performance_keeps_hips_on_the_actual_seat_and_fingers_curled() -> void:
	for id in ["bramble","clem"]:
		var actor := Musician.new()
		add_child_autofree(actor)
		var stage := Node3D.new()
		add_child_autofree(stage)
		actor.bench = Musician.Props.kit(stage,"bench",Vector3(.3,.08,.7))
		actor.position = actor.bench.position
		actor.setup(id)
		for t in [0,.37,1.2,2.3]:
			actor.model.animation.seek(t,true)
			actor.set_pose(t)
			var hip := actor.to_global(actor._joint("Hips"))
			var top := actor.bench.to_global(Vector3.UP*actor.bench.mesh.get_aabb().end.y).y
			assert_between(hip.y-top,0.0,.05,id+" hips over seat")
			for side: String in ["Left","Right"]:
				var toe := actor.to_global(actor._joint(side+"Toes"))
				assert_between(toe.y-preload("res://world/ground.gd").height_at(toe.x,toe.z),.0,.075,id+" boot sole")
				# Real finger bones now: they curl instead of staying a flat mitten.
				var tip := actor.skeleton.find_bone(side+"IndexDistal")
				assert_gt(tip,-1,id+" has finger bones")
				assert_false(actor.skeleton.get_bone_pose_rotation(tip).is_equal_approx(actor.skeleton.get_bone_rest(tip).basis.get_rotation_quaternion()),id+" fingers curl")

func test_cart_wheels_and_ox_block_a_player_in_motion_and_at_rest() -> void:
	var wagon := Wagon.new()
	add_child_autofree(wagon)
	var player := CharacterBody3D.new()
	add_child_autofree(player)
	player.collision_layer = 2
	player.collision_mask = 1
	var capsule := CollisionShape3D.new()
	capsule.shape = CapsuleShape3D.new()
	player.add_child(capsule)
	for travel in [true,false]:
		wagon.position = Vector3(12,0,3) if travel else Vector3(22,0,9)
		wagon.rotation.y = .71
		wagon.place_on_road(1.1,travel)
		await get_tree().physics_frame
		await get_tree().physics_frame
		for body: PhysicsBody3D in [wagon.cart_body,wagon.ox_body]:
			var axis := wagon.global_basis.x
			player.global_position = body.global_position+Vector3.UP+axis*2.5
			var hit := player.move_and_collide(-axis*3,true)
			assert_not_null(hit,"Player reaches %s (driving=%s)"%[body.name,travel])
			if hit:
				assert_same(hit.get_collider(),body)
	assert_eq(wagon.cart_body.get_child_count(),5,"Cart and four wheels")
	wagon.hide()
	assert_eq(wagon.cart_body.collision_layer,0)
	assert_eq(wagon.ox_body.collision_layer,0)
