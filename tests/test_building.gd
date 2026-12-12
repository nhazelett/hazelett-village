extends GutTest

const Rules = preload("res://world/build_rules.gd")
const Meshes = preload("res://world/build_mesh.gd")
const Registry = preload("res://world/world_registry.gd")
const Gathering = preload("res://world/gathering.gd")
const Store = preload("res://persistence/world_save.gd")
var world: Registry
var harvest: Gathering
var origin := Vector3(-48, 0, 32)

func before_each() -> void:
	world = Registry.new()
	assert_true(world.load_layers())
	harvest = Gathering.new()
	harvest.stockpile = {"wood":100,"stone":50}

func placed(plan: Dictionary, id: String) -> Dictionary:
	var fields := plan.duplicate(true)
	fields.erase("error")
	fields.merge({"kind":"building","builder":"local-2","paid":Rules.catalog.pieces[plan.piece].cost,"open":false})
	var row := world.event_for("local-2", id, {"op":"add","fields":fields})
	assert_false(row.is_empty())
	world.apply_event(row)
	return world.objects[id]

func test_catalog_prices_and_exact_original_refund() -> void:
	assert_eq(Rules.catalog.pieces.size(), 17)
	var pile := {"wood":38,"stone":9}
	for name: String in Rules.catalog.pieces:
		var receipt: Dictionary = Rules.catalog.pieces[name].cost
		assert_gt(int(receipt.wood), 0)
		assert_eq(Rules.balance(Rules.balance(pile, receipt, false), receipt, true), pile)
		assert_same(Meshes.mesh(name), Meshes.mesh(name),"Shared timber mesh "+name)
	assert_eq(Rules.balance(pile, Rules.catalog.pieces.lantern.cost, false), {"wood":37,"stone":8})

func test_rotated_sockets_and_clearance_in_a_two_floor_cabin() -> void:
	var tile := placed(Rules.snap("floor", origin, 0, {}),"tile")
	var p := Rules.point(tile)
	for name: String in ["wall","doorway","window"]:
		var plan := Rules.snap(name, p + Vector3.BACK, 1, tile)
		assert_almost_eq(Rules.point(plan), p + Vector3.RIGHT, Vector3.ONE * 0.001, name)
		assert_eq(Rules.validate(plan, world, harvest, origin, []),"", name)
	var edge := placed(Rules.snap("doorway", p + Vector3.BACK, 0, tile),"entrance")
	var window := Rules.snap("window", p + Vector3.RIGHT, 0, tile)
	assert_eq(Rules.validate(window, world, harvest, origin, []),"","Window jamb and doorway share a corner")
	var door := Rules.snap("door", Rules.point(edge), 0, edge)
	assert_eq(Rules.validate(door, world, harvest, origin, []),"")
	assert_almost_eq(Rules.point(door), Rules.point(edge), Vector3.ONE * 0.001)
	var leaf := placed(door,"leaf")
	assert_true(Rules.touches_player(leaf, Rules.point(edge) + Vector3.UP))
	leaf = leaf.duplicate()
	leaf.open = true
	assert_false(Rules.touches_player(leaf, Rules.point(edge) + Vector3.UP))
	assert_false(Rules.touches_player(edge, Rules.point(edge) + Vector3.UP))
	var roof := Rules.snap("roof", Rules.point(edge), 2, edge)
	assert_eq(Rules.validate(roof, world, harvest, origin, []),"")
	var slope := placed(roof,"slope")
	var ridge := Rules.snap("ridge", Rules.point(slope), 0, slope)
	assert_almost_eq(Rules.point(ridge), p + Vector3.FORWARD + Vector3.UP * (Rules.STORY + 1), Vector3.ONE * 0.001)
	assert_eq(Rules.validate(ridge, world, harvest, origin, []),"")
	var opposite := Rules.snap("roof", Rules.point(slope), 0, slope)
	assert_eq(Rules.validate(opposite, world, harvest, origin, []),"")
	assert_almost_eq(absf(angle_difference(opposite.yaw, slope.yaw)), PI, 0.001)
	var stairs := Rules.snap("stairs", p + Vector3.RIGHT, 0, tile)
	assert_eq(Rules.validate(stairs, world, harvest, origin, []),"")
	var landing := Rules.snap("floor", Rules.point(stairs) + Vector3.RIGHT * 2 + Vector3.UP * Rules.STORY, 0, stairs)
	assert_eq(landing.level, 1)
	assert_almost_eq(Rules.point(landing), p + 6 * Vector3.RIGHT + Rules.STORY * Vector3.UP, Vector3.ONE * 0.001)
	var upper := Rules.snap("floor", Rules.point(edge) + Vector3.UP * Rules.STORY, 0, edge)
	assert_almost_eq(Rules.point(upper), p + Vector3.UP * Rules.STORY, Vector3.ONE * 0.001)
	assert_eq(Rules.snap("floor", p + Vector3.UP * Rules.STORY * 2, 0, Rules.snap("wall", p, 0, upper)).error,"Wood supports two floors")
	for name: String in ["pillar"]:
		var socket := Rules.snap(name, p, 0, tile)
		assert_eq(Rules.validate(socket, world, harvest, origin, []),"", name)
	assert_eq(Rules.point(Rules.snap("floor", p + Vector3.LEFT, 0, tile)), p + 2 * Vector3.LEFT)

func test_whole_footprint_zones_budget_overlap_and_players() -> void:
	for blocked: Vector3 in [Vector3(8, 0, 60), Vector3.ZERO, Vector3(42, 0, -10)]:
		var plan := Rules.snap("floor", blocked, 0, {})
		assert_eq(Rules.validate(plan, world, harvest, blocked, []),Rules.Zones.RESERVED)
	var plan := Rules.snap("wall", origin, 0, {})
	assert_eq(Rules.validate(plan, world, harvest, origin, [Rules.point(plan) + Vector3.UP]),"Player in the way")
	assert_eq(Rules.validate(plan, world, harvest, origin + Vector3.RIGHT * 14, []),"Move closer")
	harvest.stockpile.wood = 1
	assert_eq(Rules.validate(plan, world, harvest, origin, []),"Need more wood")
	harvest.stockpile.wood = 2
	placed(plan,"wall")
	assert_eq(Rules.validate(plan, world, harvest, origin, []),"Space occupied")
	var across := Rules.snap("window", origin, 1, {})
	assert_eq(Rules.validate(across, world, harvest, origin, []),"Space occupied")

func test_saved_open_door_and_floating_upper_floor_refund_after_restart() -> void:
	var folder := ProjectSettings.globalize_path("user://build-%d"%Time.get_ticks_usec())
	var store := Store.new(folder)
	assert_true(store.open_world())
	# Retain the original saved coordinates to exercise exact JSON round trips.
	var saved_origin := Vector3(38,0,10)
	var floor_plan := Rules.snap("floor", saved_origin, 0, {})
	var floor_record := placed(floor_plan,"lower")
	var frame := placed(Rules.snap("doorway", saved_origin + Vector3.BACK, 0, floor_record),"frame")
	var door := placed(Rules.snap("door", Rules.point(frame), 0, frame),"door")
	var upper := placed(Rules.snap("floor", Rules.point(frame) + Vector3.UP * Rules.STORY, 0, frame),"upper")
	world.apply_event(world.event_for("local-2","door", {"op":"change","fields":{"open":true}}))
	world.apply_event(world.event_for("local-1","lower", {"op":"remove"}))
	store.object_changes = world.changes
	store.gathering.stockpile = {"wood":12,"stone":3}
	assert_true(store.save("test"))
	store.events.close()
	store = Store.new(folder)
	assert_true(store.open_world())
	var restored := Registry.new()
	assert_true(restored.load_layers())
	assert_true(restored.restore(store.object_changes))
	assert_false(restored.objects.has("lower"))
	assert_eq(restored.objects.upper.pos, upper.pos)
	assert_true(restored.objects.door.open)
	assert_eq(restored.objects.door.builder, door.builder)
	assert_eq(Rules.balance(store.gathering.stockpile, restored.objects.door.paid, true), {"wood":13,"stone":3})
	store.events.close()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)

func test_walking_capsule_uses_stairs_and_open_door() -> void:
	var yard := Node3D.new()
	add_child_autofree(yard)
	for placement: Array in [["floor", -3.0, 0.0], ["stairs", 0.0, 0.0], ["floor", 3.0, 2.4], ["doorway", 3.0, 2.4], ["door", 3.0, 2.4], ["floor", 5.0, 2.4]]:
		var timber := Meshes.body({"piece":placement[0],"open":false})
		timber.position = Vector3(0, placement[2], placement[1])
		yard.add_child(timber)
		if placement[0]=="door":
			timber.name = "Leaf"
	var walker := CharacterBody3D.new()
	var hit := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = 0.4
	hit.shape = capsule
	walker.add_child(hit)
	walker.position = Vector3(0, 0.94, -3)
	yard.add_child(walker)
	for i in 150:
		await get_tree().physics_frame
		walker.velocity = Vector3(0, -1, 3.8)
		walker.move_and_slide()
	assert_gt(walker.position.y, 3.22,"Walked up the ramp to the upper landing")
	assert_between(walker.position.z, 2.4, 2.7,"Closed leaf blocks the capsule")
	yard.get_node("Leaf").free()
	var open_leaf := Meshes.body({"piece":"door","open":true})
	open_leaf.position = Vector3(0, 2.4, 3)
	yard.add_child(open_leaf)
	for i in 35:
		await get_tree().physics_frame
		walker.velocity = Vector3(0, -1, 3.8)
		walker.move_and_slide()
	assert_gt(walker.position.z, 4.0,"Walked between the jambs and past the open leaf")

func test_saved_capsule_beside_a_floor_corner_is_clear() -> void:
	var tile := Rules.snap("floor", Vector3(0, 0, 6), 0, {})
	var saved := Vector3(-1.331336, 0.779995, 7.327189)
	assert_false(Rules.touches_player(tile, saved), "Preserve the host-accepted eight-player restart position")
	assert_true(Rules.touches_player(tile, saved + Vector3(0.3, 0, -0.3)))

const Placement = preload("res://world/build_placement.gd")

func mount_fixture(record: Dictionary, id: String) -> StaticBody3D:
	var body := Meshes.body(record)
	add_child_autofree(body)
	body.set_meta("world_id", id)
	body.transform = Transform3D(Rules.basis_for(record), Rules.point(record))
	return body

func test_ground_aim_connects_panels_at_the_same_elevation() -> void:
	var tile := placed(Rules.snap("floor", Vector3(8, 0, 10), 0, {}), "tile")
	var p := Rules.point(tile)
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		for distance: float in [1.03, 1.62, 2.81]:
			var aim := p + side * distance
			aim.y = Rules.Ground.height_at(aim.x, aim.z)
			var extension := Rules.snap("floor", aim, 1, {}, world)
			assert_eq(Rules.point(extension), p + side * 2)
	var frame := placed(Rules.snap("wall", p + Vector3.BACK, 0, tile), "frame")
	assert_eq(Rules.snap("floor", Rules.point(frame) + Vector3.UP * 0.85, 0, frame, world).level, 0)
	assert_eq(Rules.snap("floor", Rules.point(frame) + Vector3.UP * 2.36, 0, frame, world).level, 1)
	var stairs := Rules.snap("stairs", p + Vector3.RIGHT, 0, tile)
	assert_eq(Rules.snap("floor", Rules.point(stairs), 0, stairs, world).level, 0)
	assert_eq(Rules.snap("floor", Rules.point(stairs) + Vector3(1.9, 2.35, 0), 0, stairs, world).level, 1)

func test_free_items_use_the_hit_surface_and_keep_their_continuous_rotation() -> void:
	var ground := Rules.Ground.new()
	add_child_autofree(ground)
	var tile := placed(Rules.snap("floor", origin, 0, {}), "tile")
	var tile_node := mount_fixture(tile, "tile")
	var p := Rules.point(tile)
	var yaw := 0.37
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := tile_node.get_world_3d().direct_space_state
	for kind: String in ["lantern", "bench", "wood_crate", "gate", "fence"]:
		var aim := p + Vector3(0.057, 0, -0.116)
		var result := Placement.resolve(kind, aim, yaw, "tile", Vector3.UP, world, space)
		assert_eq(result.error, "", kind)
		assert_almost_eq(Rules.point(result), aim, Vector3.ONE * 0.002, kind)
		assert_almost_eq(result.yaw, yaw, 0.00001)
		assert_eq(result.supports, ["tile"])
	var soil := Vector3(8.37, 0, 11.63)
	soil.y = Rules.Ground.height_at(soil.x, soil.z)
	var lamp := Placement.resolve("lantern", soil, yaw, "", Vector3.UP, world, space)
	assert_eq(lamp.error, "")
	assert_almost_eq(Rules.point(lamp), soil, Vector3.ONE * 0.002)
	assert_gt((Rules.basis_for(lamp).y - Vector3.UP).length(), 0.02)
	assert_ne(Placement.resolve("lantern", soil + Vector3.UP, yaw, "", Vector3.UP, world, space).error, "")
	assert_ne(Placement.resolve("lantern", p, yaw, "", Vector3.UP, world, space).error, "")
	assert_ne(Rules.validate(lamp, world, harvest, soil, [soil + Vector3.UP]), "")
	var overhang := Placement.resolve("bench", p + Vector3.RIGHT * 0.85, 0, "tile", Vector3.UP, world, space)
	assert_ne(overhang.error, "")
	var record := placed(lamp, "light")
	mount_fixture(record, "light")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_ne(Placement.resolve("wood_crate", soil, 0, "", Vector3.UP, world, space).error, "")

func test_hanging_lantern_requires_a_real_wall_or_beam_contact() -> void:
	var wall := placed(Rules.snap("wall", origin, 0, {}), "wall")
	var node := mount_fixture(wall, "wall")
	var p := Rules.point(wall)
	var ridge := placed({"piece":"ridge", "pos":[p.x + 3, p.y + 3, p.z], "yaw":0.0, "level":1, "error":""}, "beam")
	mount_fixture(ridge, "beam")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := node.get_world_3d().direct_space_state
	var nail := p + Vector3(0.35, 1.7, 0.07)
	var lamp := Placement.resolve("hanging_lantern", nail, 0, "wall", Vector3.BACK, world, space)
	assert_eq(lamp.error, "")
	assert_almost_eq(Rules.point(lamp), nail, Vector3.ONE * 0.002)
	assert_eq(lamp.supports, ["wall"])
	assert_ne(Placement.resolve("hanging_lantern", nail + Vector3.BACK * 0.3, 0, "wall", Vector3.BACK, world, space).error, "")
	var underside := Rules.point(ridge) + Vector3.DOWN * 0.02
	var hanging := Placement.resolve("hanging_lantern", underside, 0.25, "beam", Vector3.DOWN, world, space)
	assert_eq(hanging.error, "")
	assert_eq(hanging.supports, ["beam"])

func test_old_ground_and_wall_lanterns_bind_to_their_actual_supports() -> void:
	var ground := Rules.Ground.new()
	add_child_autofree(ground)
	var wall := placed(Rules.snap("wall", origin, 0, {}), "old-wall")
	mount_fixture(wall, "old-wall")
	var p := Rules.point(wall)
	var old := placed({"piece":"lantern", "pos":[p.x + 3, p.y, p.z], "yaw":0.0, "level":0}, "old-post")
	var old_body := mount_fixture(old, "old-post")
	var mounted := placed({"piece":"lantern", "pos":[p.x, p.y + 1.7, p.z + 0.32], "yaw":0.0, "level":0}, "old-hanging")
	var mount_body := mount_fixture(mounted, "old-hanging")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := old_body.get_world_3d().direct_space_state
	var standing := Placement.restore_item(old, old_body, world, space)
	assert_false(standing.is_empty())
	assert_almost_eq(Rules.point(standing).y, Rules.Ground.height_at(p.x + 3, p.z), 0.002)
	var hanging := Placement.restore_item(mounted, mount_body, world, space)
	assert_eq(hanging.get("piece"), "hanging_lantern")
	assert_eq(hanging.get("supports"), ["old-wall"])

func test_four_roof_yaws_keep_wall_socket_and_survive_world_save() -> void:
	var tile := placed(Rules.snap("floor",origin,0,{}),"roof-floor")
	var wall := placed(Rules.snap("wall",origin+Vector3.RIGHT,0,tile),"roof-wall")
	var wall_pos := Rules.point(wall)+Vector3.UP*Rules.STORY
	var center := Rules.point(tile)+Vector3.UP*Rules.STORY
	var folder := ProjectSettings.globalize_path("user://roof-yaws-%d" % Time.get_ticks_usec())
	var save := Store.new(folder)
	assert_true(save.open_world())
	for turn in 4:
		var plan := Rules.snap("roof",wall_pos,turn,wall,world)
		assert_eq(Rules.validate(plan,world,harvest,origin,[]),"")
		assert_almost_eq(Rules.point(plan),center,Vector3.ONE*.001)
		assert_almost_eq(angle_difference(plan.yaw,turn*PI/2),0.0,.001)
		placed(plan,"test-slope")
		save.object_changes = world.changes.duplicate(true)
		assert_true(save.save("roof-yaw"))
		save.events.close()
		save = Store.new(folder)
		assert_true(save.open_world())
		assert_true(world.restore(save.object_changes))
		assert_almost_eq(angle_difference(world.objects["test-slope"].yaw,turn*PI/2),0.0,.001)
		world.apply_event(world.event_for("nick","test-slope",{"op":"remove"}))
	save.events.close()
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)

func test_flat_roof_wall_pillar_and_adjoining_edge_keep_tile_and_height() -> void:
	var tile := placed(Rules.snap("floor",origin,0,{}),"roof-floor")
	var center := Rules.point(tile)+Vector3.UP*Rules.STORY
	for side: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD]:
		var wall := Rules.snap("wall",Rules.point(tile)+side,0,tile)
		for turn in 4:
			var roof := Rules.snap("flat_roof",Rules.point(wall)+Vector3.UP*Rules.STORY,turn,wall,world)
			assert_eq(Rules.point(roof),center)
			assert_eq(roof.error,"")
	var post := Rules.snap("pillar",Rules.point(tile)+Vector3.BACK,0,tile)
	var top := Rules.snap("flat_roof",Rules.point(post)+Vector3.UP*Rules.STORY,0,post,world)
	assert_eq(Rules.point(top),center)
	var first := placed(top,"flat")
	for turn in 4:
		var next := Rules.snap("flat_roof",center+Vector3.RIGHT*.99,turn,first,world)
		assert_eq(Rules.point(next),center+Vector3.RIGHT*2)
		assert_eq(Rules.validate(next,world,harvest,origin,[]),"")

func test_pre_reserve_cabin_owner_can_extend_after_load_without_growing_the_exception() -> void:
	var folder := "user://old-cabin-%d"%Time.get_ticks_usec()
	var save := Store.new(folder)
	assert_true(save.open_world())
	var p := Vector3(6,0,14)
	var tile := placed(Rules.snap("floor",p,0,{}),"cabin")
	placed(Rules.snap("wall",p+Vector3.BACK,0,tile),"old-wall")
	placed(Rules.snap("flat_roof",Rules.point(world.objects["old-wall"])+Vector3.UP*Rules.STORY,0,world.objects["old-wall"]),"roof")
	var wall := Rules.snap("wall",p+Vector3.FORWARD,0,tile)
	assert_eq(Rules.validate(wall,world,harvest,p,[],false,"local-2"),Rules.Zones.RESERVED)
	save.evening.data.town.erase("legacy_yards")
	save.object_changes = world.changes
	assert_true(save.save("pre-reserve"))
	save.events.close()
	save = Store.new(folder)
	assert_true(save.open_world())
	world = Registry.new()
	assert_true(world.load_layers())
	assert_true(world.restore(save.object_changes))
	world.town = save.evening.data.town
	var original: Dictionary = world.town.legacy_yards.duplicate(true)
	assert_true(original.has("local-2"))
	assert_eq(Rules.validate(wall,world,harvest,p,[],false,"guest"),Rules.Zones.RESERVED)
	assert_eq(Rules.validate(wall,world,harvest,p,[],false,"local-2"),"")
	harvest.stockpile.wood = 0
	assert_eq(Rules.validate(wall,world,harvest,p,[],false,"local-2"),"Need more wood")
	harvest.stockpile.wood = 10
	placed(wall,"extension")
	var far := Rules.snap("floor",Vector3(6,0,7),0,{})
	assert_eq(Rules.validate(far,world,harvest,p,[],false,"local-2"),Rules.Zones.RESERVED)
	save.object_changes = world.changes
	assert_true(save.save("extension"))
	save.events.close()
	save = Store.new(folder)
	assert_true(save.open_world())
	assert_true(save.object_changes.has("extension"))
	# JSON round trips store doubles. Compare the actual in-game rectangles.
	var saved: Dictionary = save.evening.data.town.legacy_yards
	assert_eq(saved.keys(),original.keys())
	for owner: String in original:
		assert_eq(saved[owner].size(),original[owner].size())
		for i in original[owner].size():
			assert_eq(Rules.Zones.rect(saved[owner][i]),Rules.Zones.rect(original[owner][i]))
	save.events.close()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
