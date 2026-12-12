extends GutTest
## Forge bench (F12): hold any whole sword or a mixed one, and it sticks.

const Bench = preload("res://ui/forge_bench.gd")
const Forge = preload("res://world/sword_forge.gd")
const Visual = preload("res://world/settler_visual.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")


func before_each() -> void:
	if FileAccess.file_exists(Bench.SAVE):
		DirAccess.remove_absolute(Bench.SAVE)


func after_all() -> void:
	if FileAccess.file_exists(Bench.SAVE):
		DirAccess.remove_absolute(Bench.SAVE)


func _length(node: Node3D) -> float:
	var box := AABB()
	var first := true
	# Measured in the hand's own space, so the arm's pose that frame can't tilt it.
	var to_hand := node.global_transform.affine_inverse()
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var part: AABB = (to_hand * mesh.global_transform) * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box.get_longest_axis_size()


func test_specs_for_whole_and_mixed_swords() -> void:
	var whole := Visual.sword_spec({"whole": 150})
	assert_eq(str(whole.model), "res://art/meshy/weapons/sword_l150.glb")
	var mixed := Visual.sword_spec({"blade": 150, "guard": 1, "grip": 10, "pommel": 75})
	assert_true(mixed.node is Node3D, "a mix is built from parts")
	assert_gt(float(mixed.length), 1.2, "the long blade keeps the sword long")
	mixed.node.free()


func test_bench_holds_the_pick_in_the_players_hand_and_remembers_it() -> void:
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "P", "color": Slots.color_for(1).to_html(false), "start": Vector3.ZERO, "yaw": 0.0})
	add_child_autofree(body)
	body.add_to_group("local_player")
	var bench := Bench.new()
	add_child_autofree(bench)
	await wait_physics_frames(2)
	var settler = body.get_node("Settler")
	settler.arm(5.0)
	await wait_process_frames(2)
	var hand: Node3D = settler.find_child("ToolHand", true, false)
	var starter := _length(hand)
	bench.select({"blade": 150, "guard": 45, "grip": 10, "pommel": 75})
	bench.equip()
	await wait_process_frames(2)
	hand = settler.find_child("ToolHand", true, false)
	assert_not_null(hand)
	assert_gt(_length(hand), starter * 1.3, "the long blade shows in the hand right away")
	assert_eq(int(settler.sword_pick.blade), 150)
	assert_eq(Bench._load(), {"blade": 150, "guard": 45, "grip": 10, "pommel": 75}, "kept for next launch")
	# Picking the same tier for every part is just that whole sword.
	for part: String in Forge.PARTS:
		(bench.parts[part] as OptionButton).select(bench._levels.find(20))
	bench._on_part()
	assert_eq(bench.pick, {"whole": 20})
	bench.starter()
	assert_true(settler.sword_pick.is_empty(), "back to the starter sword")
