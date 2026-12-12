extends GutTest

const Moments = preload("res://memories/smoke_moments.gd")
const Archive = preload("res://memories/smoke_archive.gd")
const ACTOR := "76561198000000001"


func _pick(verb: String, target: String, info := {}, id := ACTOR, who := "Ada") -> Dictionary:
	return Moments.choose({"verb":verb, "actor":id, "target":target, "details":info}, "world one", who)


func test_routine_progress_common_animals_equips_and_ambient_effects_stay_out() -> void:
	for mission in ["embers", "cabin", "garden", "road"]:
		assert_eq(_pick("mission_completed", mission), {})
	for verb in ["request_completed", "gear_equipped", "spell_cast", "red_box_found", "critter_spawned",
			"critter_loot_collected", "hearth_level", "tree_felled", "fireflies", "wonder_spawned"]:
		assert_eq(_pick(verb, "sky_whales", {"rarity":"legendary"}), {})
	assert_eq(_pick("critter_killed", "whisperwood-grove-0", {"species":"mossback"}), {})
	assert_eq(_pick("critter_killed", "test-1", {"species":"old_stump","boss":true}), {})
	assert_eq(_pick("boss_defeated", "old_stump", {"debug":true}), {})
	assert_eq(_pick("weapon_found", "iron_blade", {"rarity":"common"}), {})
	assert_eq(_pick("wonder_witnessed", "deer"), {})
	assert_eq(_pick("wonder_witnessed", "fireflies"), {})
	assert_eq(_pick("wonder_witnessed", "sky_whales", {}, ACTOR, ""), {})


func test_world_firsts_have_stable_keys_for_all_witnesses() -> void:
	var boss := _pick("boss_defeated", "old_stump")
	assert_eq(boss.title, "The fall of Old Stump")
	assert_eq(_pick("critter_killed", "spawn-9", {"boss":true,"species":"old_stump"}, "other").id, boss.id)
	assert_ne(_pick("boss_defeated", "ice_lord").id, boss.id)
	var rare := _pick("weapon_found", "first_light", {"rarity":"rare"})
	assert_eq(rare.title, "Ada found First Light")
	assert_eq(_pick("weapon_found", "first_light", {"rarity":"legendary"}, "other").id, rare.id)
	assert_true(Archive.valid_id(rare.id))
	assert_true(Archive.valid_id(boss.id))
	for subject in ["sky_whales", "glowing_deer", "firefly_swarm"]:
		var choice := _pick("wonder_witnessed", subject)
		assert_true(Archive.valid_id(choice.id))
		assert_eq(_pick("wonder_witnessed", subject, {}, "other").id, choice.id)
	assert_false(Archive.valid_id("wonder-something_else"))
	assert_false(Archive.valid_id("job-../../world"))


func test_first_calling_and_first_magic_belong_to_the_person_even_after_rename_or_retraining() -> void:
	var ids := {}
	for verb in ["profession_awarded", "magic_awakened"]:
		var choice := _pick(verb, "first")
		assert_true(Archive.valid_id(choice.id))
		assert_false(choice.id.contains(ACTOR))
		assert_true(choice.title.contains("Ada"))
		assert_eq(_pick(verb, "different", {}, ACTOR, "Renamed").id, choice.id)
		assert_ne(_pick(verb, "first", {}, "other").id, choice.id)
		ids[choice.id] = true
	assert_eq(ids.size(), 2)


func test_the_same_pair_must_stay_through_one_duet_without_a_skip() -> void:
	var host := Moments.new()
	for second in 10:
		assert_false(host.listening(second, 1, ["A"]))
	for second in range(10, 16):
		assert_false(host.listening(second, 1, ["A", "B"]))
	for second in range(16, 22):
		assert_false(host.listening(second, 1, ["A", "C"]))
	assert_false(host.listening(22, -1, ["A", "C"]))
	assert_false(host.listening(23, 2, ["A", "C"]))
	assert_false(host.listening(90, 2, ["A", "C"]))
	for second in range(91, 98):
		assert_false(host.listening(second, 2, ["A", "C"]))
	assert_true(host.listening(98, 2, ["A", "C", "D"]))
	assert_false(host.listening(99, 3, ["A", "C", "D"]))
	assert_eq(_pick("hearth_song", "first_embers", {"listeners":4,"seconds":12}), {})
	assert_eq(_pick("hearth_song", "two_old_friends", {"listeners":1,"seconds":12}), {})
	assert_eq(_pick("hearth_song", "two_old_friends", {"listeners":3,"seconds":8}).id, "hearth-song")
