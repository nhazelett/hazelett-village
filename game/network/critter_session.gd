extends Node

const Data = preload("res://world/critter_data.gd")
const Brain = preload("res://world/critter_brain.gd")
const Tokens = preload("res://world/critter_tokens.gd")
const View = preload("res://world/critter_view.gd")
const Ground = preload("res://world/ground.gd")
const Valley = preload("res://world/valley.gd")
const Movement = preload("res://world/movement.gd")
const Morning = preload("res://world/evening/village_morning.gd")
const Build = preload("res://world/build_rules.gd")
const SERVER := 1

var net
var world
var brains: Dictionary[String,Brain] = {}
var views: Dictionary[String,View] = {}
var tokens := Tokens.new()
var _zones := {}
var _plots: Array[Rect2] = []
var _test_hits := {}
var _root: Node3D
var _sent_revisions := {}
var _sent_poses := {}
var _spawn_waits := {}
var _send_at := 0.0
var _now := 0.0
var _rng := RandomNumberGenerator.new()


func bind_map(players: Node3D) -> void:
	if is_instance_valid(_root):
		_root.queue_free()
	_root = Node3D.new()
	_root.name = "WildCritters"
	players.get_parent().add_child(_root)

func reset() -> void:
	world = null
	_now = 0.0
	_send_at = 0.0
	_zones.clear()
	_plots.clear()
	brains.clear()
	tokens.holders.clear()
	_sent_revisions.clear()
	_sent_poses.clear()
	_spawn_waits.clear()
	_test_hits.clear()
	for id: String in views.keys():
		_remove_view(id)

func start(save, zones: Array) -> void:
	reset()
	world = save
	_rng.seed = hash(world.created_at)
	_now = world.gathering.play_seconds
	for ring: Dictionary in Morning.catalog.bounds:
		for index in int(ring.count):
			var center := (Vector2.RIGHT.rotated(TAU*index/float(ring.count))*float(ring.radius)).round()
			var size := Vector2.ONE*float(ring.side)
			_plots.append(Rect2(center-size/2.0,size).grow(Data.rules.limits.plot_margin))
	for zone: Dictionary in zones:
		_zones[zone.id] = zone
		for index in zone.species.size():
			if brains.size() >= int(Data.rules.limits.population):
				break
			var id := "%s-%d" % [zone.id,index]
			var row: Dictionary = world.critters.get(id,{})
			if row.is_empty():
				_spawn_slot(id,zone,index)
			else:
				var brain := _new_brain(id,row.species,zone.id,Data.point(row.at))
				brain.home = Data.point(row.home)
				brain.health = row.health
				brain.yaw = row.yaw
				brain.respawn_at = row.respawn_at
				if brain.health <= 0:
					brain.enter("dead",_now-_decay_seconds())
				elif not _in_wilds(brain.position):
					_spawn_slot(id,zone,index)

func _new_brain(id: String, species: String, zone: String, at: Vector3) -> Brain:
	var body := Brain.new(id,species,zone,at)
	body.until += _now
	body.last_tick = _now
	brains[id] = body
	_sent_revisions.erase(id)
	_sent_poses.erase(id)
	return body

func _spawn_slot(id: String, zone: Dictionary, index: int) -> void:
	if brains.has(id) or brains.size() < int(Data.rules.limits.population):
		var center := Vector3(zone.center[0],0,zone.center[1])
		for attempt in int(Data.rules.limits.spawn_attempts):
			var heading := Vector3.FORWARD.rotated(Vector3.UP,_rng.randf_range(-PI,PI))
			var point := _ground(center+heading*sqrt(_rng.randf())*float(zone.radius))
			if _valid_place(point) and _clear_of_critters(point,id):
				_new_brain(id,zone.species[index],zone.id,point)
				return
	_spawn_waits[id] = {"zone":zone,"index":index,"at":_now+float(Data.rules.limits.spawn_retry_seconds)}

static func _ground(point: Vector3) -> Vector3:
	return Vector3(point.x,Ground.height_at(point.x,point.z),point.z)

func _in_wilds(point: Vector3) -> bool:
	var limits: Dictionary = Data.rules.limits
	var flat := Vector2(point.x,point.z)
	if not flat.is_finite() or flat.length() < float(limits.village_radius) or (
		maxf(absf(flat.x),absf(flat.y)) > Ground.HALF_SIZE-float(limits.rim_margin)):
		return false
	for plot in _plots:
		if plot.has_point(flat):
			return false
	if world:
		for claim: Dictionary in world.evening.data.town.claims.values():
			if Morning.rect(claim.rect).grow(limits.plot_margin).has_point(flat):
				return false
	return true

func _valid_place(point: Vector3) -> bool:
	if not _in_wilds(point) or absf(point.x-Valley.channel(point.z)) < Valley.width(point.z):
		return false
	var clearance: float = Data.rules.limits.obstacle_clearance
	for id: String in net.registry.nearby(point):
		var record: Dictionary = net.registry.objects[id]
		if record.kind == "building" and Build.touches_player(record,point+Vector3.UP*Movement.HALF_HEIGHT):
			return false
		if record.kind in ["pine","boulder","crate"] and not net.gathering.sites.get(id,{}).has("regrow_at"):
			var distance := Brain.flat(point-Data.point(record.pos)).length()
			if distance < clearance*float(record.scale):
				return false
	return true

func _clear_of_critters(at: Vector3, except: String) -> bool:
	for body: Brain in brains.values():
		if body.id != except and body.health > 0 and body.position.distance_to(at) < float(Data.rules.limits.spawn_separation):
			return false
	return true

func _advance(at: Vector3, stride: Vector3) -> Vector3:
	for angle: float in Data.rules.behavior.steer_angles:
		var next := _ground(at+stride.rotated(Vector3.UP,angle))
		if absf(next.y-at.y) <= float(Data.rules.limits.max_step) and _valid_place(next):
			return next
	return at

func _player_positions() -> Dictionary:
	var available := {}
	for peer: int in net._bodies:
		if net._motion.has(peer) and not net.combat.is_down(peer):
			available[peer] = _player_feet(peer)
	return available

func _player_center(peer: int) -> Vector3:
	return net._bodies[peer].position if peer == SERVER else net._motion[peer].position

func _player_feet(peer: int) -> Vector3:
	return _player_center(peer)-Vector3.UP*Movement.HALF_HEIGHT

func _physics_process(_delta: float) -> void:
	if not world or net.state != net.State.HOST:
		return
	_now = world.gathering.play_seconds
	var ticks: Dictionary = Data.rules.ticks
	for id: String in _spawn_waits.keys():
		var wait: Dictionary = _spawn_waits[id]
		if _now >= float(wait.at):
			_spawn_waits.erase(id)
			_spawn_slot(id,wait.zone,wait.index)
	var people := _player_positions()
	for body: Brain in brains.values():
		if body.health <= 0:
			_update_dead(body)
			continue
		if _now < body.next_tick:
			continue
		var near := Brain.nearest(body.position,people,ticks.near_range)
		var interval: float = ticks.near_seconds if near != 0 else ticks.far_seconds
		body.next_tick = _now+interval
		var delta := minf(_now-body.last_tick,interval)
		body.last_tick = _now
		if near == 0 and Brain.nearest(body.position,people,ticks.sleep_range) == 0:
			body.suspend(tokens,_now)
		else:
			body.tick(delta,_now,people,tokens,_advance,net.apply_hit)
	if _now >= _send_at:
		_send_at = _now+float(ticks.snapshot_seconds)
		_publish()

func _decay_seconds() -> float:
	var decay: Dictionary = Data.rules.death
	return decay.fall_seconds+decay.rest_seconds+decay.fade_seconds

func _visible(body: Brain) -> bool:
	return body.health > 0 or _now-body.since < _decay_seconds()

func _update_dead(body: Brain) -> void:
	if _visible(body):
		return
	if body.zone.is_empty():
		brains.erase(body.id)
	elif _now >= body.respawn_at:
		var zone: Dictionary = _zones[body.zone]
		if not _spawn_waits.has(body.id):
			_spawn_slot(body.id,zone,int(body.id.get_slice("-",body.id.get_slice_count("-")-1)))

func capture() -> void:
	if not world:
		return
	var layer := {}
	for body: Brain in brains.values():
		if not body.zone.is_empty():
			layer[body.id] = body.saved()
	world.critters = layer

func damage(id: String, amount: float, peer: int, kind: String) -> bool:
	if not world or not brains.has(id) or not net._bodies.has(peer) or not net._motion.has(peer):
		return false
	var body := brains[id]
	if body.health <= 0 or net.combat.is_down(peer) or not is_finite(amount) or amount <= 0 or kind not in ["light","heavy"]:
		return false
	body.hurt(amount,peer,_player_feet(peer),kind == "heavy",_now,tokens)
	var actor: String = net._bodies[peer].stable_id
	var location := Data.coords(body.position)
	var sector: int = net.registry.sector_at(body.position).get("number",1)
	world.events.append(actor,"critter_hit",id,location,{"species":body.species,"kind":kind,"sector":sector})
	if body.health <= 0:
		var wait: Array = Data.rules.death.respawn_seconds
		body.respawn_at = _now+_rng.randf_range(wait[0],wait[1])
		var loot_id := "loot-"+Crypto.new().generate_random_bytes(12).hex_encode()
		var loot: Array = net.registry.critter_loot_tables.get(body.species,Data.loot[body.species])
		var placed: bool = net.change_world_object(actor,loot_id,
			{"op":"add","fields":{"kind":"critter_loot","pos":Data.coords(_loot_position(body)),"loot":loot}})
		world.events.append(actor,"critter_killed",id,location,
			{"species":body.species,"sector":sector,"loot":loot_id if placed else ""})
		capture()
		world.save("critter killed")
	_publish()
	return true

func _loot_position(body: Brain) -> Vector3:
	var offset := Vector3.RIGHT.rotated(Vector3.UP,body.yaw)*float(Data.rules.death.loot_offset)
	for side in [1.0,-1.0]:
		var at := _ground(body.position+offset*float(side))
		if _valid_place(at):
			return at
	return body.position

func _metadata(body: Brain) -> Dictionary:
	return {"species":body.species,"at":body.position,"yaw":body.yaw,"state":body.state,"target":body.target,
		"age":_now-body.since,"health":body.health,"hurt_age":_now-body.last_hit,
		"stagger":maxf(0.0,body.stagger_until-body.last_hit) if is_finite(body.last_hit) else 0.0,
		"action":body.action,"serial":body.action_serial}

func sync_peer(peer: int) -> void:
	var rows := {}
	for id: String in brains:
		if _visible(brains[id]):
			rows[id] = _metadata(brains[id])
	receive_states.rpc_id(peer,Time.get_ticks_msec(),rows)

func _publish() -> void:
	var rows := {}
	var poses := {}
	for id: String in _sent_revisions.keys():
		if not brains.has(id) or not _visible(brains[id]):
			rows[id] = {}
			_sent_revisions.erase(id)
			_sent_poses.erase(id)
	for id: String in brains:
		var body := brains[id]
		if not _visible(body):
			continue
		if _sent_revisions.get(id,-1) != body.revision:
			rows[id] = _metadata(body)
			_sent_revisions[id] = body.revision
		var p := body.position
		var pose := Vector4(p.x,p.y,p.z,body.yaw)
		if _sent_poses.get(id) != pose:
			poses[id] = pose
			_sent_poses[id] = pose
	var stamp := Time.get_ticks_msec()
	if not rows.is_empty():
		receive_states(stamp,rows)
		for peer: int in net._links:
			receive_states.rpc_id(peer,stamp,rows)
	if not poses.is_empty():
		receive_poses(stamp,poses)
		for peer: int in net._links:
			receive_poses.rpc_id(peer,stamp,poses)

@rpc("authority","call_remote","reliable")
func receive_states(stamp: int, rows: Dictionary) -> void:
	for id: String in rows:
		var row: Dictionary = rows[id]
		if row.is_empty():
			_remove_view(id)
		elif is_instance_valid(_root):
			if not views.has(id):
				var model := View.new()
				model.critter_id = id
				model.configure(row.species)
				_root.add_child(model)
				views[id] = model
			views[id].update_state(stamp,row)

@rpc("authority","call_remote","unreliable_ordered",2)
func receive_poses(stamp: int, poses: Dictionary) -> void:
	for id: String in poses:
		if views.has(id):
			var p: Vector4 = poses[id]
			views[id].sample_pose(stamp,Vector3(p.x,p.y,p.z),p.w)

func _remove_view(id: String) -> void:
	if not views.has(id):
		return
	var model := views[id]
	views.erase(id)
	if is_instance_valid(model):
		model.get_parent().remove_child(model)
		model.queue_free()

func clear_peer(peer: int) -> void:
	_test_hits.erase(peer)

func debug_action(spawn: bool) -> void:
	if not Preferences.testing_enabled():
		return
	if world:
		_debug(SERVER,spawn)
	elif net.state == net.State.CLIENT:
		request_debug.rpc_id(SERVER,spawn)

@rpc("any_peer","call_remote","reliable")
func request_debug(spawn: bool) -> void:
	if world:
		_debug(multiplayer.get_remote_sender_id(),spawn)

func _debug(peer: int, spawn: bool) -> void:
	if not Preferences.testing_enabled() or not net._motion.has(peer) or not net._bodies.has(peer) or net.combat.is_down(peer):
		return
	var test: Dictionary = Data.rules.testing
	var at := _player_feet(peer)
	if spawn:
		var yaw: float = net._bodies[peer].rotation.y if peer == SERVER else net._motion[peer].yaw
		var point := _ground(at+Vector3.FORWARD.rotated(Vector3.UP,yaw)*float(test.boar_distance))
		if brains.size() < int(Data.rules.limits.population) and _valid_place(point) and _clear_of_critters(point,""):
			var id := "test-"+Crypto.new().generate_random_bytes(8).hex_encode()
			_new_brain(id,"boar","",point)
			world.events.append(net._bodies[peer].stable_id,"critter_spawned",id,Data.coords(point),
				{"species":"boar","testing":true,"sector":net.registry.sector_at(point).get("number",1)})
		return
	var closest: Brain
	var range_m: float = test.reach
	for model: Brain in brains.values():
		var distance := at.distance_to(model.position)
		if model.health > 0 and distance <= range_m:
			closest = model
			range_m = distance
	if closest:
		var presses := int(_test_hits.get(peer,0))+1
		_test_hits[peer] = presses
		damage(closest.id,test.damage,peer,"heavy" if presses%int(test.heavy_every) == 0 else "light")

func nearby_loot(center: Vector3) -> String:
	if not net.registry:
		return ""
	var chosen := ""
	var reach: float = Data.rules.loot_reach
	for id: String in net.registry.nearby(center):
		var row: Dictionary = net.registry.objects[id]
		if row.kind == "critter_loot":
			var distance := center.distance_to(Data.point(row.pos))
			if distance <= reach:
				chosen = id
				reach = distance
	return chosen

func take_nearby(body) -> bool:
	var id := nearby_loot(body.position)
	if id.is_empty():
		return false
	if world:
		_take(SERVER,id)
	elif net.state == net.State.CLIENT:
		request_take.rpc_id(SERVER,id)
	return true

@rpc("any_peer","call_remote","reliable")
func request_take(id: String) -> void:
	if world:
		_take(multiplayer.get_remote_sender_id(),id)

func _take(peer: int, id: String) -> void:
	if not net._motion.has(peer) or not net._bodies.has(peer) or net.combat.is_down(peer):
		return
	var row: Dictionary = net.registry.objects.get(id,{})
	if row.get("kind") != "critter_loot" or _player_center(peer).distance_to(Data.point(row.pos)) > float(Data.rules.loot_reach):
		return
	var actor: String = net._bodies[peer].stable_id
	if net.change_world_object(actor,id,{"op":"remove"}):
		for item: Dictionary in row.loot:
			net.combat.add_collected(peer,item)
		world.events.append(actor,"critter_loot_collected",id,row.pos,{"sector":row.sector,"items":row.loot})
		capture()
		world.save("critter loot")
