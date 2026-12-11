extends GutTest

const Brain = preload("res://world/critter_brain.gd")
const Data = preload("res://world/critter_data.gd")
const Tokens = preload("res://world/critter_tokens.gd")
const Herd = preload("res://network/critter_session.gd")
const Combat = preload("res://network/combat_session.gd")
const Store = preload("res://persistence/world_save.gd")
const Registry = preload("res://world/world_registry.gd")
const Player = preload("res://world/player.tscn")

var hits := []
var tokens: Tokens


class TestNet extends RefCounted:
	var registry := Registry.new()
	var gathering
	var _world: Store
	var _bodies := {}
	var _motion := {}
	var _links := {}
	var combat: Combat

	func change_world_object(actor: String, id: String, edit: Dictionary) -> bool:
		var event := registry.event_for(actor,id,edit)
		if event.is_empty() or not _world.events.write(event):
			return false
		registry.apply_event(event)
		return true


func before_each() -> void:
	tokens = Tokens.new()
	hits.clear()


func _walk(at: Vector3, stride: Vector3) -> Vector3:
	return at+stride


func _hit(peer: int, amount: float, source: String, kind: String) -> void:
	hits.append([peer,amount,source,kind])


func test_hare_flees_when_a_nearby_player_approaches() -> void:
	var hare := Brain.new("hare","hare","meadow",Vector3.ZERO)
	hare.tick(.1,1.0,{2:Vector3.RIGHT*3},tokens,_walk,_hit)
	assert_eq(hare.state,"flee")
	assert_lt(hare.position.x,0.0)
	assert_true(hits.is_empty())


func test_home_boar_ignores_players_until_hit_then_chases_and_attacks() -> void:
	var boar := Brain.new("boar","boar","meadow",Vector3.ZERO)
	var people := {2:Vector3.RIGHT}
	boar.tick(.1,1.0,people,tokens,_walk,_hit)
	assert_eq(boar.target,0)
	assert_ne(boar.state,"attack")
	assert_true(hits.is_empty())
	boar.hurt(5,2,people[2],false,1.0,tokens)
	assert_eq(boar.state,"chase")
	assert_eq(boar.action,"Hit")
	boar.tick(.1,2.0,people,tokens,_walk,_hit)
	assert_eq(boar.state,"attack")
	assert_true(hits.is_empty(),"An attack has a windup before the strike.")
	boar.tick(.1,2.6,people,tokens,_walk,_hit)
	assert_eq(hits,[[2,16.0,"boar","heavy"]])


func test_whisperwood_boar_charges_without_being_hit() -> void:
	var boar := Brain.new("boar","whisperwood_boar","woods",Vector3.ZERO)
	var people := {2:Vector3.RIGHT*3}
	boar.tick(.1,1.0,people,tokens,_walk,_hit)
	assert_eq(boar.state,"alert")
	boar.tick(.1,1.3,people,tokens,_walk,_hit)
	assert_eq(boar.state,"chase")
	boar.tick(.1,1.4,people,tokens,_walk,_hit)
	assert_gt(boar.position.x,0.0)
	assert_eq(boar.health,100.0)


func test_third_attacker_circles_until_a_token_is_released() -> void:
	var people := {2:Vector3.RIGHT}
	var boars: Array[Brain] = []
	for index in 3:
		var boar := Brain.new("boar-%d"%index,"boar","meadow",Vector3.ZERO)
		boars.append(boar)
		boar.hurt(5,2,people[2],false,1.0,tokens)
		boar.tick(.1,2.0,people,tokens,_walk,_hit)
	assert_eq(boars[0].state,"attack")
	assert_eq(boars[1].state,"attack")
	assert_eq(boars[2].state,"chase")
	assert_eq(tokens.holders[2].size(),2)
	boars[0].hurt(100,2,people[2],true,2.2,tokens)
	boars[2].position = Vector3.ZERO
	boars[2].tick(.1,2.3,people,tokens,_walk,_hit)
	assert_eq(boars[2].state,"attack")
	assert_eq(tokens.holders[2].size(),2)


func test_critter_strike_respects_the_players_dodge_safe_window() -> void:
	var player := Player.instantiate()
	add_child_autofree(player)
	assert_true(player.start_dodge(Vector3.FORWARD,false))
	var game := TestNet.new()
	var combat := Combat.new()
	autofree(combat)
	combat.net = game
	combat.world = Combat.Saved.new()
	game._bodies[2] = player
	var boar := Brain.new("boar","boar","meadow",Vector3.ZERO)
	var people := {2:Vector3.RIGHT}
	boar.hurt(5,2,people[2],false,1.0,tokens)
	boar.tick(.1,2.0,people,tokens,_walk,combat.apply_hit)
	assert_eq(boar.state,"attack")
	boar.tick(.1,2.6,people,tokens,_walk,combat.apply_hit)
	assert_true(is_inf(boar.strike_at),"The critter spent its strike.")
	assert_eq(combat.get_vitals(2).health,100.0)


func test_every_authored_critter_is_outside_village_and_plots() -> void:
	var game := TestNet.new()
	assert_true(game.registry.load_layers())
	game._world = Store.new()
	game.gathering = game._world.gathering
	var herd := Herd.new()
	autofree(herd)
	herd.net = game
	herd.start(game._world,game.registry.critter_zones)
	assert_eq(herd.brains.size(),22)
	assert_false(herd._in_wilds(Vector3.ZERO))
	for plot in herd._plots:
		var center := plot.get_center()
		assert_false(herd._in_wilds(Vector3(center.x,0,center.y)))
	for boar: Brain in herd.brains.values():
		assert_true(herd._in_wilds(boar.position))
		assert_true(herd._valid_place(boar.position))

func test_uphill_loot_uses_the_same_reach_for_guest_and_host() -> void:
	var path := "user://critter-pickup-%d"%Time.get_ticks_usec()
	var game := TestNet.new()
	game._world = Store.new(path)
	assert_true(game._world.open_world())
	assert_true(game.registry.load_layers())
	game._world.object_changes = game.registry.changes
	game.combat = Combat.new()
	autofree(game.combat)
	game.combat.net = game
	game.combat.world = game._world.combat
	var guest := Player.instantiate()
	guest.stable_id = "local-2"
	add_child_autofree(guest)
	game._bodies[2] = guest
	# The uphill bundle and guest pose from the failed four-player run.
	var center := Vector3(-166.15326,17.12445,-32.70859)
	var bundle := "loot-uphill"
	var items: Array = Data.loot.boar
	assert_true(game.change_world_object("local-2",bundle,{"op":"add","fields":{
		"kind":"critter_loot","pos":[-165.84531,17.40389,-30.21472],"loot":items}}))
	var herd := Herd.new()
	autofree(herd)
	herd.net = game
	herd.world = game._world
	assert_eq(herd.nearby_loot(center),bundle)
	game._motion[2] = {"position":center+Vector3.FORWARD}
	herd._take(2,bundle)
	assert_true(game.registry.objects.has(bundle),"The host's own out-of-range pose denies pickup.")
	assert_false(game._world.combat.carried.has("local-2"))
	game._motion[2].position = center
	herd._take(2,bundle)
	assert_false(game.registry.objects.has(bundle),"The host accepts the same pose that offered the prompt.")
	assert_eq(game._world.combat.carried.get("local-2",[]),items)
	herd._take(2,bundle)
	assert_eq(game._world.combat.carried.get("local-2",[]),items,"A repeated request does not grant more loot.")
	game._world.events.close()
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func test_death_creates_loot_events_and_survives_world_reload() -> void:
	var path := "user://critter-save-%d"%Time.get_ticks_usec()
	var game := TestNet.new()
	game._world = Store.new(path)
	assert_true(game._world.open_world())
	assert_true(game.registry.load_layers())
	game._world.object_changes = game.registry.changes
	game.gathering = game._world.gathering
	game.combat = Combat.new()
	autofree(game.combat)
	var player := Player.instantiate()
	player.stable_id = "local-1"
	add_child_autofree(player)
	game._bodies[1] = player
	game._motion[1] = {"position":Vector3.ZERO}
	var herd := Herd.new()
	autofree(herd)
	herd.net = game
	herd.start(game._world,game.registry.critter_zones)
	var boar := herd.brains["pinehollow-0"]
	assert_true(herd.damage(boar.id,100,1,"heavy"))
	assert_false(herd.damage(boar.id,100,1,"heavy"),"A second hit cannot duplicate loot.")
	assert_eq(boar.state,"dead")
	assert_eq(boar.action,"Die")
	var drop: Array = game.registry.objects.values().filter(func(row): return row.kind=="critter_loot")
	assert_eq(drop.size(),1)
	assert_eq(drop[0].loot,Data.loot.boar)
	var history := FileAccess.get_file_as_string(path.path_join("events.jsonl"))
	assert_string_contains(history,"\"verb\":\"critter_hit\"")
	assert_string_contains(history,"\"verb\":\"critter_killed\"")
	game._world.events.close()
	var reloaded := Store.new(path)
	assert_true(reloaded.open_world())
	assert_eq(float(reloaded.critters[boar.id].health),0.0)
	assert_almost_eq(float(reloaded.critters[boar.id].respawn_at),boar.respawn_at,0.000001)
	var restored := Registry.new()
	assert_true(restored.load_layers())
	assert_true(restored.restore(reloaded.object_changes))
	assert_eq(restored.objects.values().filter(func(row): return row.kind=="critter_loot")[0].loot,Data.loot.boar)
	reloaded.events.close()
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)
