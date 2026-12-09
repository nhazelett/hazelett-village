extends GutTest

const Gather = preload("res://world/gathering.gd")
const Store = preload("res://persistence/world_save.gd")
const Registry = preload("res://world/world_registry.gd")
var gather: Gather
var pine := {"kind":"pine", "pos":[0,0,0], "scale":1.0, "sector":1}
var rock := {"kind":"boulder", "pos":[1,0,0], "scale":1.4, "sector":1}


func before_each() -> void:
	gather = Gather.new()


func hit(actor: String, id: String, record: Dictionary, ms: int) -> Dictionary:
	var row := gather.hit_event(actor, Vector3.UP, id, record, ms)
	if not row.is_empty():
		gather.apply_event(row, ms)
	return row


func test_validation_uses_reach_and_one_actor_clock_across_tools() -> void:
	assert_eq(gather.hit_event("nick", Vector3(0, 4, 0), "p", pine, 0), {})
	assert_eq(gather.hit_event("nick", Vector3(INF, 0, 0), "p", pine, 0), {})
	assert_eq(gather.hit_event("nick", Vector3.ZERO, "missing", {}, 0), {})
	assert_eq(gather.hit_event("nick", Vector3.ZERO, "crate", {"kind":"crate"}, 0), {})
	var first := hit("nick", "p", pine, 0)
	assert_eq(first.details.tool, "stone_axe")
	assert_eq(hit("nick", "r", rock, Gather.SWING_MS - 1), {})
	assert_eq(hit("nick", "r", rock, Gather.SWING_MS).details.tool, "stone_pick")
	assert_eq(hit("ezgi", "p", pine, 10).details.site.damage, 2)
	assert_eq(gather.stockpile, {"wood":0, "stone":0})
	assert_eq(Gather.strength({"kind":"pine", "scale":0.81}), 3)
	assert_eq(Gather.strength({"kind":"pine", "scale":1.65}), 5)
	assert_eq(Gather.strength(rock), 4)


func test_same_tick_finish_pays_once_and_events_replay() -> void:
	var replay := Gather.new()
	gather.play_seconds = 45.0
	for i in 3:
		replay.apply_event(hit("nick", "p", pine, i * Gather.SWING_MS))
	var stamp := 3 * Gather.SWING_MS
	var finish := hit("ezgi", "p", pine, stamp)
	assert_eq(finish.verb, "tree_felled")
	assert_eq(finish.actor, "ezgi")
	assert_eq(finish.target, "p")
	assert_eq(finish.pos, pine.pos)
	assert_eq(finish.details.sector, 1)
	assert_eq(finish.details.amount, 4)
	assert_true(finish.ts.ends_with("Z"))
	assert_eq(hit("nick", "p", pine, stamp), {})
	replay.apply_event(JSON.parse_string(JSON.stringify(finish)))
	assert_eq(replay.stockpile, gather.stockpile)
	assert_eq(replay.play_seconds, 45.0)
	assert_eq(float(replay.sites.p.regrow_at), 1245.0)
	assert_eq(gather.closest({"p":pine, "r":rock}, Vector3.UP), "r")


func test_timer_uses_only_host_play_time_and_preserves_drop_precedence() -> void:
	gather.play_seconds = 120.0
	gather.regrow_seconds = 12.0
	var finish := {}
	for i in 4:
		finish = hit("nick", "r", rock, i * Gather.SWING_MS)
	assert_eq(finish.verb, "rock_mined")
	assert_eq(finish.details.amount, 4)
	var after_restart := Gather.new()
	after_restart.restore(JSON.parse_string(JSON.stringify(gather.snapshot())))
	assert_eq(after_restart.play_seconds, 120.0)
	after_restart.play_seconds = 131.99
	assert_eq(after_restart.regrow_event("r", rock), {})
	after_restart.play_seconds = 132.0
	assert_eq(after_restart.regrow_event("r", {}), {})
	assert_eq(after_restart.regrow_event("r", pine), {})
	var row := after_restart.regrow_event("r", rock)
	assert_eq(row.verb, "resource_regrown")
	after_restart.apply_event(row)
	assert_eq(after_restart.regrow_event("r", rock), {})
	assert_eq(after_restart.sites, {})
	assert_eq(after_restart.stockpile, {"wood":0, "stone":4})
	assert_eq(after_restart.hit_event("nick", Vector3.UP, "r", rock, 0).verb, "gather_hit")


func test_save_restores_partial_rock_stump_stockpile_and_remaining_time() -> void:
	var dir := ProjectSettings.globalize_path("user://gather-test-%d" % Time.get_ticks_usec())
	var store := Store.new(dir)
	assert_true(store.open_world())
	gather.play_seconds = 10
	for i in 4:
		hit("nick", "p", pine, i * Gather.SWING_MS)
	hit("ezgi", "r", rock, 3000)
	gather.play_seconds = 450
	store.gathering = gather
	assert_true(store.save("host_quit"))
	store.events.close()
	var back := Store.new(dir)
	assert_true(back.open_world())
	assert_eq(back.gathering.stockpile.wood, 4)
	assert_eq(int(back.gathering.sites.r.damage), 1)
	assert_eq(back.gathering.sites.p.regrow_at - back.gathering.play_seconds, 760.0)
	back.events.close()
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func test_v3_migration_retains_world_edits_and_rejects_corrupt_v4_gather_layer() -> void:
	var edits := {"pine-001":{"op":"remove"}}
	var migrated := Store.migrate(3, {"schema_version":3, "object_changes":edits, "players":{"local-1":{}}})
	assert_eq(migrated.object_changes, edits)
	assert_eq(migrated.players, {"local-1":{}})
	assert_eq(migrated.gathering, Gather.new().snapshot())
	assert_true(Gather.valid(migrated.gathering))
	migrated.gathering.sites["pine-001"] = {"kind":"pine", "regrow_at":-1}
	assert_false(Gather.valid(migrated.gathering))
	migrated.gathering.sites.clear()
	migrated.gathering.stockpile.wood = 0.5
	assert_false(Gather.valid(migrated.gathering))
