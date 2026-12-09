extends GutTest

const Registry = preload("res://world/world_registry.gd")
const Store = preload("res://persistence/world_save.gd")
var root: String
var drops: String
var registry: Registry


func write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


func before_each() -> void:
	root = ProjectSettings.globalize_path("user://layers-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	drops = root.path_join("drops")
	DirAccess.make_dir_recursive_absolute(drops)
	write_json(root.path_join("sectors.json"), {"format":1, "sectors":[
		{"number":1, "name":"Campfire Clearing", "cell":[0,0]}, {"number":2, "name":"Pinehollow", "cell":[0,-1]}]})
	write_json(root.path_join("clearing.json"), {"format":1, "objects":[
		{"id":"pine", "kind":"pine", "pos":[1,0,2]}, {"id":"rock", "kind":"boulder", "pos":[2,0,3]}]})
	registry = Registry.new()


func after_each() -> void:
	for file in DirAccess.get_files_at(drops):
		DirAccess.remove_absolute(drops.path_join(file))
	DirAccess.remove_absolute(drops)
	for file in DirAccess.get_files_at(root):
		DirAccess.remove_absolute(root.path_join(file))
	DirAccess.remove_absolute(root)


func test_drops_apply_in_filename_order_then_sparse_player_layer_wins() -> void:
	write_json(drops.path_join("20-crossing.json"), {"format":1, "ops":[
		{"id":"crate", "op":"change", "fields":{"pos":[0,0,-20]}},
		{"id":"rock", "op":"change", "fields":{"scale":1.5}}]})
	write_json(drops.path_join("10-camp.json"), {"format":1, "ops":[
		{"id":"pine", "op":"remove"}, {"id":"rock", "op":"change", "fields":{"scale":1.3}},
		{"id":"crate", "op":"add", "fields":{"kind":"crate", "pos":[0,0,0]}}]})
	assert_true(registry.load_layers(root), registry.failure)
	assert_false(registry.objects.has("pine"))
	assert_eq(registry.objects.crate.sector, 2)
	assert_eq(registry.objects.rock.scale, 1.5)
	assert_eq(registry.changes, {})
	var player := {"crate":{"op":"change", "fields":{"pos":[0,0,5]}}, "rock":{"op":"remove"}}
	assert_true(registry.restore(player))
	assert_eq(registry.objects.keys(), ["crate"])
	assert_eq(registry.objects.crate.sector, 1)
	assert_eq(registry.changes, player)
	# Guests receive the host's ordered drops and do not read their own folder.
	write_json(drops.path_join("99-local.json"), {"format":1, "ops":[{"id":"crate", "op":"remove"}]})
	var guest := Registry.new()
	assert_true(guest.load_layers(root, registry.drop_ops))
	assert_true(guest.restore(player))
	assert_eq(guest.objects, registry.objects)


func test_invalid_drop_does_not_replace_a_loaded_world() -> void:
	assert_true(registry.load_layers(root))
	write_json(drops.path_join("10-bad.json"), {"format":1, "ops":[{"id":"rock", "op":"remove"},
		{"id":"missing", "op":"change", "fields":{"scale":2}}]})
	assert_false(registry.load_layers(root))
	assert_string_contains(registry.failure, "10-bad.json")
	assert_true(registry.objects.has("rock"))


func test_sector_boundaries_and_all_shipped_placements() -> void:
	assert_true(registry.load_layers())
	assert_eq(registry.sector_at(Vector3.ZERO), {"number":1, "name":"Campfire Clearing"})
	assert_eq(registry.sector_at(Vector3(-16,123,-16)).number, 1)
	assert_eq(registry.sector_at(Vector3(0,0,-16.01)).name, "Pinehollow")
	assert_ne(registry.sector_at(Vector3(16,-30,0)).number, 1)
	assert_eq(registry.sector_at(Vector3(1000,0,0)), {})
	for id in registry.objects:
		var item: Dictionary = registry.objects[id]
		var p: Array = item.pos
		assert_eq(item.sector, registry.sector_at(Vector3(p[0], p[1], p[2])).number, id)


func test_removed_object_round_trips_through_a_real_save_and_event_log() -> void:
	assert_true(registry.load_layers(root))
	var world := Store.new(root)
	assert_true(world.open_world())
	var event := registry.event_for("local-2", "rock", {"op":"remove"})
	assert_eq(event.verb, "object_removed")
	assert_eq(event.details.sector, 1)
	assert_true(world.events.write(event))
	registry.apply_event(event)
	assert_eq(registry.event_for("local-2", "rock", {"op":"remove"}), {})
	world.object_changes = registry.changes
	assert_true(world.save("host_quit"))
	world.events.close()
	var restored := Store.new(root)
	assert_true(restored.open_world())
	assert_eq(restored.object_changes, {"rock":{"op":"remove"}})
	assert_true(registry.restore(restored.object_changes))
	assert_false(registry.objects.has("rock"))
	assert_true(registry.objects.has("pine"))
	var rows := FileAccess.get_file_as_string(root.path_join("events.jsonl")).split("\n", false)
	var matches := 0
	for line in rows:
		var row: Dictionary = JSON.parse_string(line)
		if row.verb == "object_removed":
			matches += 1
			assert_eq(row.actor, event.actor)
			assert_eq(row.ts, event.ts)
			assert_eq(row.target, "rock")
			assert_eq(row.pos.size(), 3)
	assert_eq(matches, 1)
	restored.events.close()


func test_events_replay_add_move_remove_and_only_changed_fields_are_saved() -> void:
	assert_true(registry.load_layers(root))
	var observer := Registry.new()
	assert_true(observer.load_layers(root))
	var edits := [{"op":"add", "fields":{"kind":"crate", "pos":[0,0,0]}},
		{"op":"change", "fields":{"pos":[1,0,-20]}}, {"op":"remove"}]
	for edit in edits:
		var event := registry.event_for("world", "gift", edit)
		assert_false(event.is_empty())
		registry.apply_event(event)
		observer.apply_event(JSON.parse_string(JSON.stringify(event)))
		assert_eq(observer.objects.has("gift"), registry.objects.has("gift"))
		if edit.op == "change":
			assert_eq(observer.objects.gift.sector, 2)
	assert_eq(registry.changes, {})
	var move := registry.event_for("world", "pine", {"op":"change", "fields":{"yaw":1.0}})
	registry.apply_event(move)
	assert_eq(registry.changes, {"pine":{"op":"change", "fields":{"yaw":1.0}}})
