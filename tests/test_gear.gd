extends GutTest

const Gear = preload("res://world/gear.gd")
const Store = preload("res://persistence/world_save.gd")
const Player = preload("res://world/player.tscn")
const MIX := {"blade":100, "guard":10, "grip":1, "pommel":5}


func test_old_save_starts_with_sword_and_shield() -> void:
	var doc := Store.migrate(15, {"players":{"local-1":{}, "local-2":{}}})
	assert_eq(doc.schema_version, Store.VERSION)
	assert_eq(doc.players["local-1"].gear, Gear.starter())
	doc.players["local-1"].gear.hits.sword = 9
	assert_eq(doc.players["local-2"].gear.hits.sword, 0)


func test_host_save_round_trip() -> void:
	var path := ProjectSettings.globalize_path("user://gear-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	var store := Store.new(path)
	assert_true(store.open_world())
	var gear := Gear.starter()
	assert_true(Gear.choose(gear, Gear.RACK, "sword", MIX))
	assert_true(Gear.choose(gear, Gear.RACK, "hammer", {}))
	Gear.landed(gear, "hammer")
	store.players["local-1"] = {"name":"Sam", "slot":1, "color":"5598cc", "gear":gear}
	assert_true(store.save("rack"))
	store.events.close()
	var loaded := Store.new(path)
	assert_true(loaded.open_world())
	var saved: Dictionary = loaded.players["local-1"].gear
	assert_eq(saved.kind, "hammer")
	assert_eq(saved.pick, MIX)
	assert_eq(int(saved.hits.hammer), 1)
	loaded.events.close()
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func test_outside_and_invalid_requests_leave_gear_alone() -> void:
	var gear := Gear.starter()
	assert_false(Gear.choose(gear, Vector3(100, 1, 12), "hammer", {}))
	assert_false(Gear.choose(gear, Gear.RACK, "sword", {"whole":2}))
	assert_false(Gear.choose(gear, Gear.RACK, "sword", {"blade":5}))
	assert_false(Gear.choose(gear, Gear.RACK, "bow", {}))
	assert_eq(gear, Gear.starter())


func test_mastery_per_landed_target_has_no_bonuses() -> void:
	var gear := Gear.starter()
	for i in 9:
		assert_eq(Gear.landed(gear, "sword"), "")
	assert_eq(Gear.landed(gear, "sword"), "Sword mastery 2")
	assert_eq(Gear.landed(gear, "sword"), "")
	assert_eq(gear.hits.hammer, 0)
	assert_eq(Gear.level(1000000), 30)
	for row in Gear.levels:
		assert_eq(row.bonuses, {})
		assert_eq(Gear.level(int(row.hits)), int(row.level))


func test_peers_and_normal_play_shortcuts() -> void:
	var previous: bool = Preferences.values.testing_unlocked
	Preferences.values.testing_unlocked = false
	var host = Player.instantiate()
	var guest = Player.instantiate()
	host.peer_id = 1
	guest.peer_id = 2
	add_child_autofree(host)
	add_child_autofree(guest)
	var gear := Gear.starter()
	for kind in ["hammer", "sword"]:
		assert_true(Gear.choose(gear, Gear.RACK, kind, MIX))
		host.apply_gear(gear)
		guest.apply_gear(gear.duplicate(true))
		guest.testing_swap("hammer" if kind == "sword" else "sword")
		assert_eq(guest.sword.weapon, kind)
		assert_eq(host.sword.weapon, guest.sword.weapon)
		assert_eq(host.get_node("Settler").sword_pick, guest.get_node("Settler").sword_pick)
	Preferences.values.testing_unlocked = previous
