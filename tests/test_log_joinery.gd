extends GutTest

const Registry = preload("res://world/world_registry.gd")
const Objects = preload("res://world/placed_objects.gd")
const Store = preload("res://persistence/world_save.gd")
const Kit = preload("res://world/build_mesh.gd")
var world: Registry
var view: Objects

func before_each() -> void:
	world = Registry.new()
	assert_true(world.load_layers())
	view = Objects.new()
	add_child_autofree(view)
	view.display(world)

func wall(id: String, pos: Vector3, angle: float, piece := "wall") -> void:
	var record := {"kind":"building","piece":piece,"pos":[pos.x,pos.y,pos.z],"yaw":angle,
		"open":false,"level":0,"builder":"local-1","paid":Registry.Build.catalog.pieces[piece].cost}
	var event := world.event_for("local-1",id,{"op":"add","fields":record})
	world.apply_event(event)
	view.on_event(event)

func detail_poses(asset: String) -> Array[Transform3D]:
	var found: Array[Transform3D] = []
	for key: String in view._batches:
		var batch: MultiMesh = view._batches[key]
		if batch.mesh == Kit.mesh(asset):
			# The headless dummy renderer returns identity on GPU readback.
			# Assert the uploaded count and the exact CPU-side instance data.
			assert_eq(batch.instance_count, view._transforms[key].size())
			for pose: Transform3D in view._transforms[key].values():
				found.append(pose)
	return found

func body_art(id: String) -> Mesh:
	return view._batches[view._object_batch[id]].mesh

func test_three_straight_walls_have_only_two_exposed_ends() -> void:
	wall("left",Vector3(9,0,8),0)
	wall("middle",Vector3(11,0,8),PI)
	var ends := detail_poses("log_free_end")
	assert_eq(ends.size(),2)
	for pose in ends:
		assert_false(pose.origin.is_equal_approx(Vector3(10,0,8)), "No end cap at the two-piece join")
	assert_eq(detail_poses("log_corner").size(),0)
	wall("right",Vector3(13,0,8),0,"window")
	assert_eq(detail_poses("log_free_end").size(),2)
	assert_same(body_art("left"),Kit.mesh("wall"))
	assert_same(body_art("right"),Kit.mesh("window"))
	# Check exported triangles as well as the runtime instances. A hidden cap
	# baked into the body would otherwise pass every socket-count assertion.
	for piece: String in ["wall","doorway","window"]:
		var faces := Kit.mesh(piece).get_faces()
		var cap_triangles := 0
		for i in range(0,faces.size(),3):
			var x := faces[i].x
			if absf(absf(x)-1.0)<.001 and absf(x-faces[i+1].x)<.001 and absf(x-faces[i+2].x)<.001:
				cap_triangles += 1
		assert_eq(cap_triangles,0,piece)

func test_one_saddle_at_an_l_then_none_at_a_tee_or_after_removal() -> void:
	wall("front",Vector3(9,0,8),PI,"doorway")
	wall("side",Vector3(10,0,7),-PI/2,"window")
	var corners := detail_poses("log_corner")
	assert_eq(corners.size(),1)
	assert_almost_eq(corners[0].origin,Vector3(10,0,8),Vector3.ONE*.001)
	assert_eq(detail_poses("log_free_end").size(),2)
	assert_same(body_art("front"),Kit.mesh("doorway_left"))
	var faces := Kit.mesh("log_corner").get_faces()
	var cut_courses := {}
	for i in range(0,faces.size(),3):
		for axis: int in [Vector3.AXIS_X,Vector3.AXIS_Z]:
			if absf(faces[i][axis]-.18)<.001 and absf(faces[i+1][axis]-.18)<.001 and absf(faces[i+2][axis]-.18)<.001:
				var mid := (faces[i]+faces[i+1]+faces[i+2])/3.0
				var course := floori(mid.y*7/2.4)
				cut_courses[Vector2i(course,axis)] = true
	assert_eq(cut_courses.size(),7)
	for i in 7:
		assert_true(cut_courses.has(Vector2i(i,Vector3.AXIS_X if i%2==0 else Vector3.AXIS_Z)))
	wall("upper",Vector3(11,2.4,8),0)
	assert_eq(detail_poses("log_corner").size(),1)
	wall("extension",Vector3(11,0,8),0)
	assert_eq(detail_poses("log_corner").size(),0)
	for id: String in ["extension","side"]:
		var event := world.event_for("local-1",id,{"op":"remove"})
		world.apply_event(event)
		view.on_event(event)
		assert_eq(detail_poses("log_corner").size(),1 if id=="extension" else 0)
	assert_same(body_art("front"),Kit.mesh("doorway"))
	assert_eq(detail_poses("log_free_end").size(),4)
	await get_tree().process_frame # Flush the picked-up bodies queued for deletion.

func test_save_reload_derives_identical_corners_from_just_the_wall_records() -> void:
	wall("side",Vector3(14,0,7),PI/2)
	wall("front",Vector3(15,0,8),0,"window")
	var before := detail_poses("log_corner")
	assert_eq(before.size(),1)
	var folder := ProjectSettings.globalize_path("user://log-joints-%d" % Time.get_ticks_usec())
	var save := Store.new(folder)
	assert_true(save.open_world())
	save.object_changes = world.changes
	assert_true(save.save("joinery"))
	save.events.close()
	save = Store.new(folder)
	assert_true(save.open_world())
	assert_eq(save.object_changes.size(),2)
	var restored := Registry.new()
	assert_true(restored.load_layers())
	assert_true(restored.restore(save.object_changes))
	view.display(restored)
	var after := detail_poses("log_corner")
	assert_eq(after.size(),1)
	assert_true(after[0].is_equal_approx(before[0]))
	assert_eq(detail_poses("log_free_end").size(),2)
	assert_same(body_art("front"),Kit.mesh("window_left"))
	save.events.close()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	await get_tree().process_frame # Flush the old display replaced by the restored world.
