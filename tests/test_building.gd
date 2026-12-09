extends GutTest

const Rules = preload("res://world/build_rules.gd")
const Meshes = preload("res://world/build_mesh.gd")
const Registry = preload("res://world/world_registry.gd")
const Gathering = preload("res://world/gathering.gd")
const Store = preload("res://persistence/world_save.gd")
var world: Registry
var harvest: Gathering
var origin := Vector3(38, 0, 10)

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

func test_all_eleven_prices_and_exact_original_refund() -> void:
	assert_eq(Rules.catalog.pieces.size(), 11)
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
	for name: String in ["wall","doorway","window","fence"]:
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
	var roof := Rules.snap("roof", Rules.point(edge), 0, edge)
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
	var landing := Rules.snap("floor", Rules.point(stairs), 0, stairs)
	assert_eq(landing.level, 1)
	assert_almost_eq(Rules.point(landing), p + 6 * Vector3.RIGHT + Rules.STORY * Vector3.UP, Vector3.ONE * 0.001)
	var upper := Rules.snap("floor", Rules.point(edge), 0, edge)
	assert_almost_eq(Rules.point(upper), p + Vector3.UP * Rules.STORY, Vector3.ONE * 0.001)
	assert_eq(Rules.snap("floor", p, 0, Rules.snap("wall", p, 0, upper)).error,"Wood supports two floors")
	for name: String in ["pillar","lantern"]:
		var socket := Rules.snap(name, p, 0, tile)
		assert_eq(Rules.validate(socket, world, harvest, origin, []),"", name)
	assert_eq(Rules.point(Rules.snap("floor", p + Vector3.LEFT, 0, tile)), p + 2 * Vector3.LEFT)

func test_whole_footprint_zones_budget_overlap_and_players() -> void:
	for blocked: Vector3 in [Vector3(64, 0, 0), Vector3.ZERO, Vector3(-8, 0, -10)]:
		var plan := Rules.snap("floor", blocked, 0, {})
		assert_eq(Rules.validate(plan, world, harvest, blocked, []),"Build in the village" if blocked.x == 64 else "Reserved for the town")
	var plan := Rules.snap("wall", origin, 0, {})
	assert_eq(Rules.validate(plan, world, harvest, origin, [Rules.point(plan) + Vector3.UP]),"Player in the way")
	assert_eq(Rules.validate(plan, world, harvest, origin + Vector3.RIGHT * 14, []),"Move closer")
	harvest.stockpile.wood = 1
	assert_eq(Rules.validate(plan, world, harvest, origin, []),"Need more wood")
	harvest.stockpile.wood = 2
	placed(plan,"wall")
	assert_eq(Rules.validate(plan, world, harvest, origin, []),"Space occupied")
	var across := Rules.snap("fence", origin, 1, {})
	assert_eq(Rules.validate(across, world, harvest, origin, []),"Space occupied")

func test_saved_open_door_and_floating_upper_floor_refund_after_restart() -> void:
	var folder := ProjectSettings.globalize_path("user://build-%d"%Time.get_ticks_usec())
	var store := Store.new(folder)
	assert_true(store.open_world())
	var floor_plan := Rules.snap("floor", origin, 0, {})
	var floor_record := placed(floor_plan,"lower")
	var frame := placed(Rules.snap("doorway", origin + Vector3.BACK, 0, floor_record),"frame")
	var door := placed(Rules.snap("door", Rules.point(frame), 0, frame),"door")
	var upper := placed(Rules.snap("floor", Rules.point(frame), 0, frame),"upper")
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
