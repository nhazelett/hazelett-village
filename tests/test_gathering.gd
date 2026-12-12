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
	assert_eq(migrated.players, {"local-1":{&"gear":Store.Gear.starter()}})
	assert_eq(migrated.gathering, Gather.new().snapshot())
	assert_true(Gather.valid(migrated.gathering))
	migrated.gathering.sites["pine-001"] = {"kind":"pine", "regrow_at":-1}
	assert_false(Gather.valid(migrated.gathering))
	migrated.gathering.sites.clear()
	migrated.gathering.stockpile.wood = 0.5
	assert_false(Gather.valid(migrated.gathering))


func test_one_press_repeats_only_on_the_locked_target_until_moving() -> void:
	var input := preload("res://world/gather_input.gd").new()
	assert_true(input.swing_due("pine", true, false, 0))
	assert_true(input.swing_due("pine", false, false, 650))
	assert_true(input.swing_due("pine", true, false, 1300), "extra clicks keep swinging (Nick)")
	assert_true(input.swing_due("pine", false, false, 1950))
	assert_true(input.swing_due("pine", true, false, 2100))
	assert_false(input.swing_due("pine", false, true, 2650), "movement or jump takes priority")
	assert_false(input.swing_due("pine", false, false, 3300))
	assert_true(input.swing_due("pine", true, false, 4000))
	assert_false(input.swing_due("rock", false, false, 4650), "a depleted or out-of-range target cannot chain to its neighbor")
	assert_eq(input.locked, "")
	assert_false(input.swing_due("rock", true, true, 4700))


func test_target_keeps_see_through_crown_and_highlight_across_hits_and_trunk_has_no_fade_mask() -> void:
	var registry := Registry.new()
	assert_true(registry.load_layers())
	var view := preload("res://world/placed_objects.gd").new()
	add_child_autofree(view)
	view.display(registry, gather)
	var id := "pine-001"
	var batch: MultiMesh = view._batches[view._object_batch[id]]
	var count := batch.instance_count
	view.set_target(id)
	assert_eq(batch.instance_count, count - 1)
	var selected := view.get_node(id + "/HarvestMesh") as MeshInstance3D
	assert_null(selected.material_override, "Aiming never snaps a tree solid (Nick, v0.6.3)")
	assert_not_null(selected.material_overlay)
	# A17: the fade mask is height-based. Everything below trunk_top stays solid,
	# and the baked tree stands on its own base with a trunk under that line.
	var fade := selected.mesh.surface_get_material(0) as ShaderMaterial
	assert_not_null(fade)
	var trunk_top: float = fade.get_shader_parameter("trunk_top")
	assert_gt(trunk_top, 0.5)
	assert_not_null(fade.get_shader_parameter("albedo_tex"))
	var box := selected.mesh.get_aabb()
	assert_almost_eq(box.position.y, 0.0, 0.01)
	assert_gt(box.size.y, trunk_top * 3.0)
	var heights: PackedVector3Array = selected.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var trunk := 0
	for v in heights:
		trunk += int(v.y < trunk_top)
	assert_gt(trunk, 0)
	var tree: Dictionary = registry.objects[id]
	var row := gather.hit_event("nick", Gather.point(tree.pos), id, tree, 0)
	gather.apply_event(row, 0)
	view.on_gather(row)
	selected = view.get_node(id + "/HarvestMesh")
	assert_null(selected.material_override, "A struck tree keeps the same crown")
	assert_not_null(selected.material_overlay)
	view.set_target("stone-01")
	assert_null(selected.material_overlay)
	assert_null(selected.material_override)
	assert_not_null(view.get_node("stone-01/HarvestMesh").material_overlay)
	view.set_target("")
	assert_false(view.has_node("stone-01/HarvestMesh"))


func test_aimed_tree_never_goes_missing_when_its_body_is_rebuilt() -> void:
	# Nick v0.6.3: a tree stayed invisible until another tree was chopped.
	var registry := Registry.new()
	assert_true(registry.load_layers())
	var view := preload("res://world/placed_objects.gd").new()
	add_child_autofree(view)
	view.display(registry, gather)
	var id := "pine-001"
	var batch: MultiMesh = view._batches[view._object_batch[id]]
	var count := batch.instance_count
	view.set_target(id)
	assert_eq(batch.instance_count, count - 1, "the aimed copy stands in for it")
	view._replace(id, registry.objects[id])
	var shown := batch.instance_count + int(view.has_node(id + "/HarvestMesh"))
	assert_eq(shown, count, "rebuilt while aimed: drawn exactly once")
	view.set_target("")
	assert_eq(batch.instance_count, count)
	# Walking away unloads the tree's cell while it is still aimed at.
	view.set_target(id)
	var body := view.get_node(id)
	view.remove_child(body)
	body.free()
	view.set_target("")
	assert_eq(batch.instance_count, count, "the batch draws it again once nothing stands in for it")


func test_aimed_and_hit_rocks_keep_their_size() -> void:
	var registry := Registry.new()
	assert_true(registry.load_layers())
	var view := preload("res://world/placed_objects.gd").new()
	add_child_autofree(view)
	view.display(registry, gather)
	var id := "stone-01"
	var rock: Dictionary = registry.objects[id]
	rock.scale = 1.4
	view._replace(id, rock)
	view.set_target(id)
	var aimed := (view.get_node(id + "/HarvestMesh") as Node3D).global_transform.basis.get_scale().x
	assert_almost_eq(aimed, 1.4, 0.001, "Aiming shows the boulder at its real size")
	var row := gather.hit_event("nick", Gather.point(rock.pos), id, rock, 0)
	gather.apply_event(row, 0)
	view._land(row, rock, view.get_node(id).transform, null)
	var hit := (view.get_node(id + "/HarvestMesh") as Node3D).global_transform.basis.get_scale().x
	assert_lt(hit, aimed, "The first hit only ever wears it down")
	assert_gt(hit, aimed * 0.8)


func test_instant_pickup_race_and_saved_respawn_deadlines() -> void:
	var registry := Registry.new()
	assert_true(registry.load_layers())
	var dir := ProjectSettings.globalize_path("user://loose-test-%d" % Time.get_ticks_usec())
	var store := Store.new(dir)
	assert_true(store.open_world())
	var picker := store.gathering
	picker.play_seconds = 30.0
	for id: String in ["stick-01", "pebble-01"]:
		var item: Dictionary = registry.objects[id]
		var pos := Gather.point(item.pos)
		assert_eq(picker.pickup_event("nick", pos + Vector3.UP * 3.0, id, item), {})
		assert_eq(picker.hit_event("nick", pos, id, item, 0), {})
		var row := picker.pickup_event("nick", pos, id, item)
		assert_eq(row.verb, "item_picked_up")
		assert_eq(row.target, id)
		assert_eq(row.details.sector, item.sector)
		assert_eq(row.details.amount, 1)
		assert_true(store.events.write(row))
		picker.apply_event(row, 0)
		assert_eq(picker.pickup_event("ezgi", pos, id, item), {})
	picker.play_seconds += 90.0
	assert_true(store.save("host_quit"))
	store.events.close()
	var back := Store.new(dir)
	assert_true(back.open_world())
	picker = back.gathering
	assert_eq(picker.stockpile, {"wood":1,"stone":1})
	assert_eq(picker.sites["pebble-01"].regrow_at - picker.play_seconds, 510.0)
	var pebble: Dictionary = registry.objects["pebble-01"]
	assert_eq(picker.regrow_event("pebble-01", pebble), {})
	picker.play_seconds += 510.0
	var growth := picker.regrow_event("pebble-01", pebble)
	assert_eq(growth.verb, "resource_regrown")
	picker.apply_event(growth)
	assert_eq(picker.stockpile.stone, 1)
	assert_eq(picker.pickup_event("ezgi", Gather.point(pebble.pos), "pebble-01", pebble).details.total, 2)
	back.events.close()
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func test_v025_world_keeps_its_gathering_layer_on_upgrade() -> void:
	gather.play_seconds = 84.0
	for i in 4:
		hit("nick", "pine", pine, i * Gather.SWING_MS)
	var layer := gather.snapshot()
	var old := {"schema_version":4, "gathering":layer.duplicate(true), "object_changes":{"retired":{"op":"remove"}}}
	var upgraded := Store.migrate(4, old)
	assert_eq(upgraded.schema_version, Store.VERSION)
	assert_eq(upgraded.gathering, layer)
	assert_eq(upgraded.object_changes, {"retired":{"op":"remove"}})


func test_one_click_survives_host_cooldown_refusals() -> void:
	# v0.6.8 bug (Nick's F8 note): the host refuses retries while the last
	# swing recovers, and the player cancelled the lock on the first refusal,
	# so every swing needed a new click.
	var input := preload("res://world/gather_input.gd").new()
	var host_ready := 0
	var hits := 0
	for now in range(0, 5001, 100):
		var pressed := now == 0
		if not input.swing_due("pine", pressed, false, now):
			continue
		if now >= host_ready:
			input.accepted()
			hits += 1
			host_ready = now + 1000
		elif input.refused():
			input.locked = ""
	assert_eq(input.locked, "pine", "still chopping without another click")
	assert_eq(hits, 6, "one swing per second for five seconds from one click")


func test_first_refused_swing_drops_the_lock() -> void:
	var input := preload("res://world/gather_input.gd").new()
	assert_true(input.swing_due("pine", true, false, 0))
	assert_true(input.refused(), "out of stamina or blocked on the very first swing")
