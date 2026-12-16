extends GutTest
const Vitals = preload("res://world/vitals.gd")
const Town = preload("res://world/evening/village_morning.gd")
const Days = preload("res://world/evening/story_days.gd")

func test_rest_restarts_after_a_hit_and_never_revives() -> void:
	var v := Vitals.new()
	assert_true(v.hit(15,false,false))
	assert_false(v.rest(9.9))
	assert_true(v.hit(10,false,false))
	assert_false(v.rest(9.9))
	assert_true(v.rest(.1))
	assert_eq(v.health,Vitals.maximum_health()-22)
	v.interrupt_rest()
	assert_false(v.rest(9))
	var loaded := Vitals.new()
	loaded.restore(v.snapshot())
	assert_false(loaded.rest(1))
	for i in 24:
		loaded.rest(1)
	assert_eq(loaded.health,Vitals.maximum_health())
	loaded.hit(999,false,false)
	assert_false(loaded.rest(60))
	assert_true(loaded.is_down())

func test_baxter_waits_clear_then_returns() -> void:
	var town := Town.fresh()
	town.welcomed = true
	var miner := Vector2(2,2)
	var players := {"test":miner}
	var rock := miner+miner.normalized()*2
	Town.update_dog(town,310,players,Vector2.ZERO,{"test":rock})
	var spot := Town.dog_at(town.dog,320)
	assert_gt(spot.distance_to(miner),2.0)
	assert_gt(spot.distance_to(rock),2.0)
	assert_true(Town.update_dog(town,321,players))
	assert_lt(Town.dog_at(town.dog,330).distance_to(miner),1.0)

func test_gift_is_personal_and_free_play_stays_open() -> void:
	var town := {"chapter":4,"story_gates":true,"blades":{"one":"Rowan"}}
	assert_false(Days.waiting_for_blade(town,"one"))
	assert_eq(Days.waiting_for_blade(town,"two"),Days.chapters.has(4))
	town.story_gates = false
	assert_false(Days.waiting_for_blade(town,"two"))

func test_last_pick_swing_releases_without_more_input() -> void:
	var body = preload("res://world/player.tscn").instantiate()
	body.peer_id = NetTransport._local_peer
	body.stable_id = "miner"
	add_child_autofree(body)
	var actor = body.get_node("Settler")
	actor.arm(0)
	assert_gt(body.play_gather("stone_pick", body.position), 0.0)
	assert_eq(actor.swing.kind,"stone_pick")
	for frame in 84:
		await get_tree().physics_frame
	assert_false(actor.swing.swinging())
	assert_ne(actor.action,actor.TWO_HAND)
