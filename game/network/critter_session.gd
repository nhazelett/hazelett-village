extends Node

signal sword_contact(peer: int, target: Node3D, light: int)
signal testing_notice(message: String, seconds: float)
signal foe_phase_changed(id: String, attack: String, phase: String, target: int, glow: String)

const Stump = preload("res://world/old_stump.gd")
var _stump_mode := ""
const Sword = preload("res://world/sword_play.gd")
const Data = preload("res://world/critter_data.gd")
const Brain = preload("res://world/critter_brain.gd")
const Tokens = preload("res://world/critter_tokens.gd")
const View = preload("res://world/critter_view.gd")
const Ground = preload("res://world/ground.gd")
const Valley = preload("res://world/valley.gd")
const Movement = preload("res://world/movement.gd")
const Morning = preload("res://world/evening/village_morning.gd")
const Build = preload("res://world/build_rules.gd")
const Areas = preload("res://world/world_areas.gd")
static var W: Dictionary = Data.rules.whisperwood
const SERVER := 1

var net
var world
var brains: Dictionary[String,Brain] = {}
var views: Dictionary[String,View] = {}
var tokens := Tokens.new()
var _zones := {}
var _plots: Array[Rect2] = []
var _test_hits := {}
var _test_cycle := {}
var _inside_woods := {}
var _empty_since := INF
var _last_count := 0
var _visited := {}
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
	_stump_mode = ""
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
	_test_cycle.clear()
	_inside_woods.clear()
	_visited.clear()
	_last_count = 0
	_empty_since = INF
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
			if not _authored_allowed(zone.species[index],zone):
				continue
			var id := "%s-%d" % [zone.id,index]
			var row: Dictionary = world.critters.get(id,{})
			if row.is_empty() or row.species!=zone.species[index] or not _authored_allowed(row.species,zone):
				_spawn_slot(id,zone,index)
			else:
				var home := Data.point(row.home)
				if _resident_zone(zone) and not Areas.inside(home):
					_spawn_slot(id,zone,index)
					continue
				var brain := _new_brain(id,row.species,zone.id,Data.point(row.at))
				brain.home = home
				brain.health = row.health
				brain.yaw = row.yaw
				brain.respawn_at = row.respawn_at
				if brain.health <= 0:
					brain.enter("dead",_now-_decay_seconds())
				elif _resident_zone(zone) and not Areas.inside(brain.position):
					brain.position = brain.home
				elif not _in_wilds(brain.position):
					_spawn_slot(id,zone,index)

	# Additional slots share the ordinary save format. Restore dead slots too,
	# so reconnecting midway cannot repopulate a finished encounter.
	for zone_id: String in Areas.woods.company:
		if not _zones.has(zone_id):
			continue
		for i in Areas.woods.company[zone_id].size():
			var id := company_id(zone_id,i)
			var row: Dictionary = world.critters.get(id,{})
			if row.is_empty() or row.species!=Areas.woods.company[zone_id][i]:
				continue
			var home := Data.point(row.home)
			if not Areas.inside(home):
				continue
			var at := Data.point(row.at)
			var extra := _new_brain(id,row.species,zone_id,at if Areas.inside(at) else home)
			extra.home = home
			extra.health = row.health
			extra.respawn_at = row.respawn_at
			extra.yaw = row.yaw
			if extra.health<=0:
				extra.enter("dead",_now-_decay_seconds())

	sync_stump()

func sync_stump() -> void:
	var town: Dictionary = world.evening.data.town
	var mode := Stump.mode(town,Preferences.testing_enabled())
	if mode==_stump_mode:
		return
	_stump_mode = mode
	if brains.has(Stump.ID):
		tokens.release(brains[Stump.ID].target,Stump.ID)
		brains.erase(Stump.ID)
		_sent_poses.erase(Stump.ID)
	if mode.is_empty():
		world.critters.erase(Stump.ID)
		return
	var at := _ground(Vector3(Stump.SITE.x,0,Stump.SITE.y))
	var boss := _new_brain(Stump.ID,Stump.KEY,mode,at) as Stump
	boss.yaw = 0.0
	var row: Dictionary = world.critters.get(Stump.ID,{})
	if row.get("zone")!=mode or row.get("species")!=Stump.KEY:
		return
	boss.health = row.health
	var feet := _ground(Data.point(row.at))
	if Brain.flat(feet-at).length()<=Stump.TERRITORY:
		boss.position = feet
		boss.yaw = row.yaw
	boss.party = clampi(int(row.get("party",0)),0,8)
	if boss.health<=0:
		boss.enter("dead",_now-_decay_seconds())

func preview_stump() -> void:
	if not world or net.state!=net.State.HOST or not Preferences.testing_enabled():
		return
	var town: Dictionary = world.evening.data.town
	if int(town.get("chapter",0))>=8:
		return
	town.stump_preview = not town.get("stump_preview",false)
	sync_stump()
	capture()
	world.events.append(net._bodies[SERVER].stable_id,"stump_preview",Stump.KEY,Data.coords(_player_center(SERVER)),{"enabled":town.stump_preview})
	world.save("stump preview")
	net._publish_evening()
	_publish()
	_send_testing_notice(SERVER,"Old Stump at the lantern shrine" if town.stump_preview else "Old Stump preview off")

func _stump_down(body: Brain,actor: String,where: Array) -> void:
	var preview := body.zone=="preview"
	var town: Dictionary = world.evening.data.town
	if not preview:
		town.stump_felled = true
	world.events.append(actor,"stump_preview_defeated" if preview else "boss_defeated",Stump.KEY,where,{"debug":preview,"party":body.party})
	capture()
	world.save("old stump")
	if not preview:
		net._publish_evening()

static func company_id(zone: String, index: int) -> String:
	return "%s-company-%d"%[zone,index]

func _company(count: int) -> void:
	# Only add reinforcements to untouched camps. A late arrival cannot
	# reactivate a camp after the family has already started a fight.
	if count<3:
		return
	for zone_id: String in Areas.woods.company:
		if not _zones.has(zone_id):
			continue
		var zone: Dictionary = _zones[zone_id]
		var center := Areas.point(zone.center)
		var untouched := true
		for j in zone.species.size():
			var body := brains.get("%s-%d"%[zone_id,j]) as Brain
			if not body or body.health<float(body.profile.health) or body.target!=0:
				untouched = false
				break
		if not untouched:
			continue
		var extra := 1
		if count>=6:
			extra = 3
		elif count>=4 and zone_id!="whisperwood-hollow":
			extra = 2
		for i in mini(Areas.woods.company[zone_id].size(),extra):
			var id := company_id(zone_id,i)
			if brains.has(id):
				continue
			for k in 16:
				var p := center+Vector2.from_angle(float(k)*2.4)*float(zone.radius)*.74
				var at := _ground(Vector3(p.x,0,p.y))
				if Areas.inside(at) and _valid_place(at) and _clear_of_critters(at,id):
					_new_brain(id,Areas.woods.company[zone_id][i],zone_id,at)
					break

func _new_brain(id: String, species: String, zone: String, at: Vector3) -> Brain:
	var body: Brain = Stump.new(id,species,zone,at) if species==Stump.KEY else Brain.new(id,species,zone,at)
	if body.profile.get("foe",false):
		body.report_attack = _report_foe_attack
		# Authored placement and reload can run before a combat session is bound,
		# so look the guard check up at swing time (else reloaded foes could never
		# be parried, blocked or dodged).
		body.guard = func(peer: int, brain) -> String:
			return net.combat.guard_result(peer,brain) if net != null and net.combat != null else ""
	body.until += _now
	body.last_tick = _now
	brains[id] = body
	_sent_revisions.erase(id)
	_sent_poses.erase(id)
	return body

func _spawn_slot(id: String, zone: Dictionary, index: int) -> void:
	var animal: String = zone.species[index]
	if not _authored_allowed(animal,zone):
		return
	var resident := _resident_zone(zone)
	var population := 0
	for other: Brain in brains.values():
		if not other.zone.is_empty() and _resident(other)==resident:
			population += 1
	var limit := int(W.population if resident else Data.rules.limits.population)
	if brains.has(id) or population < limit:
		var center := Vector3(zone.center[0],0,zone.center[1])
		for attempt in int(Data.rules.limits.spawn_attempts):
			var heading := Vector3.FORWARD.rotated(Vector3.UP,_rng.randf_range(-PI,PI))
			var point := _ground(center+heading*sqrt(_rng.randf())*float(zone.radius))
			if (Areas.inside(point) if resident else not Areas.inside(point)) and _valid_place(point) and _clear_of_critters(point,id):
				_new_brain(id,animal,zone.id,point)
				return
	_spawn_waits[id] = {"zone":zone,"index":index,"at":_now+float(Data.rules.limits.spawn_retry_seconds)}

static func _resident_zone(zone: Dictionary) -> bool:
	return zone.get("area","")==Areas.WHISPERWOOD

func _resident(body: Brain) -> bool:
	return _resident_zone(_zones.get(body.zone,{}))

static func _authored_allowed(species: String, zone: Dictionary) -> bool:
	var hostile := species=="whisperwood_boar" or bool(Data.rules.species[species].get("foe",false))
	return hostile == _resident_zone(zone)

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
	if not _in_wilds(point) or not Areas.clear_of_stones(point) or absf(point.x-Valley.channel(point.z)) < Valley.width(point.z):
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

func _advance_resident(at: Vector3, stride: Vector3, leash: float) -> Vector3:
	for angle: float in Data.rules.behavior.steer_angles:
		var next := _ground(at+stride.rotated(Vector3.UP,angle))
		var allowed := Areas.inside(next) or (leash>0.0 and Areas.foe_range(next,leash))
		if allowed and absf(next.y-at.y) <= float(Data.rules.limits.max_step) and _valid_place(next):
			return next
	return at

func _track_woods() -> void:
	var occupied := false
	var count := 0
	for peer: int in net._bodies:
		if not net._motion.has(peer):
			continue
		var at := _player_center(peer)
		var inside := Areas.inside(at)
		occupied = occupied or inside
		if inside:
			count += 1
		if inside and not _visited.has(peer) and Vector2(at.x,at.z).distance_to(Areas.point(Areas.woods.path[-1]))<7:
			_visited[peer] = true
			world.events.append(net._bodies[peer].stable_id,"shrine_reached",Areas.WHISPERWOOD,Data.coords(at),
				{"sector":net.registry.sector_at(at).get("number",1)})
		if _inside_woods.has(peer) and _inside_woods[peer]!=inside:
			var verb := "area_entered" if inside else "area_left"
			world.events.append(net._bodies[peer].stable_id,verb,Areas.WHISPERWOOD,Data.coords(at),
				{"sector":net.registry.sector_at(at).get("number",1)})
		_inside_woods[peer] = inside
	if occupied:
		if count!=_last_count:
			_company(count)
		_last_count = count
		_empty_since = INF
	elif not is_finite(_empty_since):
		_last_count = 0
		_empty_since = _now
	elif _now-_empty_since >= float(W.empty_reset_seconds):
		_visited.clear()
		_empty_since = _now
		for body: Brain in brains.values():
			if body.id.contains("-company-"):
				tokens.release(body.target,body.id)
				brains.erase(body.id)
				continue
			if body.id=="whisperwood-grove-0" and body.home.z>0 and body.health<=0:
				_spawn_slot(body.id,_zones[body.zone],0)
				continue
			if _resident(body) and (body.health < float(body.profile.health) or body.target != 0 or body.state=="return"):
				tokens.release(body.target,body.id)
				if body.health <= 0.0:
					# A corpse with faded materials needs a fresh view when it returns.
					_new_brain(body.id,body.species,body.zone,body.home)
				else:
					body.restore_at_home(_now)

func _tick_resident(body: Brain, delta: float, eligible: Dictionary) -> void:
	# A family member falling in the glade is not a retreat past the leash.
	# Lose the downed target without healing the whole camp on every fall.
	if body.target!=0 and net._bodies.has(body.target) and net.combat.is_down(body.target) and Areas.inside(body.position) and Areas.inside(_player_center(body.target)):
		body.suspend(tokens,_now)
	if body.target!=0 and (not eligible.has(body.target) or Brain.flat(body.position-body.home).length() > float(Brain.B.leash)):
		body.return_home(tokens,_now)
	if body.state=="return":
		var waypoint := body.home
		if not Areas.inside(body.position):
			var entry: Vector2 = Areas.threshold-Areas.outward*float(Brain.B.arrival_distance)
			waypoint = _ground(Vector3(entry.x,0.0,entry.y))
		body.walk_home(delta,_now,waypoint,_advance_resident.bind(float(W.entrance_leash)))
	else:
		var leash := float(W.entrance_leash) if body.target!=0 else 0.0
		body.tick(delta,_now,eligible,tokens,_advance_resident.bind(leash),net.apply_hit)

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
	if _stump_mode!="story" or int(world.evening.data.town.get("chapter",0))<8:
		sync_stump()
	_track_woods()
	var ticks: Dictionary = Data.rules.ticks
	for id: String in _spawn_waits.keys():
		var wait: Dictionary = _spawn_waits[id]
		if _now >= float(wait.at):
			_spawn_waits.erase(id)
			_spawn_slot(id,wait.zone,wait.index)
	var people := _player_positions()
	var wild_people: Variant = null
	var woods_people := {}
	var woods_inside := {}
	for peer: int in people:
		if Areas.inside(people[peer]):
			woods_inside[peer] = people[peer]
		if Areas.foe_range(people[peer],W.entrance_leash):
			woods_people[peer] = people[peer]
	var phase_changed := false
	for body: Brain in brains.values():
		if body.health <= 0:
			_update_dead(body)
			continue
		if _now < body.next_tick:
			continue
		var near := Brain.nearest(body.position,people,ticks.near_range)
		var foe: bool = body.profile.get("foe",false)
		var interval: float = ticks.far_seconds
		if near != 0:
			interval = Data.rules.foes.tick_seconds if foe else ticks.near_seconds
		body.next_tick = _now+interval
		var delta := minf(_now-body.last_tick,interval)
		body.last_tick = _now
		var phase := body.attack_phase
		if body is Stump:
			body.tick(delta,_now,woods_inside,tokens,_advance,net.apply_hit)
		elif _resident(body):
			if body.target!=0 or body.state=="return" or Brain.nearest(body.position,woods_inside,ticks.sleep_range)!=0:
				_tick_resident(body,delta,woods_people if body.target!=0 else woods_inside)
		elif near == 0 and Brain.nearest(body.position,people,ticks.sleep_range) == 0:
			body.suspend(tokens,_now)
		elif foe:
			if wild_people == null:
				wild_people = {}
				for peer: int in people:
					if _in_wilds(people[peer]):
						wild_people[peer] = people[peer]
			body.tick(delta,_now,wild_people,tokens,_advance,net.apply_hit)
		else:
			body.tick(delta,_now,people,tokens,_advance,net.apply_hit)
		phase_changed = phase_changed or phase != body.attack_phase
	# C4b: foes whose strike was parried reel back now (after their tick).
	for id: String in net.combat.take_parried():
		stagger_critter(id,Sword.number("parry_stagger",1.4),true)
	if phase_changed or _now >= _send_at:
		if _now >= _send_at:
			_send_at = _now+float(ticks.snapshot_seconds)
		_publish()

func _decay_seconds() -> float:
	var decay: Dictionary = Data.rules.death
	return decay.fall_seconds+decay.rest_seconds+decay.fade_seconds

func _visible(body: Brain) -> bool:
	return body.health > 0 or _now-body.since < _decay_seconds()

func _update_dead(body: Brain) -> void:
	if body is Stump or _visible(body):
		return
	if body.zone.is_empty():
		brains.erase(body.id)
	elif _resident(body):
		# Reset the whole wood together only after it has been vacant.
		return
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

func damage(id: String, amount: float, peer: int, kind: String, light := 0) -> bool:
	if not world or not brains.has(id) or not net._bodies.has(peer) or not net._motion.has(peer):
		return false
	var body := brains[id]
	if body.health <= 0 or net.combat.is_down(peer) or not is_finite(amount) or amount <= 0 or kind not in ["light","heavy"]:
		return false
	if body is Stump:
		body.count_party(_player_positions())
	body.hurt(amount,peer,_player_feet(peer),kind == "heavy",_now,tokens)
	var actor: String = net._bodies[peer].stable_id
	var location := Data.coords(body.position)
	var sector: int = net.registry.sector_at(body.position).get("number",1)
	var details := {"species":body.species,"kind":kind,"sector":sector}
	if light > 0:
		details.sword_light = light
	world.events.append(actor,"critter_hit",id,location,details)
	if body.health <= 0:
		var wait: Array = W.respawn_seconds if _resident(body) else Data.rules.death.respawn_seconds
		body.respawn_at = _now+_rng.randf_range(wait[0],wait[1])
		if body is Stump:
			_stump_down(body,actor,location)
			_publish()
			return true
		var loot_id := ""
		var loot: Array = net.registry.critter_loot_tables.get(body.species,Data.loot.get(body.species,[]))
		if not loot.is_empty():
			var candidate := "loot-"+Crypto.new().generate_random_bytes(12).hex_encode()
			if net.change_world_object(actor,candidate,
				{"op":"add","fields":{"kind":"critter_loot","pos":Data.coords(_loot_position(body)),"loot":loot}}):
				loot_id = candidate
		world.events.append(actor,"critter_killed",id,location,
			{"species":body.species,"sector":sector,"loot":loot_id})
		capture()
		world.save("critter killed")
	_publish(id, peer, light)
	return true

func parry_window(id: String) -> bool:
	return world != null and brains.has(id) and brains[id].parry_window(world.gathering.play_seconds)

func stagger_critter(id: String, seconds: float, parried := false) -> bool:
	if not world or not brains.has(id) or brains[id].health <= 0.0 or not is_finite(seconds) or seconds <= 0.0:
		return false
	_now = world.gathering.play_seconds
	if brains[id] is Stump and not parried:
		return false
	brains[id].stagger(seconds,_now,tokens)
	_publish()
	return true

func _report_foe_attack(body: Brain, outcomes: Dictionary, resolution: String) -> void:
	var targets := {}
	for peer: int in outcomes:
		if net._bodies.has(peer):
			targets[net._bodies[peer].stable_id] = outcomes[peer]
	var target := ""
	if net._bodies.has(body.target):
		target = net._bodies[body.target].stable_id
	var result := str(targets.get(target,"missed")) if resolution == "resolved" else resolution
	world.events.append(body.id,"foe_attack",target,Data.coords(body.position),{
		"attack":body.attack_id,"kind":body.attack.kind,"result":result,"targets":targets,
		"sector":net.registry.sector_at(body.position).get("number",1)})

func _loot_position(body: Brain) -> Vector3:
	var offset := Vector3.RIGHT.rotated(Vector3.UP,body.yaw)*float(Data.rules.death.loot_offset)
	for side in [1.0,-1.0]:
		var at := _ground(body.position+offset*float(side))
		if _valid_place(at):
			return at
	return body.position

func _metadata(body: Brain) -> Dictionary:
	var row := {"species":body.species,"at":body.position,"yaw":body.yaw,"state":body.state,"target":body.target,
		"age":_now-body.since,"health":body.health,"hurt_age":_now-body.last_hit,
		"stagger":maxf(0.0,body.stagger_until-body.last_hit) if is_finite(body.last_hit) else 0.0,
		"action":body.action,"serial":body.action_serial}
	if not body.attack_phase.is_empty():
		row.merge({"attack_id":body.attack_id,"phase":body.attack_phase,
			"phase_age":maxf(0.0,_now-body.phase_since),"phase_duration":body.phase_until-body.phase_since,
			"parry":body.attack.parry,"impact":body.attack.impact,"radius":body.attack.get("radius",0.0)})
	return row

func sync_peer(peer: int) -> void:
	var rows := {}
	for id: String in brains:
		if _visible(brains[id]):
			rows[id] = _metadata(brains[id])
	receive_states.rpc_id(peer,Time.get_ticks_msec(),rows)

func _publish(hit_id := "", attacker := 0, light := 0) -> void:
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
			# Tag only this confirmed health update. Snapshots for late joins
			# and restored worlds use plain metadata, without a stale flash.
			if light > 0 and id == hit_id:
				rows[id].striker = attacker
				rows[id].sword_light = light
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
			if views.has(id) and views[id].state=="dead" and row.health>0.0:
				_remove_view(id)
			if not views.has(id):
				var model := View.new()
				model.critter_id = id
				model.configure(row.species)
				_root.add_child(model)
				views[id] = model
			var model := views[id]
			var previous := model.attack_phase
			var lost_health := model.health > float(row.health)
			model.update_state(stamp,row)
			if lost_health and row.has("sword_light"):
				sword_contact.emit(int(row.striker), model, int(row.sword_light))
			if model.attack_phase != previous and not model.attack_phase.is_empty():
				foe_phase_changed.emit(id,model.attack_id,model.attack_phase,model.target,model.telegraph_kind)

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
	_inside_woods.erase(peer)
	_visited.erase(peer)
	_test_hits.erase(peer)
	_test_cycle.erase(peer)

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
		_spawn_testing(peer,at,test)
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

func _debug_count() -> int:
	var count := 0
	for body: Brain in brains.values():
		if body.zone.is_empty():
			count += 1
	return count

func _spawn_testing(peer: int, at: Vector3, test: Dictionary) -> void:
	var index: int = _test_cycle.get(peer,0)
	var choice: Dictionary = test.cycle[index]
	var count := int(test.foe_group_size) if choice.species=="thornling" else 1
	if _debug_count()+count > int(test.extra_capacity):
		_send_testing_notice(peer,"Finish the current practice encounters before spawning more.")
		return
	var yaw: float = net._bodies[peer].rotation.y if peer == SERVER else net._motion[peer].yaw
	var forward := Vector3.FORWARD.rotated(Vector3.UP,yaw)
	var right := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var ahead := at+forward*float(test.boar_distance)
	for offset: Array in test.search_offsets:
		var center := ahead+right*float(offset[0])+forward*float(offset[1])
		var positions: Array[Vector3] = []
		for member in count:
			var spread := Vector3.ZERO
			if count > 1:
				spread = right.rotated(Vector3.UP,TAU*member/count)*float(test.foe_group_spacing)
			var point := _ground(center+spread)
			if not _valid_place(point) or not _clear_of_critters(point,""):
				break
			positions.append(point)
		if positions.size() != count:
			continue
		for point in positions:
			var id := "test-"+Crypto.new().generate_random_bytes(8).hex_encode()
			_new_brain(id,choice.species,"",point)
			world.events.append(net._bodies[peer].stable_id,"critter_spawned",id,Data.coords(point),
				{"species":choice.species,"testing":true,"sector":net.registry.sector_at(point).get("number",1)})
		_test_cycle[peer] = (index+1)%test.cycle.size()
		_publish()
		_send_testing_notice(peer,"Spawned "+str(choice.label))
		return
	_send_testing_notice(peer,"Find a clear spot in the wilds beyond the homesteads.")

func _send_testing_notice(peer: int, message: String) -> void:
	if peer == SERVER:
		receive_testing_notice(message)
	else:
		receive_testing_notice.rpc_id(peer,message)

@rpc("authority","call_remote","reliable")
func receive_testing_notice(message: String) -> void:
	testing_notice.emit(message,float(Data.rules.testing.notice_seconds))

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
