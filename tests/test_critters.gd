extends GutTest

const Brain = preload("res://world/critter_brain.gd")
const Data = preload("res://world/critter_data.gd")
const Tokens = preload("res://world/critter_tokens.gd")
const Herd = preload("res://network/critter_session.gd")
const Combat = preload("res://network/combat_session.gd")
const Store = preload("res://persistence/world_save.gd")
const Registry = preload("res://world/world_registry.gd")
const Player = preload("res://world/player.tscn")
const Areas = preload("res://world/world_areas.gd")

var hits := []
var tokens: Tokens


class TestNet extends RefCounted:
	var registry := Registry.new()
	var gathering
	var _world: Store
	var _bodies := {}
	var _motion := {}
	var _links := {}
	var _local_peer := 1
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


func _hit(peer: int, amount: float, source: String, kind: String) -> bool:
	hits.append([peer,amount,source,kind])
	return true


func _tick_foe(foe: Brain, now: float, people: Dictionary, strike: Callable = Callable()) -> void:
	foe.tick(float(Data.rules.foes.tick_seconds),now,people,tokens,_walk,strike if strike.is_valid() else _hit)


func _start_attack(foe: Brain, people: Dictionary, now := 1.0) -> void:
	_tick_foe(foe,now,people)
	_tick_foe(foe,now+float(Data.rules.behavior.alert_seconds),people)
	_tick_foe(foe,now+float(Data.rules.behavior.alert_seconds)+0.1,people)


func test_thornling_pursues_then_spends_a_token_to_lunge() -> void:
	var thorn := Brain.new("thorn","thornling","",Vector3.ZERO)
	var people := {2: Vector3.RIGHT*5}
	_start_attack(thorn,people)
	assert_eq(thorn.state,"chase")
	assert_eq(thorn.target,2)
	assert_gt(thorn.position.x,0.0)
	assert_false(tokens.holders.has(2))
	people[2] = Vector3.RIGHT*2
	_tick_foe(thorn,2.0,people)
	assert_eq(thorn.attack_id,"thornling_lunge")
	assert_eq(thorn.attack_phase,"windup")
	assert_eq(tokens.holders[2].keys(),["thorn"])
	_tick_foe(thorn,thorn.phase_until,people)
	var active_at := thorn.phase_since
	for tick in 8:
		_tick_foe(thorn,active_at+0.033*(tick+1),people)
	assert_eq(hits,[[2,6.0,"thorn","light"]])


func test_third_thornling_orbits_and_feints_without_attacking() -> void:
	var actors: Array[Brain] = [
		Brain.new("first","thornling","",Vector3.RIGHT*2),
		Brain.new("second","thornling","",Vector3.LEFT*2),
		Brain.new("third","thornling","",Vector3.BACK*3.5)]
	var people := {2:Vector3.ZERO}
	for foe in actors:
		_start_attack(foe,people)
	assert_eq(tokens.holders[2].size(),2)
	var waiting := actors[2]
	assert_eq(waiting.state,"circle")
	assert_eq(waiting.action,"Feint")
	assert_eq(waiting.attack_phase,"")
	for step in 28:
		_tick_foe(waiting,1.51+0.032*step,people)
	assert_ne(waiting.position.x,0.0,"The waiting Thornling moved sideways.")
	assert_between(waiting.position.length(),3.0,4.0)
	assert_true(hits.is_empty())


func test_gold_window_and_host_stagger_cancel_damage() -> void:
	var herd := Herd.new()
	autofree(herd)
	herd.net = TestNet.new()
	herd.world = Store.new()
	tokens = herd.tokens
	var thorn := Brain.new("thorn","thornling","",Vector3.ZERO)
	herd.brains[thorn.id] = thorn
	var people := {2:Vector3.RIGHT}
	assert_false(herd.parry_window(thorn.id))
	_start_attack(thorn,people)
	assert_false(thorn.parry_window(thorn.phase_since + 0.01))
	_tick_foe(thorn,thorn.phase_until,people)
	herd.world.gathering.play_seconds = thorn.phase_since
	assert_eq(thorn.attack_phase,"active")
	assert_true(herd.parry_window(thorn.id))
	assert_false(thorn.parry_window(thorn.phase_until))
	var scheduled_strike := thorn.strike_at
	assert_true(herd.stagger_critter(thorn.id,0.75))
	assert_eq(thorn.action,"Hit")
	assert_eq(thorn.state,"recover")
	assert_eq(thorn.attack_phase,"")
	assert_false(tokens.holders.has(2))
	assert_false(herd.parry_window(thorn.id))
	_tick_foe(thorn,scheduled_strike+0.01,people)
	assert_true(hits.is_empty())


func test_red_mossback_slam_hits_all_in_range_except_dodge_safe_player() -> void:
	var mossback := Brain.new("mossback","mossback","",Vector3.ZERO)
	mossback._next_attack = int(mossback.profile.heavy_every)-1
	var people := {2:Vector3.RIGHT,3:Vector3.BACK*2,4:Vector3.LEFT*3,5:Vector3.FORWARD*4}
	var game := TestNet.new()
	var path := "user://slam-%d"%Time.get_ticks_usec()
	game._world = Store.new(path)
	assert_true(game._world.open_world())
	var combat := Combat.new()
	autofree(combat)
	combat.net = game
	combat.world = game._world.combat
	for peer: int in people:
		var body := Player.instantiate()
		add_child_autofree(body)
		body.stable_id = "slam-%d"%peer
		game._bodies[peer] = body
		game._motion[peer] = {"position":people[peer]}
	assert_true(game._bodies[3].start_dodge(Vector3.FORWARD,false))
	_start_attack(mossback,people)
	assert_eq(mossback.attack_id,"mossback_slam")
	assert_false(mossback.parry_window(mossback.phase_since))
	_tick_foe(mossback,mossback.phase_until,people,combat.apply_hit)
	assert_eq(mossback.attack_phase,"active")
	assert_false(mossback.parry_window(mossback.phase_since + 0.01))
	var attack_rows := []
	mossback.report_attack = func(_body, outcomes, _result): attack_rows.append(outcomes)
	_tick_foe(mossback,mossback.strike_at,people,combat.apply_hit)
	_tick_foe(mossback,mossback.phase_until,people,combat.apply_hit)
	assert_eq(combat.get_vitals(2).health,83.0)
	assert_eq(combat.get_vitals(3).health,100.0)
	assert_eq(combat.get_vitals(4).health,83.0)
	assert_eq(combat.get_vitals(5).health,100.0)
	assert_eq(attack_rows,[{2:"hit",3:"dodged",4:"hit"}])
	assert_eq(mossback.attack_phase,"recover")
	assert_false(mossback.parry_window(mossback.phase_since + 0.01))
	game._world.events.close()
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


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
	var people := {2:Vector3.RIGHT*4}
	boar.tick(.1,1.0,people,tokens,_walk,_hit)
	assert_eq(boar.state,"alert")
	boar.tick(.1,1.3,people,tokens,_walk,_hit)
	assert_eq(boar.state,"chase")
	boar.tick(.1,1.4,people,tokens,_walk,_hit)
	assert_gt(boar.position.x,0.0)
	assert_eq(boar.health,46.0)
	people[2] = Vector3.RIGHT
	_tick_foe(boar,1.6,people)
	assert_eq(boar.attack_id,"boar_rush")
	assert_true(boar.attack.parry)
	assert_eq(boar.attack_phase,"windup")
	assert_true(hits.is_empty())
	_tick_foe(boar,boar.phase_until,people)
	assert_true(boar.parry_window(boar.phase_since+.01))
	_tick_foe(boar,boar.strike_at,people)
	assert_eq(hits,[[2,9.0,"boar","light"]])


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
	var valley_critters := 0
	var residents := 0
	assert_false(herd._in_wilds(Vector3.ZERO))
	for plot in herd._plots:
		var center := plot.get_center()
		assert_false(herd._in_wilds(Vector3(center.x,0,center.y)))
	for boar: Brain in herd.brains.values():
		assert_true(herd._in_wilds(boar.position))
		assert_true(herd._valid_place(boar.position))
		if herd._resident(boar):
			assert_true(Areas.inside(boar.position))
			residents += 1
		else:
			assert_false(Areas.inside(boar.position))
			assert_false(boar.profile.get("foe",false))
			valley_critters += 1
	assert_eq(valley_critters,22)
	assert_eq(residents,int(Herd.W.population))
	herd.start(game._world,[{"id":"no-foes","center":[-150.0,124.0],"radius":12.0,
		"species":["thornling","mossback"]}])
	assert_true(herd.brains.is_empty(),"Testing foes cannot be placed by an authored valley zone.")

func test_whisperwood_has_a_safe_named_entrance_past_the_homesteads() -> void:
	var registry := Registry.new()
	assert_true(registry.load_layers())
	var entry := Areas.point(Areas.whisperwood.entrance)
	assert_eq(Areas.bounds.size,Vector2(120,120))
	assert_gt(entry.length(),150.0)
	assert_false(Areas.bounds.has_point(entry))
	assert_true(Areas.foe_range(Vector3(entry.x,0,entry.y),Herd.W.entrance_leash))
	var center := Areas.bounds.get_center()
	assert_eq(registry.sector_at(Vector3(center.x,0,center.y)).name,"Whisperwood")
	for row: Dictionary in Herd.Ground.plot_catalog.bounds:
		for i in int(row.count):
			var plot := (Vector2.RIGHT.rotated(TAU*i/float(row.count))*float(row.radius)).round()
			var half := Vector2.ONE*float(row.side)*0.5
			assert_false(Areas.bounds.intersects(Rect2(plot-half,half*2.0)))

func _gate_offset(metres: float) -> Vector3:
	var p := Areas.threshold + Areas.outward * metres
	return Vector3(p.x, 0, p.y)


func test_market_trail_keeps_whisperwood_and_its_leash_clear_of_the_entire_west_wing() -> void:
	# #99 owns the plan. Exercise the agreed boundary here even before it lands,
	# then follow the actual district if it grows or moves.
	const ZONES := "res://world/data/public_zones.json"
	var plan := {"market_half_width":176,"market_start":72,"market_bend":30,"lane_half_width":10}
	if FileAccess.file_exists(ZONES):
		plan = JSON.parse_string(FileAccess.get_file_as_string(ZONES))
	var west := -float(plan.market_half_width)
	var wing := Vector2(west, float(plan.market_start) + float(plan.market_bend))
	var trail := Areas.trail()
	assert_true(trail.size() <= 24, "The whole route fits the meadow shader.")
	assert_almost_eq(trail[0].x, -float(plan.lane_half_width), 0.01)
	assert_almost_eq(trail[0].y, float(plan.market_start) + float(plan.market_bend)*pow(trail[0].x/west,2), 0.01)
	assert_gt(trail.find(wing), 0)
	assert_gt(trail.find(Areas.threshold), trail.find(wing))
	assert_true(Areas.bounds.has_point(trail[-1]))
	# Even a rectangular envelope around the curved district must be safe.
	var separation := Vector2(maxf(west - Areas.bounds.end.x, 0.0), maxf(float(plan.market_start) - Areas.bounds.end.y, 0.0))
	assert_true(separation.length() >= 40.0)
	assert_true(west - Areas.threshold.x >= 40.0)
	assert_true(west - Areas.point(Areas.whisperwood.entrance).x >= 40.0)
	var farthest := Areas.threshold + Areas.outward * float(Herd.W.entrance_leash)
	assert_true(west - maxf(Areas.threshold.x, farthest.x) - float(Areas.woods.entrance_half_width) >= 40.0)
	var half := Herd.Ground.HALF_SIZE
	assert_true(Rect2(-half, -half, 2*half, 2*half).encloses(Areas.bounds))
	var sites := 0
	for zone: Dictionary in Data.rules.zones:
		if zone.get("area", "") == Areas.WHISPERWOOD:
			sites += 1
			assert_true(Areas.bounds.grow(-float(zone.radius)).has_point(Areas.point(zone.center)), zone.id)
	assert_eq(sites, 4)


func test_market_trail_has_room_for_two_walkers_on_the_bank() -> void:
	# Sample both shoulders and the middle of the trail on the same terrain
	# triangles as Ground.height_at. A steep lip used to clip one shoulder.
	var path := Areas.trail()
	var grid := Herd.Ground.GRID
	var steepest := 0.0
	for i in range(1, path.size()):
		var span := path[i] - path[i-1]
		var side := span.orthogonal().normalized() * float(Areas.woods.path_width)
		var steps := ceili(span.length() * 4.0)
		for step in range(steps + 1):
			var middle := path[i-1] + span * (float(step) / steps)
			for lane in range(-2, 3):
				var p := middle + side * (lane * 0.5)
				var cell := (p / grid).floor() * grid
				var offset := p - cell
				var corner := cell if offset.x + offset.y <= grid else cell + Vector2.ONE * grid
				var h := Herd.Ground.vertex_height(corner.x, corner.y)
				var dx := Herd.Ground.vertex_height(cell.x + grid, cell.y) - h
				var dz := Herd.Ground.vertex_height(cell.x, cell.y + grid) - h
				steepest = maxf(steepest, Vector2(dx, dz).length() / grid)
	assert_lt(rad_to_deg(atan(steepest)), 40.0, "Both shoulders clear the steep bank.")


func test_resident_drops_target_and_walks_back_when_player_clears_the_entrance_leash() -> void:
	var game := TestNet.new()
	game._world = Store.new()
	game.gathering = game._world.gathering
	var herd := Herd.new()
	autofree(herd)
	herd.net = game
	herd.world = game._world
	var home := herd._ground(_gate_offset(-3))
	var foe := herd._new_brain("gate-0","thornling","gate",home)
	foe.position = herd._ground(_gate_offset(5))
	foe.target = 2
	foe.health = 4
	foe.enter("chase",0)
	assert_true(herd.tokens.acquire(2,foe.id))
	assert_false(Areas.foe_range(_gate_offset(15),Herd.W.entrance_leash))
	herd._tick_resident(foe,0.05,{})
	assert_eq(foe.state,"return")
	assert_eq(foe.target,0)
	assert_false(herd.tokens.holders.has(2))
	assert_gt((foe.position-home).dot(_gate_offset(1)-_gate_offset(0)),0.0)
	for i in 120:
		if foe.state=="idle":
			break
		herd._now += 0.05
		herd._tick_resident(foe,0.05,{})
	assert_eq(foe.state,"idle")
	assert_eq(foe.health,30.0)
	assert_eq(foe.position,home)

func test_area_events_are_edge_triggered_and_empty_woods_reset_inhabitants() -> void:
	var path := "user://whisperwood-%d"%Time.get_ticks_usec()
	var game := TestNet.new()
	game._world = Store.new(path)
	assert_true(game._world.open_world())
	game.gathering = game._world.gathering
	assert_true(game.registry.load_layers())
	var herd := Herd.new()
	autofree(herd)
	herd.net = game
	herd.start(game._world,game.registry.critter_zones)
	var foe: Brain = herd.brains["whisperwood-gate-0"]
	foe.health = 11.0
	var body := Player.instantiate()
	add_child_autofree(body)
	body.stable_id = "local-1"
	game._bodies[1] = body
	game._motion[1] = {"position":Vector3.ZERO}
	body.position = _gate_offset(3)
	herd._track_woods()
	body.position = _gate_offset(-2)
	herd._track_woods()
	herd._now += float(Herd.W.empty_reset_seconds)+1.0
	herd._track_woods()
	assert_eq(foe.health,11.0,"An occupied wood keeps its encounter.")
	body.position = _gate_offset(3)
	herd._track_woods()
	herd._now += float(Herd.W.empty_reset_seconds)-0.1
	herd._track_woods()
	assert_eq(foe.health,11.0)
	herd._now += 0.2
	herd._track_woods()
	assert_eq(foe.health,30.0)
	assert_eq(foe.position,foe.home)
	var verbs := []
	for row in FileAccess.get_file_as_string(path.path_join("events.jsonl")).split("\n",false):
		var event: Dictionary = JSON.parse_string(row)
		if event.target==Areas.WHISPERWOOD:
			assert_eq(event.actor,"local-1")
			verbs.append(event.verb)
	assert_eq(verbs,["area_entered","area_left"])
	game._world.events.close()
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)

func test_whisperwood_company_keeps_base_health_and_empty_reset() -> void:
	var path := "user://company-%d"%Time.get_ticks_usec()
	var game := TestNet.new()
	game._world = Store.new(path)
	assert_true(game._world.open_world())
	game.gathering = game._world.gathering
	assert_true(game.registry.load_layers())
	var herd := Herd.new()
	autofree(herd)
	herd.net = game
	herd.start(game._world,game.registry.critter_zones)
	var base := herd.brains.size()
	herd._company(1)
	assert_eq(herd.brains.size(),base)
	herd._company(4)
	assert_eq(herd.brains.size(),base+5)
	herd._company(8)
	assert_eq(herd.brains.size(),base+8)
	var id := Herd.company_id("whisperwood-ridge",0)
	var foe: Brain = herd.brains[id]
	assert_eq(foe.health,30.0)
	foe.health = 0
	foe.enter("dead",0)
	foe.respawn_at = 240
	herd._now = 300
	herd._update_dead(foe)
	assert_eq(herd.brains[id].health,0.0)
	herd.capture()
	herd.start(game._world,game.registry.critter_zones)
	assert_eq(herd.brains[id].health,0.0)
	herd._track_woods()
	herd._now += float(Herd.W.empty_reset_seconds)+.1
	herd._track_woods()
	assert_eq(herd.brains.size(),base)
	game._world.events.close()
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)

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


func test_light_burst_requires_a_fresh_confirmed_health_change() -> void:
	var herd := Herd.new()
	autofree(herd)
	herd._root = Node3D.new()
	add_child_autofree(herd._root)
	var body := Brain.new("brush", "mossback", "", Vector3.ZERO)
	var emitted := []
	herd.sword_contact.connect(func(peer: int, target: Node3D, light: int):
		emitted.append([peer, target.get("critter_id"), light]))
	var row := herd._metadata(body)
	herd.receive_states(10, {body.id: row})
	row.striker = 21
	row.sword_light = 2
	herd.receive_states(20, {body.id: row})
	assert_true(emitted.is_empty(), "no health change")
	row.health -= 10.0
	herd.receive_states(30, {body.id: row})
	herd.receive_states(30, {body.id: row})
	assert_eq(emitted, [[21, "brush", 2]], "duplicate updates are silent")
	body.health = row.health - 10.0
	var snapshot := herd._metadata(body)
	assert_false(snapshot.has("sword_light"), "no impact in saved or late-join state")
	herd.receive_states(40, {body.id: snapshot})
	assert_eq(emitted.size(), 1, "an untagged hit stays unpainted")
	row.health = 0.0
	row.state = "dead"
	row.action = "Die"
	row.sword_light = 4
	herd.receive_states(50, {body.id: row})
	assert_eq(emitted, [[21, "brush", 2], [21, "brush", 4]], "a lethal finisher still lands")

func test_old_woods_load_with_smaller_caps_and_no_revived_foes() -> void:
	const Save = preload("res://world/critter_save.gd")
	var rows := {}
	for species in ["thornling","mossback","whisperwood_boar"]:
		rows[species] = Brain.new(species,species,"woods",Vector3.ZERO).saved()
	rows.thornling.health = 35
	rows.mossback.health = 140
	rows.whisperwood_boar.health = 100
	Save.fit_old_health(rows)
	assert_true(Save.valid(rows))
	assert_eq(rows.thornling.health,30.0)
	assert_eq(rows.mossback.health,90.0)
	assert_eq(rows.whisperwood_boar.health,46.0)
	rows.thornling.health = 0
	rows.thornling.respawn_at = 210
	rows.mossback.health = 2
	rows.whisperwood_boar.health = 101
	Save.fit_old_health(rows)
	assert_eq(rows.thornling.health,0)
	assert_eq(rows.mossback.health,2)
	assert_false(Save.valid(rows))

func test_a_clean_light_chain_clears_small_foes_and_two_clear_the_guardian() -> void:
	var rules := preload("res://world/sword_play.gd").rules()
	for species in ["thornling","whisperwood_boar","mossback"]:
		var foe := Brain.new("trial",species,"woods",Vector3.ZERO)
		var blows := 0
		for i in 8:
			if foe.health<=0:
				break
			var amount: float = rules.moves[rules.lights[i%4]].damage
			foe.hurt(amount,1,Vector3.RIGHT,false,i,tokens)
			blows += 1
		assert_eq(foe.health,0.0)
		assert_eq(blows,{"thornling":3,"whisperwood_boar":4,"mossback":8}[species])
