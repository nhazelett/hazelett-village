extends GutTest

const Archive = preload("res://memories/smoke_archive.gd")
const Recorder = preload("res://memories/smoke_recorder.gd")
const STAMP := "2026-12-12T12:00:00Z"
const Session = preload("res://memories/smoke_session.gd")
const Events = preload("res://persistence/event_log.gd")


class Guest extends Node:
	var stable_id := "local-1"
	var player_name := "Ada"


var _world: String
var _archive: Archive


func before_each() -> void:
	_world = ProjectSettings.globalize_path("user://smoke-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_archive = Archive.new(_world)


func after_each() -> void:
	for folder: String in [_archive.folder, _world]:
		if DirAccess.dir_exists_absolute(folder):
			for file in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file))
			DirAccess.remove_absolute(folder)


func _start() -> Recorder:
	var recorder := Recorder.new()
	recorder.sample(1.0, {"local-1":[1.0, 0.9, 0.0, 0.2, "Idle", 0.1, ""]},
		{"local-1":{"name":"Ada", "color":"fbc983", "look":{}}})
	recorder.event(1.0, {"actor":"local-1", "verb":"mission_completed", "target":"cabin", "pos":[1, 0, 0]})
	assert_true(recorder.mark(1.0, "cabin", "Our first cabin", Vector3.RIGHT))
	return recorder


func test_eight_players_for_one_minute_round_trip_within_storage_budget() -> void:
	var recorder := Recorder.new()
	var people := {}
	var poses := {}
	for seat in 8:
		people["local-%d" % seat] = {"name":"Player %d" % seat, "color":"6789ab", "look":{"height":1.05}}
	var started := Time.get_ticks_usec()
	for tick in 1201:
		var now: float = tick / 20.0
		for seat in 8:
			var yaw: float = now + seat
			poses["local-%d" % seat] = [cos(yaw) * 10, 0.9, sin(yaw) * 10, yaw, "move/Walk", fmod(now, 0.8), "axe"]
		recorder.sample(now, poses, people)
		if tick == 600:
			assert_true(recorder.mark(now, "hearth-song", "When the fireflies joined in", Vector3.ZERO))
	var clip: Dictionary = recorder.drain(60.0)[0]
	var sampled := Time.get_ticks_usec()
	var worker := Thread.new()
	assert_eq(worker.start(Archive.prepare.bind(clip, STAMP)), OK)
	var data_to_save: PackedByteArray = worker.wait_to_finish()
	var packed := Time.get_ticks_usec()
	assert_false(_archive.store_prepared(clip, STAMP, data_to_save).is_empty())
	var stored := Time.get_ticks_usec()
	var data := Archive.new(_world).read("hearth-song")
	var decoded := Archive.decode(data)
	var finished := Time.get_ticks_usec()
	assert_false(decoded.is_empty())
	if decoded.is_empty():
		return
	var raw_size := var_to_bytes(clip).size()
	print("Smoke 8 players x 1201 frames: raw=%dB stored=%dB capture=%.2fms worker=%.2fms commit=%.2fms load=%.2fms" %
		[raw_size, data.size(), (sampled - started) / 1000.0, (packed - sampled) / 1000.0,
		(stored - packed) / 1000.0, (finished - stored) / 1000.0])
	assert_true(raw_size <= Archive.MAX_RAW)
	assert_true(data.size() <= Archive.MAX_PACKED)
	assert_eq(decoded.people.size(), 8)
	assert_eq(decoded.frames.size(), 1201)
	assert_eq(decoded.frames[-1][1].size(), 8)
	assert_eq(decoded.duration, 60.0)
	assert_eq(decoded.moment, 30.0)
	assert_true(decoded == clip, "all eight tracks survive encoding and disk reload")


func test_interrupted_write_keeps_the_lead_in_and_final_clip_replaces_it() -> void:
	var recorder := _start()
	var partial: Dictionary = recorder.snapshot(1.0)[0]
	assert_false(_archive.store_clip(partial, STAMP).is_empty())
	var temp := _archive.folder.path_join("cabin.smoke.tmp")
	var file := FileAccess.open(temp, FileAccess.WRITE)
	file.store_8(0)
	file.close()
	var restarted := Archive.new(_world)
	assert_eq(restarted.cards().size(), 1)
	assert_eq(Archive.decode(restarted.read("cabin")), partial)
	var finished: Dictionary = recorder.drain(8.0, true)[0]
	assert_false(restarted.store_clip(finished, STAMP).is_empty())
	assert_false(FileAccess.file_exists(temp))
	assert_eq(_archive.cards().size(), 1)
	assert_eq(_archive.cards()[0].duration, 7.0)
	assert_eq(Archive.decode(_archive.read("cabin")), finished)
	var fresh := Archive.new(_world.path_join("fresh"))
	assert_true(fresh.cards().is_empty())
	assert_true(fresh.read("cabin").is_empty())


func test_pinned_memories_survive_finalization_and_restart_without_editing_the_recording() -> void:
	var recorder := _start()
	var initial: Dictionary = recorder.snapshot(1.0)[0]
	assert_false(_archive.set_favorite("cabin", true))
	_archive.store_clip(initial, STAMP)
	assert_true(_archive.set_favorite("cabin", true))
	var card := _archive.store_clip(recorder.drain(31.0)[0], STAMP)
	assert_true(card.favorite)
	initial.id = "manual-2"
	_archive.store_clip(initial, "2026-12-13T00:00:00Z")
	var reopened := Archive.new(_world)
	var original := reopened.read("cabin")
	assert_eq(reopened.cards()[0].id, "cabin")
	assert_true(reopened.cards()[0].favorite)
	assert_true(reopened.set_favorite("cabin", false))
	assert_eq(Archive.new(_world).cards()[0].id, "manual-2")
	assert_eq(original, reopened.read("cabin"))
	assert_false(reopened.set_favorite("../cabin", true))


func test_bad_checksum_truncation_and_future_version_leave_other_cards_readable() -> void:
	var clip: Dictionary = _start().snapshot(1.0)[0]
	assert_false(_archive.store_clip(clip, STAMP).is_empty())
	clip.id = "manual-1"
	var data := Archive.encode(clip, STAMP)
	var corrupt := data.duplicate()
	corrupt[-1] ^= 1
	var future := data.duplicate()
	future.encode_u32(0, 0x324D5348) # HSM2 with an otherwise valid checksum
	future.resize(future.size() - Archive.HASH_SIZE)
	future.append_array(Archive._hash(future))
	for broken: PackedByteArray in [corrupt, data.slice(0, 7), future]:
		var file := FileAccess.open(_archive.folder.path_join("manual-1.smoke"), FileAccess.WRITE)
		file.store_buffer(broken)
		file.close()
		assert_true(Archive.decode(_archive.read("manual-1")).is_empty())
		var cards := _archive.cards()
		assert_eq(cards.size(), 1)
		assert_eq(cards[0].id, "cabin")


# Future producers are fixtures here. Exercise the real host event log, not
# just the rules table, so a new producer cannot silently flood a saved album.
func test_firsts_use_the_host_log_and_stay_unique_across_world_reopen() -> void:
	var events := Events.new()
	assert_eq(DirAccess.make_dir_recursive_absolute(_world), OK)
	assert_eq(events.open(_world.path_join("events.jsonl")), OK)
	var world := {"directory":_world, "created_at":STAMP, "events":events}
	var host := Session.new()
	var guest := Guest.new()
	host.net = {"_world":world, "_bodies":{1:guest}, "_motion":{}, "_links":{}, "gathering":{"play_seconds":10.0}}
	for pass_index in 2:
		host.start(world)
		# A participant is present and has been sampled on the host clock.
		host._recorder.sample(10.0, {"local-1":[1.0, .9, .0, .0, "Idle", .0, ""]},
			{"local-1":{"name":guest.player_name, "color":"8634cc", "look":{}}})
		var pos := [1.0, .9, .0]
		events.append("local-1", "mission_completed", "embers", pos, {})
		events.append("local-1", "gear_equipped", "sword", pos, {"pick":{"whole":100}})
		assert_eq(host.catalog.size(), 0 if pass_index == 0 else 7)
		for copy in 2:
			events.append("local-1", "boss_defeated", "old_stump", pos, {})
			events.append("local-1", "weapon_found", "first_light", pos, {"rarity":"rare"})
			events.append("local-1", "profession_awarded", "smith" if copy else "farmer", pos, {})
			events.append("local-1", "magic_awakened", "light", pos, {})
			for subject in ["sky_whales", "glowing_deer", "firefly_swarm"]:
				events.append("local-1", "wonder_witnessed", subject, pos, {})
		assert_eq(host.catalog.size(), 7)
		host.finish()
		guest.player_name = "Renamed"
	assert_eq(_archive.cards().size(), 7)
	for card: Dictionary in _archive.cards():
		var clip := Archive.decode(_archive.read(card.id))
		assert_false(clip.is_empty())
		assert_false(JSON.stringify(clip).contains("local-1"))
		assert_false(card.title.contains("Renamed"))
	host.free()
	guest.free()
	events.close()


func test_only_known_moments_and_canonical_manual_numbers_reach_disk() -> void:
	var clip: Dictionary = _start().snapshot(1.0)[0]
	for id in ["", "../cabin", "new/cabin", "cabin.smoke", "manual-0", "manual-01", "manual-1000000"]:
		assert_false(Archive.valid_id(id))
		clip.id = id
		assert_true(_archive.store_clip(clip, STAMP).is_empty())
		assert_true(_archive.read(id).is_empty())
	assert_false(DirAccess.dir_exists_absolute(_archive.folder))
	assert_true(Archive.valid_id("manual-1"))
