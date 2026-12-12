extends GutTest

const Cursor = preload("res://world/build_cursor.gd")
const Rules = preload("res://world/build_rules.gd")
const Supports = preload("res://world/build_supports.gd")
const Controls = preload("res://world/build_controls.gd")
const Orbit = preload("res://world/orbit_camera.gd")
const Placement = preload("res://world/build_placement.gd")
const Meshes = preload("res://world/build_mesh.gd")
const TILE := {"piece":"floor", "pos":[4.0, .18, -6.0], "yaw":0.0, "level":0}

func test_diagonal_does_not_chatter_or_lock_the_next_tile() -> void:
	var cursor := Cursor.new()
	var p := Rules.point(TILE)
	for piece: String in ["floor", "wall", "doorway", "window", "stairs", "flat_roof"]:
		var anchor := TILE.duplicate()
		if piece == "flat_roof":
			anchor.piece = "flat_roof"
		var first := cursor.placement(piece, p + Vector3(.9,0,.6), "a", anchor)
		var jitter := cursor.placement(piece, p + Vector3(.75,0,.76), "a", anchor)
		assert_eq(Rules.snap(piece, jitter, 0, anchor), Rules.snap(piece, first, 0, anchor))
		var moved := cursor.placement(piece, p + Vector3(.65,0,.85), "a", anchor)
		assert_gt(Rules.point(Rules.snap(piece, moved, 0, anchor)).z, p.z)
		var fresh := p + Vector3(.76,0,.75)
		assert_eq(cursor.placement(piece, fresh, "b", anchor), fresh)
		cursor.reset()
		var opposite := p + Vector3(.75,0,.76)
		assert_eq(cursor.placement(piece, opposite, "b", anchor), opposite)
	for piece: String in ["garden_bed","bench","fence","door","roof"]:
		assert_eq(cursor.placement(piece, p, "a", TILE), p)

func test_pillars_pick_nearest_corner_from_either_side_of_diagonal() -> void:
	var cursor := Cursor.new()
	var p := Rules.point(TILE)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			for d: Vector3 in [Vector3(x*.9,0,z*.2), Vector3(x*.2,0,z*.9)]:
				var hit := cursor.placement("pillar", p+d, "tile", TILE)
				for turn in 4:
					var expected := Vector3(x,0,z).rotated(Vector3.UP,turn*PI/2).round()
					assert_eq(Rules.point(Rules.snap("pillar", hit, turn, TILE)), p+expected)

func test_faces_track_the_wall_after_rotation() -> void:
	var p := Rules.point(TILE)
	for piece: String in Rules.WALLS:
		for turn in 4:
			var plan := Rules.snap(piece, p + Vector3.RIGHT, turn, TILE)
			assert_eq(Cursor.face_label(plan, p), "Inside")
			var braces := Supports.inner_braces(plan)
			assert_eq(braces.size(), 2)
			for tf: Transform3D in braces.values():
				assert_eq(Cursor.face_label(plan, tf.origin), "Inside")
			assert_eq(Cursor.face_label(plan, p + (Rules.point(plan)-p)*2), "Outside")

func test_catalog_is_reachable_once_with_six_or_fewer_keys() -> void:
	var listed := []
	for pieces: Array in Controls.GROUPS.values():
		assert_true(pieces.size() <= 6)
		listed.append_array(pieces)
	listed.sort()
	var catalog: Array = Rules.catalog.pieces.keys()
	catalog.sort()
	assert_eq(listed, catalog)

func test_only_placement_can_hit_an_empty_opening_and_walls_block_it() -> void:
	var frame := Meshes.body({"piece":"doorway", "open":false}, false)
	frame.set_meta("world_id", "frame")
	add_child_autofree(frame)
	var wall := Meshes.body({"piece":"wall", "open":false}, false)
	wall.position.z = -2
	wall.set_meta("world_id", "behind")
	add_child_autofree(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := frame.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(0,1,3),Vector3(0,1,-3),1)
	assert_eq(Placement.surface_id(space.intersect_ray(ray).collider), "behind")
	ray.collision_mask |= Cursor.DOOR_SOCKET
	ray.collide_with_areas = true
	assert_eq(Placement.surface_id(space.intersect_ray(ray).collider), "frame")
	wall.position.z = 1.5
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_eq(Placement.surface_id(space.intersect_ray(ray).collider), "behind")

class Builder extends CharacterBody3D:
	var building := true

func test_camera_stays_in_one_view_near_a_back_wall() -> void:
	var body := Builder.new()
	add_child_autofree(body)
	var orbit := Orbit.new()
	body.add_child(orbit)
	orbit.setup(body)
	orbit.yaw = 0
	orbit.pitch = 0
	var wall := Meshes.body({"piece":"wall", "open":false}, false)
	wall.position = Vector3(0,0,2.65)
	add_child_autofree(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var steady := true
	for i in 120:
		orbit.follow(body, 1.0/60.0)
		steady = steady and orbit.camera.position == Vector3.ZERO
	assert_true(steady)
	wall.position.z = 8
	await get_tree().physics_frame
	await get_tree().physics_frame
	for i in 60:
		orbit.follow(body, 1.0/60.0)
	assert_gt(orbit.camera.position.length(), 3.0)

func test_shoulder_offset_cannot_look_through_side_wall() -> void:
	var body := Builder.new()
	add_child_autofree(body)
	var orbit := Orbit.new()
	body.add_child(orbit)
	orbit.setup(body)
	orbit.yaw = 0
	orbit.pitch = 0
	var wall := Meshes.body({"piece":"wall", "open":false}, false)
	wall.rotation.y = PI/2
	wall.position = Vector3(.7,0,Orbit.LENGTH)
	add_child_autofree(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	orbit.follow(body, 1.0/60.0)
	assert_true(orbit.camera.h_offset < .7)
	var tight := orbit.camera.h_offset
	wall.position.x = 4
	await get_tree().physics_frame
	await get_tree().physics_frame
	orbit.follow(body, 1.0/60.0)
	assert_gt(orbit.camera.h_offset,tight)
	assert_true(orbit.camera.h_offset < tight+.15)
	for i in 90:
		orbit.follow(body, 1.0/60.0)
	assert_gt(orbit.camera.h_offset,1.1)
	body.building = false
	orbit.follow(body, 1.0/60.0)
	assert_gt(orbit.camera.h_offset, .7)

class Room:
	var objects := {}
	func nearby(_p): return objects.keys()

func test_walls_face_out_and_flip_in_place_with_only_perimeter_braces() -> void:
	var room := Room.new()
	var p := Rules.point(TILE)
	for edge: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD]:
		var neighbor := Rules.snap("floor",p+edge,0,TILE)
		for piece: String in Rules.WALLS:
			room.objects = {"source": TILE}
			var wall := Rules.snap(piece,p+edge,0,TILE,room)
			assert_eq(Rules.direction(wall.yaw),edge)
			assert_eq(Supports.inner_braces(wall,room).size(),2)
			var flip := Rules.snap(piece,p+edge,Rules.FLIP_WALL,TILE,room)
			assert_eq(Rules.point(wall),Rules.point(flip))
			assert_eq(Rules.direction(flip.yaw),-edge)
			room.objects.other = neighbor
			assert_true(Supports.inner_braces(wall,room).is_empty())
			assert_true(Supports.inner_braces(flip,room).is_empty())
