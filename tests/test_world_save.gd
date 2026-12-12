extends GutTest

const Store = preload("res://persistence/world_save.gd")
var folder: String
var primary: String
var store: Store


func before_each() -> void:
	folder = ProjectSettings.globalize_path("user://save-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	primary = folder.path_join("world.json")
	store = Store.new(folder)


func after_each() -> void:
	store.events.close()
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func restart() -> bool:
	store.events.close()
	store = Store.new(folder)
	return store.open_world()


func player() -> Dictionary:
	return {"name": "�zgi", "slot": 2, "color": "5598cc", "position": [1.0, 1.2, 0.0], "yaw": -1.25}


func test_round_trip_includes_identity_pose_times_and_previous_good_bytes() -> void:
	assert_true(store.open_world())
	var created := store.created_at
	var previous := FileAccess.get_file_as_string(primary)
	store.players["local-2"] = player()
	assert_true(store.save("host_quit"))
	assert_eq(FileAccess.get_file_as_string(primary + ".bak"), previous)
	assert_true(restart())
	assert_eq(store.created_at, created)
	assert_eq(store.players["local-2"].name, "�zgi")
	assert_eq(store.players["local-2"].color, "5598cc")
	assert_eq(int(store.players["local-2"].slot), 2)
	assert_eq(store.spawn_pose("local-2", 2), Vector4(1, 1.2, 0, -1.25))
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(primary))
	assert_eq(int(doc.schema_version), Store.VERSION)
	assert_eq(doc.world, "hazelett")
	assert_true(doc.last_saved_at.ends_with("Z"))


func test_interrupted_temp_write_leaves_published_snapshot_intact() -> void:
	assert_true(store.open_world())
	var published := FileAccess.get_file_as_string(primary)
	put(primary + ".tmp", "{half a write")
	assert_true(restart())
	assert_eq(FileAccess.get_file_as_string(primary), published)
	assert_eq(store.players.size(), 0)
	assert_true(store.save("shutdown"))
	assert_eq(FileAccess.get_file_as_string(primary + ".bak"), published)


func test_corrupt_primary_recovers_and_preserves_good_backup_through_next_save() -> void:
	assert_true(store.open_world())
	store.players["local-2"] = player()
	assert_true(store.save("autosave"))
	var good := FileAccess.get_file_as_string(primary)
	assert_true(store.save("shutdown"))
	put(primary, "broken primary")
	assert_true(restart())
	assert_true(store.players.has("local-2"))
	assert_true(store.save("shutdown"))
	assert_eq(FileAccess.get_file_as_string(primary + ".bak"), good)
	assert_true(FileAccess.get_file_as_string(folder.path_join("events.jsonl")).contains("world.json.bak"))


func test_missing_primary_after_replacement_interruption_loads_backup() -> void:
	assert_true(store.open_world())
	store.players["local-2"] = player()
	assert_true(store.save("autosave"))
	assert_eq(DirAccess.rename_absolute(primary, primary + ".bak"), OK)
	put(primary + ".tmp", "partial")
	assert_true(restart())
	assert_eq(store.players["local-2"].name, "�zgi")


func test_both_corrupt_keeps_each_original_and_starts_fresh() -> void:
	assert_true(store.open_world())
	put(primary, "bad original")
	put(primary + ".bak", "bad backup")
	assert_true(restart())
	var preserved := []
	for name in DirAccess.get_files_at(folder):
		if name.contains(".bad-"):
			preserved.append(FileAccess.get_file_as_string(folder.path_join(name)))
	assert_eq(preserved.size(), 2)
	assert_has(preserved, "bad original")
	assert_has(preserved, "bad backup")
	assert_eq(store.players, {})
	assert_true(restart())


func test_newer_schema_refused_without_changing_either_file_or_events() -> void:
	assert_true(store.open_world())
	var backup := FileAccess.get_file_as_string(primary)
	put(primary + ".bak", backup)
	var history := FileAccess.get_file_as_string(folder.path_join("events.jsonl"))
	var future := JSON.stringify({"schema_version": Store.VERSION + 1, "future_field":true})
	put(primary, future)
	assert_false(restart())
	assert_true(store.failure.contains("newer than supported"))
	assert_eq(FileAccess.get_file_as_string(primary), future)
	assert_eq(FileAccess.get_file_as_string(primary + ".bak"), backup)
	assert_eq(FileAccess.get_file_as_string(folder.path_join("events.jsonl")), history)
	put(primary, "bad")
	put(primary + ".bak", future)
	assert_false(restart())
	assert_eq(FileAccess.get_file_as_string(primary), "bad")
	assert_eq(FileAccess.get_file_as_string(primary + ".bak"), future)


func test_off_map_and_underground_players_use_their_campfire_spawn() -> void:
	assert_true(store.open_world())
	var camp := store.spawn_pose("local-2", 2)
	store.players["local-2"] = player()
	for pos in [[99, 1, 0], [0, -3, 0], ["invalid", 1, 0]]:
		store.players["local-2"].position = pos
		assert_eq(store.spawn_pose("local-2", 2), camp)


func test_event_lines_are_flushed_append_only_and_conform_to_v1() -> void:
	assert_true(store.open_world())
	var path := folder.path_join("events.jsonl")
	var prefix := FileAccess.get_file_as_string(path)
	store.events.append("local-2", "player_joined", "hazelett", [1, 1.2, 0], {"name": "�zgi", "slot": 2})
	store.events.append("local-2", "player_left", "hazelett", [1, 1.2, 0], {"name": "�zgi", "slot": 2})
	assert_true(restart())
	var history := FileAccess.get_file_as_string(path)
	assert_true(history.begins_with(prefix))
	var verbs := []
	var iso := RegEx.create_from_string("^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(?:\\.\\d{3})?Z$")
	for line in history.split("\n", false):
		var row: Variant = JSON.parse_string(line)
		assert_true(row is Dictionary)
		assert_true(row.has_all(["v", "ts", "game_day", "actor", "verb", "target", "pos", "details"]))
		assert_eq(int(row.v), 1)
		assert_eq(int(row.game_day), 0)
		assert_not_null(iso.search(row.ts))
		assert_eq(row.target, "hazelett")
		assert_true(row.details is Dictionary)
		if row.verb.begins_with("player_"):
			assert_eq(row.actor, "local-2")
			assert_eq(row.pos.size(), 3)
		else:
			assert_eq(row.actor, "world")
			assert_null(row.pos)
		verbs.append(row.verb)
	assert_eq(verbs, ["world_created", "world_saved", "player_joined", "player_left", "world_loaded"])


func test_v1_migration_preserves_local_and_unidentified_online_records_and_original_bytes() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var legacy := {"local-2": player(), "online-slot-2": player()}
	var old := JSON.stringify({"schema_version": 1, "world": Store.WORLD,
		"created_at": "2026-12-01T10:00:00Z", "last_saved_at": "2026-12-01T12:00:00Z", "players": legacy})
	put(primary, old)
	assert_true(store.open_world())
	var updated: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(primary))
	assert_eq(int(updated.schema_version), Store.VERSION)
	assert_eq(updated.created_at, "2026-12-01T10:00:00Z")
	var original: Dictionary = JSON.parse_string(old)
	for record in original.players.values():
		record["gear"] = JSON.parse_string(JSON.stringify(Store.Gear.starter()))
	assert_eq(updated.players, original.players)
	assert_eq(FileAccess.get_file_as_string(primary + ".bak"), old)
	assert_eq(store.spawn_pose("local-2", 2), Vector4(1, 1.2, 0, -1.25))
	var account := "76561198000000002"
	assert_eq(store.spawn_pose(account, 2), store.spawn_pose("new player", 2))
	store.players[account] = player()
	assert_true(store.save("host_quit"))
	assert_true(restart())
	assert_eq(store.players.size(), 3)
	assert_true(store.players.has("online-slot-2"))
	assert_eq(store.spawn_pose(account, 2), Vector4(1, 1.2, 0, -1.25))


func test_migrate_v1_backup_after_corrupt_primary_keeps_good_v1_backup() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var good := JSON.stringify({"schema_version": 1, "world": Store.WORLD, "created_at": "old",
		"last_saved_at": "old", "players": {"local-2": player()}})
	put(primary + ".bak", good)
	put(primary, "{interrupted")
	assert_true(store.open_world())
	assert_eq(FileAccess.get_file_as_string(primary + ".bak"), good)
	var updated: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(primary))
	assert_eq(int(updated.schema_version), Store.VERSION)
	assert_eq(store.spawn_pose("local-2", 2), Vector4(1, 1.2, 0, -1.25))


func test_v2_upgrades_with_empty_world_changes_and_keeps_v2_backup() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var old := JSON.stringify({"schema_version": 2, "world": Store.WORLD, "created_at": "original",
		"last_saved_at": "previous", "players": {"local-2": player(), "76561198000000002": player()}})
	put(primary, old)
	assert_true(store.open_world())
	var updated: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(primary))
	assert_eq(int(updated.schema_version), Store.VERSION)
	assert_eq(updated.object_changes, {})
	var expected: Dictionary = JSON.parse_string(old).players
	for record in expected.values():
		record["gear"] = JSON.parse_string(JSON.stringify(Store.Gear.starter()))
	assert_eq(updated.players, expected)
	assert_eq(updated.created_at, "original")
	assert_eq(FileAccess.get_file_as_string(primary + ".bak"), old)

func test_whole_world_is_archived_and_repeat_starts_keep_every_backup() -> void:
	assert_true(store.archive_current("same-second"))
	assert_true(store.archived_path.is_empty())
	for i in 2:
		assert_true(store.open_world())
		assert_eq(store.evening.data.index,-1)
		store.events.close()
		put(folder.path_join("family-note.txt"),str(i))
		var bytes := FileAccess.get_file_as_string(primary)
		assert_true(store.archive_current("same-second"))
		var saved := store.archived_path
		assert_eq(FileAccess.get_file_as_string(saved.path_join("family-note.txt")),str(i))
		assert_eq(FileAccess.get_file_as_string(saved.path_join("world.json")),bytes)
		assert_false(DirAccess.dir_exists_absolute(folder))
		assert_eq(saved.get_file(),folder.get_file()+"-same-second"+("-1" if i else ""))
		store = Store.new(folder)
	# Only our test's two archived directories are removed during teardown.
	for suffix in ["","-1"]:
		var saved := folder.get_base_dir().path_join("backups").path_join(folder.get_file()+"-same-second"+suffix)
		for file in DirAccess.get_files_at(saved):
			DirAccess.remove_absolute(saved.path_join(file))
		DirAccess.remove_absolute(saved)

func test_reclaim_label_uses_historic_paid_cost() -> void:
	var controls := preload("res://world/build_controls.gd")
	var part := {"piece":"roof","paid":{"wood":9,"stone":2}}
	assert_eq(controls.reclaim_label(part,true),"Roof panel  ·  Refund 9 wood, 2 stone")
	assert_eq(controls.reclaim_label(part,false),"Roof panel  ·  Fixed")

func test_backup_failure_leaves_old_world_at_original_path() -> void:
	var child := folder.path_join("world")
	store = Store.new(child)
	assert_true(store.open_world())
	store.events.close()
	var bytes := FileAccess.get_file_as_string(child.path_join("world.json"))
	put(folder.path_join("backups"),"occupied path")
	assert_false(store.archive_current("date"))
	assert_eq(FileAccess.get_file_as_string(child.path_join("world.json")),bytes)
	assert_eq(FileAccess.get_file_as_string(folder.path_join("backups")),"occupied path")
	for file in DirAccess.get_files_at(child):
		DirAccess.remove_absolute(child.path_join(file))
	DirAccess.remove_absolute(child)
