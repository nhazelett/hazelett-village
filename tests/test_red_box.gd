extends GutTest
## Red boxes (bible): one box on the ground, first player to reach it keeps it.

const Saved = preload("res://world/combat_world.gd")
const RedBox = preload("res://world/red_box.gd")


func test_first_in_reach_keeps_the_whole_box() -> void:
	var world := Saved.new()
	var id := world.drop_red_box(Vector3(4, 0, 4))
	assert_false(id.is_empty())
	assert_false(world.take_red_box(id, "far", Vector3(20, 0, 20)), "too far away to grab it")
	assert_true(world.take_red_box(id, "ann", Vector3(4.5, 0, 4)), "first one there gets it")
	assert_false(world.take_red_box(id, "bo", Vector3(4, 0, 4)), "it's a race: one box, one finder")
	assert_eq(world.red_boxes_held("ann"), 1)
	assert_eq(world.red_boxes_held("bo"), 0)
	assert_true(world.visible_red_boxes().is_empty())


func test_red_boxes_never_drop_on_defeat_and_survive_a_save() -> void:
	var world := Saved.new()
	world.drop_collected = true
	world.add("ann", {"id": "fur", "kind": "fur", "count": 2})
	world.take_red_box(world.drop_red_box(Vector3.ZERO), "ann", Vector3.ZERO)
	var waiting := world.drop_red_box(Vector3(2, 0, 0))
	world.drop("ann", Vector3.ZERO)
	assert_eq(world.red_boxes_held("ann"), 1, "an unopened red box stays with you when you fall")
	var data := world.snapshot()
	assert_true(Saved.valid(data))
	var again := Saved.new()
	again.restore(JSON.parse_string(JSON.stringify(data)))
	assert_true(again.red_boxes.has(waiting), "a box on the ground is still there after reload")
	assert_eq(again.red_boxes_held("ann"), 1)


func test_older_saves_without_red_boxes_still_load() -> void:
	var data := Saved.new().snapshot()
	data.erase("red_boxes")
	assert_true(Saved.valid(data))
	data["red_boxes"] = {"zz": {"at": [0, 0, 0]}}
	assert_false(Saved.valid(data), "bad ids are refused")


func test_the_box_turns_bobs_and_hops_away_when_taken() -> void:
	var box := RedBox.new()
	add_child_autofree(box)
	var pivot := box.get_node("Pivot") as Node3D
	var start := pivot.rotation.y
	await wait_seconds(0.4)
	assert_ne(pivot.rotation.y, start, "it turns")
	assert_gt(pivot.position.y, 0.2, "it floats above the grass")
	box.taken()
	await wait_seconds(0.6)
	assert_false(is_instance_valid(box), "gone after its hop")
