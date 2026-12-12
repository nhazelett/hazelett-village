extends GutTest

const Vitals = preload("res://world/vitals.gd")
const Saved = preload("res://world/combat_world.gd")
const Store = preload("res://persistence/world_save.gd")
const Player = preload("res://world/player.tscn")
const Feel = preload("res://world/feel.gd")

func test_stamina_spends_and_refills_only_after_rest() -> void:
	var v := Vitals.new()
	assert_true(v.spend("sidestep"))
	assert_true(v.spend("gather"))
	assert_eq(v.stamina,87.0)
	v.tick(.7)
	assert_eq(v.stamina,87.0)
	v.tick(.2)
	assert_almost_eq(v.stamina,90.0,.00001)
	v.tick(2)
	assert_eq(v.stamina,100.0)
	assert_false(v.spend("unknown"))
	assert_eq(Vitals.cost("sprint_per_second"),0.0)

func test_insufficient_stamina_does_not_start_a_dodge() -> void:
	var player := Player.instantiate()
	add_child_autofree(player)
	player._practice_vitals.stamina = 9.0
	assert_false(player.start_dodge(Vector3.FORWARD,false))
	assert_eq(player.dodging,&"")
	assert_eq(player._practice_vitals.stamina,9.0)
	assert_false(player.is_dodge_safe())

func test_dodge_safety_skips_hits_only_during_the_safe_window() -> void:
	var player := Player.instantiate()
	add_child_autofree(player)
	assert_true(player.start_dodge(Vector3.FORWARD,true))
	var v := Vitals.new()
	assert_true(player.is_dodge_safe())
	assert_false(v.hit(25,player.is_dodge_safe(),false))
	player._clock = float(Feel.get_value("roll","safe_seconds"))+.001
	assert_false(player.is_dodge_safe())
	assert_true(v.hit(25,player.is_dodge_safe(),false))
	assert_eq(v.health,75.0)

func test_defeat_help_and_respawn_have_distinct_health_outcomes() -> void:
	var v := Vitals.new()
	v.stamina = 30.0
	assert_true(v.hit(100,false,false))
	assert_true(v.is_down())
	assert_false(v.spend("light_attack"))
	assert_false(v.hit(25,false,false))
	v.tick(10)
	assert_eq(v.stamina,30.0)
	v.recover(false)
	assert_false(v.is_down())
	assert_eq(v.health,50.0)
	assert_eq(v.stamina,30.0)
	assert_true(v.hit(50,false,false))
	v.recover(true)
	assert_eq(v.health,100.0)
	assert_eq(v.stamina,100.0)

func test_invulnerable_preference_can_be_saved_and_can_prevent_defeat() -> void:
	var prefs = preload("res://ui/preferences.gd").new()
	var file := "user://vitals-prefs-%d.cfg"%Time.get_ticks_usec()
	prefs.load_file(file)
	assert_false(prefs.values.invulnerable)
	prefs.set_option("testing_unlocked",true)
	prefs.set_option("invulnerable",true)
	prefs.load_file(file)
	assert_true(prefs.testing_enabled())
	assert_true(prefs.values.invulnerable)
	var v := Vitals.new()
	assert_true(v.hit(100,false,prefs.values.invulnerable))
	assert_eq(v.health,1.0)
	assert_true(v.hit(25,false,prefs.values.invulnerable),"Protected players still receive hit reactions at one health")
	assert_eq(v.health,1.0)
	assert_false(v.is_down())
	v.hit(25,false,false)
	assert_true(v.is_down())
	prefs.free()
	DirAccess.remove_absolute(file)

func item(id: String, kind: String) -> Dictionary:
	return {"id":id,"kind":kind,"count":1}

func test_keep_inventory_is_default() -> void:
	var world := Saved.new()
	assert_true(world.add("local-1",item("stick","loose_pickup")))
	assert_false(world.drop_collected)
	assert_eq(world.drop("local-1",Vector3.ZERO),"")
	assert_eq(world.carried["local-1"],[item("stick","loose_pickup")])
	assert_eq(world.satchels,{})

func test_drop_moves_only_collected_items_to_one_owner_satchel_at_the_entrance() -> void:
	var world := Saved.new()
	world.drop_collected = true
	var collected := [item("wood","material"),item("apple","food"),item("fur","fur"),item("stone","loose_pickup")]
	var protected := [item("axe","tool"),item("sword","weapon"),item("vest","armor"),
		{"id":"heirloom","kind":"food","count":1,"unique":true},
		{"id":"named","kind":"material","count":1,"maker":"local-2"}]
	for carried: Dictionary in collected+protected:
		assert_true(world.add("local-1",carried))
	var id := world.drop("local-1",Vector3(-80,1,-76))
	assert_eq(world.satchels.size(),1)
	var bag: Dictionary = world.satchels[id]
	assert_almost_eq(float(bag.at[0]),-65.0,.001)
	assert_almost_eq(float(bag.at[2]),-76.0,.001)
	assert_eq(bag.items,collected)
	assert_eq(world.carried["local-1"],protected)
	var at := Saved.point(bag.at)
	assert_false(world.take(id,"local-2",at))
	assert_false(world.take(id,"local-1",at+Vector3.RIGHT*4))
	assert_true(world.take(id,"local-1",at))
	assert_false(world.take(id,"local-1",at))
	assert_eq(world.carried["local-1"],protected+collected)
	assert_true(world.drop("local-1",Vector3(-10,1,2)).length()>0)
	var outside: Dictionary = world.satchels.values()[0]
	assert_eq(outside.at,[-10.0,1.0,2.0])

func test_whisperwood_defeat_moves_the_drop_outside_the_entrance() -> void:
	var world := Saved.new()
	world.drop_collected = true
	assert_true(world.add("local-2",item("wood","material")))
	var bag_id := world.drop("local-2",Vector3(-247,4,9))
	assert_ne(bag_id,"")
	var bag: Dictionary = world.satchels[bag_id]
	assert_eq(bag.owner,"local-2")
	assert_eq(bag.at[0],Saved.Areas.whisperwood.entrance[0])
	assert_eq(bag.at[2],Saved.Areas.whisperwood.entrance[1])
	assert_false(Saved.Areas.inside(Saved.point(bag.at)))

func test_world_save_round_trip_keeps_down_state_spawn_and_owner_satchel() -> void:
	var dir := "user://combat-save-%d"%Time.get_ticks_usec()
	var world := Store.new(dir)
	assert_true(world.open_world())
	world.combat.drop_collected = true
	var v := Vitals.new()
	v.respawn_at = Vector3(4,1,4)
	v.hit(100,false,false)
	v.fall = "move/Down2"
	world.combat.players["local-1"] = v.snapshot()
	world.combat.add("local-1",item("wood","material"))
	var bag := world.combat.drop("local-1",Vector3(-81,1,-79))
	assert_true(world.save("combat test"))
	world.events.close()
	var reopened := Store.new(dir)
	assert_true(reopened.open_world())
	var restored := Vitals.new()
	restored.restore(reopened.combat.players["local-1"])
	assert_true(restored.is_down())
	assert_eq(restored.fall,"move/Down2")
	assert_eq(restored.respawn_at,Vector3(4,1,4))
	assert_true(reopened.combat.drop_collected)
	assert_eq(reopened.combat.satchels[bag].owner,"local-1")
	assert_eq(reopened.combat.satchels[bag].items.size(),1)
	reopened.events.close()
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)

func test_v13_defaults_to_keep_inventory() -> void:
	var migrated := Store.migrate(13,{})
	assert_true(Saved.valid(migrated.combat))
	assert_false(migrated.combat.drop_collected)
