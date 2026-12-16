extends Node
## The server owns the simulation. Only the local stamina display and dodge start are predicted.
signal vitals_changed(peer: int)
signal stamina_denied
signal satchels_changed
## Someone grabbed a red box. finder = their player name, mine = it was this player.
signal red_box_found(finder: String, mine: bool)
## C4b: a foe strike was dodged/parried/blocked by the local player.
signal guard_event(kind: String)

const Vitals = preload("res://world/vitals.gd")
const Saved = preload("res://world/combat_world.gd")
const Feel = preload("res://world/feel.gd")
const Movement = preload("res://world/movement.gd")
const Meshy = preload("res://art/meshy/meshy_model.gd")
const BAG = preload("res://art/meshy/decor/potato_sack.glb")
const RedBox = preload("res://world/red_box.gd")
const Sword = preload("res://world/sword_play.gd")
const SERVER := 1

var net
var world: Saved
var states := {}
var revisions := {}
const Stones = preload("res://world/waystones.gd")
var lit := {}
var locations := {}
var selected := 0
var stone_root: Node3D
var bags := {}
var _bag_root: Node3D
var red_boxes := {}
var _red_root: Node3D
var _clock := 0.0
var _dodges := {}
var _arrival_until := {}
var _stagger_until := {}
var _holds := {}
var _next_hit_log := {}
var _test_hits := {}
var _pending := {}
var _seq := 0
var _predicted_dodge := 0
var _local_hold := ""
var _local_target := 0
var hold_elapsed := 0.0
var _guards := {} # C4b: peer -> {"block": bool, "parry_until": seconds}
var _parried: Array[String] = []
var _next_strike := {}
var _strike_serial := {}
var _held_move := ""
var _refresh_move_at := 0

func reset() -> void:
	world = null
	selected = 0
	lit = {}
	locations = {}
	if is_instance_valid(stone_root):
		stone_root.queue_free()
		stone_root = null
	states.clear()
	revisions.clear()
	_dodges.clear()
	_arrival_until.clear()
	_stagger_until.clear()
	_holds.clear()
	_next_hit_log.clear()
	_test_hits.clear()
	_pending.clear()
	_predicted_dodge = 0
	_seq = 0
	_local_hold = ""
	_local_target = 0
	hold_elapsed = 0.0
	_guards.clear()
	_parried.clear()
	_next_strike.clear()
	_strike_serial.clear()
	_held_move = ""
	_refresh_move_at = 0
	_clock = 0.0
	_draw_bags({})
	if is_instance_valid(_red_root):
		for node: Node in _red_root.get_children():
			node.queue_free()
	red_boxes = {}

func start(host_world: Saved) -> void:
	reset()
	world = host_world
	receive_stones(world.lit)
	_draw_bags(world.visible_bags())
	_draw_red_boxes(world.visible_red_boxes())

func bind_map(players: Node3D) -> void:
	if is_instance_valid(_bag_root):
		_bag_root.queue_free()
	_bag_root = Node3D.new()
	_bag_root.name = "DefeatSatchels"
	players.get_parent().add_child(_bag_root)
	var visible := bags
	bags = {}
	_draw_bags(visible)
	receive_stones(lit)
	if is_instance_valid(_red_root):
		_red_root.queue_free()
	_red_root = Node3D.new()
	_red_root.name = "RedBoxes"
	players.get_parent().add_child(_red_root)
	var boxes := red_boxes
	red_boxes = {}
	_draw_red_boxes(boxes)

func attach_player(body) -> void:
	var id: int = body.peer_id
	if world:
		var vitals := Vitals.new()
		vitals.restore(world.players.get(body.stable_id,{}))
		if not vitals.respawn_at.is_finite():
			vitals.respawn_at = Movement.spawn_position(body.slot)
		states[id] = vitals
		revisions[id] = 0
	else:
		get_vitals(id)
	var target: Vitals = states[id]
	body.apply_combat_state(target,revisions.get(id,0),"",[],true)

func remove_player(peer: int) -> void:
	states.erase(peer)
	revisions.erase(peer)
	_dodges.erase(peer)
	_arrival_until.erase(peer)
	_stagger_until.erase(peer)
	_holds.erase(peer)
	_next_hit_log.erase(peer)
	_test_hits.erase(peer)

func capture(body) -> void:
	if world and states.has(body.peer_id):
		world.players[body.stable_id] = get_vitals(body.peer_id).snapshot()

func get_vitals(peer: int) -> Vitals:
	if not states.has(peer):
		states[peer] = Vitals.new()
	return states[peer]

func is_down(peer: int) -> bool:
	return states.has(peer) and get_vitals(peer).is_down()

func local_vitals() -> Vitals:
	return get_vitals(net._local_peer)

func _physics_process(delta: float) -> void:
	if world:
		_clock += delta
		for peer: int in states:
			var vitals: Vitals = states[peer]
			vitals.tick(delta)
			if vitals.health < Vitals.maximum_health() and not vitals.is_down() and net._bodies.has(peer):
				_recover_quietly(peer,vitals,delta)
		for peer: int in _holds.keys():
			_advance_hold(peer)
	elif net.state == net.State.CLIENT:
		local_vitals().tick(delta)

# Only the host awards health. Reuse the reliable vitals snapshot once
# per pulse; clients continue predicting stamina only.
func _recover_quietly(peer: int, vitals: Vitals, delta: float) -> void:
	for foe in net.critters.brains.values():
		if foe.health>0 and foe.target==peer:
			vitals.interrupt_rest()
			return
	var starting := not vitals.regenerating
	if not vitals.rest(delta):
		return
	var body = net._bodies[peer]
	if starting or not vitals.regenerating:
		_log(body.stable_id,"health_recovered" if not vitals.regenerating else "health_recovering",
			"rest",_position(peer),{"health":vitals.health})
	capture(body)
	_publish(peer)

func _snapshot(peer: int) -> Dictionary:
	var row := get_vitals(peer).snapshot()
	row.revision = revisions.get(peer,0)
	return row

func sync_peer(peer: int) -> void:
	var rows := {}
	for id: int in states:
		rows[id] = _snapshot(id)
	receive_session.rpc_id(peer,rows,world.visible_bags())
	receive_stones.rpc_id(peer,world.lit)
	receive_red_boxes.rpc_id(peer,world.visible_red_boxes(),"")

@rpc("authority","call_remote","reliable")
func receive_session(rows: Dictionary, satchels: Dictionary) -> void:
	for id: int in rows:
		receive_vitals(id,rows[id],"",[],-1,false)
	_draw_bags(satchels)

func _publish(peer: int, action := "", placement := [], ack := -1, denied := false, broadcast := true) -> void:
	var row := _snapshot(peer)
	_render(peer,action,placement)
	if net._local_peer == peer and denied:
		stamina_denied.emit()
	for guest: int in net._links:
		if broadcast or guest == peer:
			receive_vitals.rpc_id(guest,peer,row,action,placement,ack if peer==guest else -1,denied and peer==guest)

func _render(peer: int, action: String, placement: Array) -> void:
	if net._bodies.has(peer):
		net._bodies[peer].apply_combat_state(get_vitals(peer),revisions.get(peer,0),action,placement)
	vitals_changed.emit(peer)

@rpc("authority","call_remote","reliable")
func receive_vitals(peer: int, row: Dictionary, action: String, placement: Array, ack: int, denied: bool) -> void:
	var vitals := get_vitals(peer)
	vitals.restore(row)
	revisions[peer] = int(row.revision)
	if peer == net._local_peer:
		for ticket: int in _pending.keys():
			if ticket <= ack or vitals.is_down():
				_pending.erase(ticket)
		for key: String in _pending.values():
			vitals.spend(key)
		if denied:
			stamina_denied.emit()
			if ack == _predicted_dodge and net._bodies.has(peer):
				net._bodies[peer].cancel_dodge()
	_render(peer,action,placement)

## A reliable acknowledgement replaces the authoritative balance, then replays
## unacknowledged local spends so a quick second input can stay responsive.
func predict(action: String) -> int:
	if not local_vitals().spend(action):
		stamina_denied.emit()
		return -1
	_seq += 1
	_pending[_seq] = action
	return _seq

func can_spend(peer: int, action: String) -> bool:
	return world != null and states.has(peer) and get_vitals(peer).can_spend(action)

func spend(peer: int, action: String, ack := -1) -> bool:
	if not world or not states.has(peer):
		return false
	var allowed := get_vitals(peer).spend(action)
	_publish(peer,"",[],ack,not allowed,false)
	return allowed

func gather_result(peer: int, ack: int, accepted: bool, insufficient := false) -> void:
	if accepted:
		spend(peer,"gather",ack)
	elif ack >= 0 or insufficient:
		_publish(peer,"",[],ack,insufficient,false)

func begin_dodge(body, heading: Vector3, roll: bool) -> bool:
	if net.state == net.State.HOST:
		return _allow_dodge(body.peer_id,roll,-1)
	if net.state != net.State.CLIENT:
		return false
	var ticket := predict("roll" if roll else "sidestep")
	if ticket < 0:
		return false
	_predicted_dodge = ticket
	request_dodge.rpc_id(SERVER,heading,roll,ticket)
	return true

@rpc("any_peer","call_remote","reliable")
func request_dodge(heading: Vector3, roll: bool, ticket: int) -> void:
	if not world:
		return
	var peer := multiplayer.get_remote_sender_id()
	if not states.has(peer) or not net._bodies.has(peer):
		return
	if not heading.is_finite() or not is_zero_approx(heading.y):
		_publish(peer,"",[],ticket,true,false)
		return
	if _allow_dodge(peer,roll,ticket):
		var clip := "roll" if roll else "sidestep"
		for guest: int in net._links:
			if guest != peer:
				show_dodge.rpc_id(guest,peer,clip)
		net._bodies[peer].show_dodge(clip)

func _allow_dodge(peer: int, roll: bool, ticket: int) -> bool:
	var action := "roll" if roll else "sidestep"
	if is_staggered(peer) or float(_dodges.get(peer,{}).get("ready",0.0)) > _clock:
		_publish(peer,"",[],ticket,true,false)
		return false
	if not spend(peer,action,ticket):
		return false
	var duration := float(Feel.get_value(action,"seconds"))
	_dodges[peer] = {"safe":_clock+float(Feel.get_value(action,"safe_seconds")),
		"ready":_clock+duration+float(Feel.get_value(action,"cooldown"))}
	if peer == net._local_peer:
		for guest: int in net._links:
			show_dodge.rpc_id(guest,peer,action)
	return true

@rpc("authority","call_remote","reliable")
func show_dodge(peer: int, action: String) -> void:
	if net._bodies.has(peer) and not is_down(peer):
		net._bodies[peer].show_dodge(action)

func dodge_safe(peer: int) -> bool:
	return float(_dodges.get(peer,{}).get("safe",0.0)) > _clock

func is_staggered(peer: int) -> bool:
	return float(_stagger_until.get(peer,0.0)) > _clock

func apply_hit(peer: int, amount: float, source: String, kind: String) -> bool:
	if not world or not net._bodies.has(peer) or kind not in ["light","heavy"]:
		return false
	var body = net._bodies[peer]
	var vitals := get_vitals(peer)
	var protected: bool = peer==SERVER and Preferences.testing_enabled() and Preferences.values.invulnerable and not _lab_knockdown
	if float(_arrival_until.get(peer,0.0)) > _clock:
		return false
	if not vitals.hit(amount,body.is_dodge_safe(),protected):
		return false
	var origin := _position(peer)
	var defeat := vitals.is_down()
	if float(_next_hit_log.get(peer,0.0)) <= _clock:
		_next_hit_log[peer] = _clock+float(Feel.get_value("health","hit_log_seconds"))
		_log(source,"player_hit",body.stable_id,origin,{"kind":kind})
	if defeat or kind=="heavy":
		_dodges.erase(peer)
		_holds.erase(peer)
		_stagger_until[peer] = _clock+float(Feel.get_value("health","heavy_seconds"))
	if defeat:
		var clips: Array = Feel.get_value("health","down_clips")
		var picked := String(Feel.clip("fall"))
		# Feel lab: "random" uses every fall in down_clips; a clip name forces one.
		vitals.fall = picked if picked.begins_with("move/") else str(clips.pick_random())
		var floor: Vector3 = net.combat_floor(peer,origin)
		var dropped := world.drop(body.stable_id,floor-Vector3.UP*Movement.HALF_HEIGHT)
		_log(source,"player_downed",body.stable_id,floor,{"kind":kind,"satchel":dropped})
		_relocate(peer,floor,"down")
		if not dropped.is_empty():
			_publish_bags()
		net._world.save("player downed")
	else:
		capture(body)
		_publish(peer,kind)
	return true

func _position(peer: int) -> Vector3:
	return net._bodies[peer].position if peer==SERVER else net._motion[peer].position

func _log(actor: String, verb: String, target: String, at: Vector3, details: Dictionary) -> void:
	details["sector"] = net.registry.sector_at(at).get("number",1)
	net._world.events.append(actor,verb,target,[at.x,at.y,at.z],details)

func _relocate(peer: int, at: Vector3, action: String) -> void:
	var yaw: float = net._motion[peer].yaw if peer!=SERVER else net._bodies[peer].rotation.y
	revisions[peer] = int(revisions.get(peer,0))+1
	net.combat_relocate(peer,at,yaw)
	_publish(peer,action,[at.x,at.y,at.z,yaw])
	net._capture(net._bodies[peer])

func set_respawn_at(peer: int, at: Vector3) -> bool:
	if not world or not net._bodies.has(peer) or not at.is_finite() or maxf(absf(at.x),absf(at.z)) > Movement.EDGE:
		return false
	get_vitals(peer).respawn_at = net._safe_start(at)
	capture(net._bodies[peer])
	_publish(peer,"",[],-1,false,false)
	net._world.save("respawn point")
	return true

func set_hold(kind: String, target := 0) -> void:
	if _local_hold == kind and _local_target == target:
		return
	_local_hold = kind
	_local_target = target
	hold_elapsed = 0.0
	if world:
		_start_hold(SERVER,kind,target)
	elif net.state == net.State.CLIENT:
		request_hold.rpc_id(SERVER,kind,target)

@rpc("any_peer","call_remote","reliable")
func request_hold(kind: String, target: int) -> void:
	if world:
		_start_hold(multiplayer.get_remote_sender_id(),kind,target)

func _start_hold(peer: int, kind: String, target: int) -> void:
	var destination := ""
	if kind=="respawn":
		if target<0:
			if -target>Stones.rows.size():
				return
			destination = Stones.rows[-target-1].id
			if not lit.has(destination) or not locations.has(destination):
				return
		target = peer
	if not _valid_hold(peer,kind,target):
		_holds.erase(peer)
		return
	if not _holds.has(peer) or _holds[peer].kind!=kind or _holds[peer].target!=target or _holds[peer].destination!=destination:
		var seconds := float(Feel.get_value("health",kind+"_seconds"))
		_holds[peer] = {"kind":kind,"target":target,"destination":destination,"end":_clock+seconds}

func _valid_hold(peer: int, kind: String, target: int) -> bool:
	if not states.has(peer) or not states.has(target) or not net._motion.has(peer) or not net._motion.has(target):
		return false
	if kind=="respawn":
		return peer==target and is_down(peer)
	return kind=="help" and peer!=target and not is_down(peer) and is_down(target) and (
		_position(peer).distance_to(_position(target)) <= float(Feel.get_value("health","help_reach")))

func _advance_hold(peer: int) -> void:
	if not _holds.has(peer):
		return
	var hold: Dictionary = _holds[peer]
	var target: int = hold.target
	if not _valid_hold(peer,hold.kind,target):
		_holds.erase(peer)
		return
	if _clock < float(hold.end):
		return
	_holds.erase(peer)
	var body = net._bodies[target]
	var vitals := get_vitals(target)
	var respawn: bool = hold.kind=="respawn"
	vitals.recover(respawn)
	if respawn:
		if hold.destination != "":
			_arrival_until[target] = _clock + 3.0
		var at: Vector3 = net._safe_start(recovery_point(vitals.respawn_at,hold.destination))
		_log(body.stable_id,"player_respawned",body.stable_id,at,{"waystone":hold.destination})
		_relocate(target,at,"get_up")
	else:
		var at := _position(target)
		_log(net._bodies[peer].stable_id,"player_helped_up",body.stable_id,at,{})
		_relocate(target,at,"get_up")
	net._world.save("player recovered")

func nearby_friend(body) -> int:
	var target := 0
	var nearest := float(Feel.get_value("health","help_reach"))
	for id: int in net._bodies:
		if id!=body.peer_id and is_down(id):
			var distance: float = net._bodies[id].position.distance_to(body.position)
			if distance <= nearest:
				nearest = distance
				target = id
	return target

func nearby_bag(body) -> String:
	var target := ""
	var nearest := float(Feel.get_value("health","pickup_reach"))
	for id: String in bags:
		var bag: Dictionary = bags[id]
		if bag.owner==body.stable_id:
			var distance: float = Saved.point(bag.at).distance_to(body.position)
			if distance <= nearest:
				nearest = distance
				target = id
	return target

func _choose(step: int) -> void:
	var choices := destinations()
	selected = choices[posmod(choices.find(selected)+step,choices.size())]

func _input(event: InputEvent) -> void:
	if lit.is_empty() or not (event is InputEventMouseButton and event.pressed):
		return
	if not net or not net._bodies.has(net._local_peer) or not net._bodies[net._local_peer].downed:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or Input.is_physical_key_pressed(KEY_R):
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		_choose(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		get_viewport().set_input_as_handled()

func input_tick(body, delta: float) -> bool:
	var live_input: bool = get_window().has_focus() and (body.controls_enabled or body.downed) and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED
	var friend := nearby_friend(body) if live_input and not body.downed else 0
	var holding_e := live_input and Input.is_action_pressed("gather_once")
	if not body.downed:
		selected = 0
	elif live_input and not lit.is_empty() and not Input.is_physical_key_pressed(KEY_R):
		var forward := Input.is_action_just_pressed("ui_up") or Input.is_action_just_pressed("walk_forward")
		var back := Input.is_action_just_pressed("ui_down") or Input.is_action_just_pressed("walk_back")
		if forward != back:
			_choose(1 if back else -1)
	if live_input and body.downed and Input.is_physical_key_pressed(KEY_R):
		set_hold("respawn",-selected)
	elif holding_e and friend!=0:
		set_hold("help",friend)
	else:
		set_hold("")
	if not _local_hold.is_empty():
		hold_elapsed += delta
	if holding_e and friend==0 and not body.downed and Input.is_action_just_pressed("gather_once"):
		var box := nearby_red_box(body)
		if not box.is_empty():
			take_red_box(box)
			return true
		var bag := nearby_bag(body)
		if not bag.is_empty():
			take_bag(bag)
			return true
		var stone := nearby_stone(body)
		if stone!="":
			if world:
				_light(SERVER,stone)
			else:
				request_stone.rpc_id(SERVER,stone)
			return true
		return net.critters.take_nearby(body)
	return friend!=0 and holding_e

func set_drop_collected(enabled: bool) -> void:
	if world and world.drop_collected!=enabled:
		world.drop_collected = enabled
		net._world.save("defeat drop setting")

func add_collected(peer: int, item: Dictionary) -> bool:
	return world != null and net._bodies.has(peer) and world.add(net._bodies[peer].stable_id,item)

func take_bag(id: String) -> void:
	if world:
		_take_bag(SERVER,id)
	elif net.state == net.State.CLIENT:
		request_bag.rpc_id(SERVER,id)

@rpc("any_peer","call_remote","reliable")
func request_bag(id: String) -> void:
	if world:
		_take_bag(multiplayer.get_remote_sender_id(),id)

func _take_bag(peer: int, id: String) -> void:
	if not net._motion.has(peer) or is_down(peer) or not world.take(id,net._bodies[peer].stable_id,_position(peer)):
		return
	_log(net._bodies[peer].stable_id,"satchel_recovered",id,_position(peer),{})
	_publish_bags()
	net._world.save("satchel recovered")

func _publish_bags() -> void:
	var visible := world.visible_bags()
	_draw_bags(visible)
	for guest: int in net._links:
		receive_bags.rpc_id(guest,visible)

@rpc("authority","call_remote","reliable")
func receive_bags(visible: Dictionary) -> void:
	_draw_bags(visible)

func _draw_bags(visible: Dictionary) -> void:
	if is_instance_valid(_bag_root):
		for node: Node3D in _bag_root.get_children():
			if not visible.has(str(node.name)):
				_bag_root.remove_child(node)
				node.queue_free()
		for id: String in visible:
			if not _bag_root.has_node(id):
				var bag := Meshy.fit(BAG,.36)
				bag.name = id
				_bag_root.add_child(bag)
				bag.global_position = Saved.point(visible[id].at)
	bags = visible
	satchels_changed.emit()

## Red boxes (bible): a rare box glowing on the ground. It's a race: whoever
## reaches it first and presses E keeps the whole box, unopened, to open at home.
func nearby_red_box(body) -> String:
	var target := ""
	var nearest := float(Feel.get_value("health","pickup_reach"))
	for id: String in red_boxes:
		var distance: float = Saved.point(red_boxes[id].at).distance_to(body.position-Vector3.UP*Movement.HALF_HEIGHT)
		if distance <= nearest:
			nearest = distance
			target = id
	return target

func take_red_box(id: String) -> void:
	if world:
		_take_red_box(SERVER,id)
	elif net.state == net.State.CLIENT:
		request_red_box.rpc_id(SERVER,id)

@rpc("any_peer","call_remote","reliable")
func request_red_box(id: String) -> void:
	if world:
		_take_red_box(multiplayer.get_remote_sender_id(),id)

func _take_red_box(peer: int, id: String) -> void:
	if not net._bodies.has(peer) or is_down(peer):
		return
	var feet := _position(peer)-Vector3.UP*Movement.HALF_HEIGHT
	if not world.take_red_box(id,net._bodies[peer].stable_id,feet):
		return
	_log(net._bodies[peer].stable_id,"red_box_found",id,feet,{})
	net._world.save("red box found")
	_publish_red_boxes(str(net._bodies[peer].player_name),peer)

## Testing tools only (F7 feel lab): drop a red box a couple of steps ahead.
func testing_red_box() -> void:
	if not Preferences.testing_enabled():
		return
	if world:
		_testing_red_box(SERVER)
	elif net.state == net.State.CLIENT:
		request_testing_red_box.rpc_id(SERVER)

@rpc("any_peer","call_remote","reliable")
func request_testing_red_box() -> void:
	if world:
		_testing_red_box(multiplayer.get_remote_sender_id())

func _testing_red_box(peer: int) -> void:
	if not net._bodies.has(peer):
		return
	var yaw: float = net._motion[peer].yaw if peer!=SERVER and net._motion.has(peer) else net._bodies[peer].rotation.y
	var ahead := Vector3(sin(yaw),0,cos(yaw))*-2.2
	var spot := _position(peer)-Vector3.UP*Movement.HALF_HEIGHT+ahead
	var id := world.drop_red_box(spot)
	if id.is_empty():
		return
	_log(net._bodies[peer].stable_id,"red_box_dropped",id,spot,{"testing":true})
	_publish_red_boxes()

func _publish_red_boxes(finder := "", finder_peer := 0) -> void:
	var visible := world.visible_red_boxes()
	_draw_red_boxes(visible)
	if not finder.is_empty():
		red_box_found.emit(finder,finder_peer==SERVER)
	for guest: int in net._links:
		receive_red_boxes.rpc_id(guest,visible,finder,finder_peer==guest)

@rpc("authority","call_remote","reliable")
func receive_red_boxes(visible: Dictionary, finder: String, mine := false) -> void:
	_draw_red_boxes(visible)
	if not finder.is_empty():
		red_box_found.emit(finder,mine)

func _draw_red_boxes(visible: Dictionary) -> void:
	if is_instance_valid(_red_root):
		for node: Node3D in _red_root.get_children():
			if not visible.has(str(node.name)) and not str(node.name).begins_with("Taken"):
				# A little hop into the finder's hands, then it frees itself.
				node.name = "Taken" + str(node.name)
				node.taken()
		for id: String in visible:
			if not _red_root.has_node(id):
				var box := RedBox.new()
				box.name = id
				_red_root.add_child(box)
				box.global_position = Saved.point(visible[id].at)
	red_boxes = visible

## F9 cycles light, light, heavy. The feel lab (F7) asks for one kind:
## "light", "heavy" or "down" (knocked down even with Can't be defeated on).
func recovery_point(home: Vector3, destination: String) -> Vector3:
	if not lit.has(destination) or not locations.has(destination):
		return home
	var p: Vector3 = locations[destination]+Vector3.RIGHT*1.6
	p.y = Stones.Ground.height_at(p.x,p.z)+.93
	return p

func destinations() -> Array:
	var result := [0]
	for i in Stones.rows.size():
		if lit.has(Stones.rows[i].id):
			result.append(i+1)
	return result

func nearby_stone(body) -> String:
	for id: String in locations:
		if not lit.has(id) and body.position.distance_to(locations[id])<3:
			return id
	return ""

@rpc("any_peer","call_remote","reliable")
func request_stone(id: String) -> void:
	if world:
		_light(multiplayer.get_remote_sender_id(),id)

func _light(peer: int,id: String) -> void:
	if not net._motion.has(peer) or not net._bodies.has(peer) or is_down(peer) or lit.has(id) or not locations.has(id):
		return
	var p: Vector3 = locations[id]
	if _position(peer).distance_to(p)>=3:
		return
	var actor: String = net._bodies[peer].stable_id
	var event := preload("res://persistence/event_log.gd").row(actor,"waystone_lit",id,[p.x,p.y,p.z],{})
	if not net._world.events.write(event):
		return
	world.lit[id] = true
	receive_stones(world.lit)
	for guest: int in net._links:
		receive_stones.rpc_id(guest,lit)
	net._world.save("waystone lit")

@rpc("authority","call_remote","reliable")
func receive_stones(shared: Dictionary) -> void:
	lit = shared.duplicate()
	locations = Stones.locations(Saved.Areas.areas)
	if not is_instance_valid(_bag_root):
		return
	if is_instance_valid(stone_root):
		stone_root.queue_free()
	stone_root = Node3D.new()
	_bag_root.get_parent().add_child(stone_root)
	for id: String in locations:
		var marker := Stones.marker(lit.has(id))
		stone_root.add_child(marker)
		marker.position = locations[id]


func testing_hit(kind := "") -> void:
	if not Preferences.testing_enabled():
		return
	if world:
		_testing_hit(SERVER,kind)
	elif net.state == net.State.CLIENT:
		request_testing_hit.rpc_id(SERVER,kind)

@rpc("any_peer","call_remote","reliable")
func request_testing_hit(kind := "") -> void:
	if world:
		_testing_hit(multiplayer.get_remote_sender_id(),str(kind))

var _lab_knockdown := false

func _testing_hit(peer: int, kind := "") -> void:
	if not Preferences.testing_enabled() or not net._bodies.has(peer) or is_down(peer):
		return
	if kind == "down":
		_lab_knockdown = true
		apply_hit(peer,get_vitals(peer).health+1.0,"testing","heavy")
		_lab_knockdown = false
		return
	if kind in ["light","heavy"]:
		apply_hit(peer,float(Feel.get_value("health","testing_damage")),"testing",kind)
		return
	var count := int(_test_hits.get(peer,0))+1
	_test_hits[peer] = count
	var heavy := count % int(Feel.get_value("health","testing_heavy_every")) == 0
	apply_hit(peer,float(Feel.get_value("health","testing_damage")),"testing","heavy" if heavy else "light")


# --- C4b sword and shield ------------------------------------------------

## The local player's sword beat landed: the host works out who it reached.
func strike(body, move: String, beat: int, serial: int) -> void:
	if net.state == net.State.HOST:
		_strike(body.peer_id,move,beat,body.rotation.y,serial)
	elif net.state == net.State.CLIENT:
		request_strike.rpc_id(SERVER,move,beat,body.rotation.y,serial)

@rpc("any_peer","call_remote","reliable")
func request_strike(move: String, beat: int, yaw: float, serial: int) -> void:
	_strike(multiplayer.get_remote_sender_id(),move,beat,yaw,serial)

func _strike(peer: int, move: String, beat: int, yaw: float, serial: int) -> Array:
	if not world or not states.has(peer) or not net._bodies.has(peer) or is_down(peer) or is_staggered(peer):
		return []
	if net.Days.waiting_for_blade(net.evening.data.town,net._bodies[peer].stable_id):
		return []
	var stats := Sword.stats(move)
	# Beats come from each player's own combos (Combo Studio saves can differ),
	# so the host checks the move and the pace, not the exact beat list.
	if stats.is_empty() or float(stats.get("damage",0.0)) <= 0.0 or not is_finite(yaw) or beat < 0 or beat > 15:
		return []
	if float(_next_strike.get(peer,-INF)) > _clock:
		return []
	_next_strike[peer] = _clock+0.06
	get_vitals(peer).interrupt_rest()
	var cost := str(stats.get("stamina",""))
	if int(_strike_serial.get(peer,-1)) != serial:
		_strike_serial[peer] = serial
		if not cost.is_empty() and not spend(peer,cost):
			return []
	var targets := {}
	for id: String in net.critters.brains:
		var brain = net.critters.brains[id]
		if brain.health > 0.0:
			targets[id] = brain.position
	var at := _position(peer)
	var reached := Sword.reached(targets,at,yaw,float(stats.reach),float(stats.arc))
	reached = Sword.limit(reached,targets,at,int(stats.get("targets",0)))
	var stun := float(stats.get("stun",0.0))
	# One accent per beat, even if the finishing sweep reaches several foes.
	var light := Sword.lights_for("sword").find(move) + 1
	for id: String in reached:
		if net.damage_critter(id,float(stats.damage),peer,str(stats.kind),light):
			light = 0
			net.landed_hit(peer, Sword.weapon_of(move))
		# Hammer blows stun whoever they reach (Nick, 2026-12-12).
		if stun > 0.0:
			net.stagger_critter(id,stun)
	return reached

## The local player's shield: holding RMB blocks, a fresh press opens the
## parry window. Sent to the host only when it changes.
func set_guard(body, blocking: bool, parry: bool) -> void:
	if net.state == net.State.HOST:
		_guard(body.peer_id,blocking,parry)
	elif net.state == net.State.CLIENT:
		request_guard.rpc_id(SERVER,blocking,parry)

@rpc("any_peer","call_remote","reliable")
func request_guard(blocking: bool, parry: bool) -> void:
	_guard(multiplayer.get_remote_sender_id(),blocking,parry)

func _guard(peer: int, blocking: bool, parry: bool) -> void:
	if not world or not states.has(peer):
		return
	if not net._bodies.has(peer) or net.Days.waiting_for_blade(net.evening.data.town,net._bodies[peer].stable_id):
		_guards.erase(peer)
		return
	var row: Dictionary = _guards.get(peer,{"block":false,"parry_until":-INF})
	row.block = blocking
	if parry:
		row.parry_until = _clock+Sword.number("parry_seconds",0.2)
	_guards[peer] = row

## Host, from a foe's strike (critter_brain guard callable).
func guard_result(peer: int, brain) -> String:
	if not world or not net._bodies.has(peer) or is_down(peer):
		return ""
	var row: Dictionary = _guards.get(peer,{})
	var outcome := Sword.guard_outcome(net._bodies[peer].is_dodge_safe(),float(row.get("parry_until",-INF)),
		bool(row.get("block",false)),_clock,bool(brain.attack.get("parry",false)))
	if outcome == "blocked" and not spend(peer,"blocked_hit"):
		outcome = "" # out of stamina: the guard breaks and the hit lands
	if outcome == "parried":
		row.parry_until = -INF
		_parried.append(brain.id)
	if not outcome.is_empty():
		_log(net._bodies[peer].stable_id,"player_"+outcome,brain.id,_position(peer),{"attack":brain.attack_id})
		# Share the one-off impact, never a persistent flag on the player.
		# Send it before the defender can start the return animation.
		for guest: int in net._links:
			if guest == peer or outcome != "dodged":
				receive_guard.rpc_id(guest, peer, outcome, brain.id)
		receive_guard(peer, outcome, brain.id)
	return outcome

@rpc("authority","call_remote","reliable")
func receive_guard(peer: int, kind: String, source: String) -> void:
	if kind == "parried" and net.critters.views.has(source):
		net.critters.views[source].pause_swipe(
				float(Sword.rules().get("hitstop", {}).get("parry", 0.14)), net._bodies.get(peer) as Node3D)
	if kind in ["blocked", "parried"] and net._bodies.has(peer):
		net._bodies[peer].show_shield_impact(kind)
	if peer == net._local_peer:
		guard_event.emit(kind)

func take_parried() -> Array[String]:
	var out := _parried.duplicate()
	_parried.clear()
	return out

# A swing or guard change is a one-off event. Deliver it in order with the
# hit, or other players can see a burst without ever seeing the swing.
# A held hammer brace, unlike a swing, refreshes every physics tick. Its
# remote pose lasts 600 ms, so four refreshes per second are plenty.
func _move_due(move: String, held: bool, now_ms: int) -> bool:
	if held and move == _held_move and now_ms < _refresh_move_at:
		return false
	_held_move = move if held else ""
	_refresh_move_at = now_ms + 250
	return true

## Everyone else sees the move (or the shield held up; "" = put down).
func show_move(body, move: String, held := false) -> void:
	if not _move_due(move, held, Time.get_ticks_msec()):
		return
	if net.state == net.State.HOST:
		for guest: int in net._links:
			receive_move.rpc_id(guest,body.peer_id,move,held)
	elif net.state == net.State.CLIENT:
		request_move.rpc_id(SERVER,move,held)

@rpc("any_peer","call_remote","reliable")
func request_move(move: String, held: bool) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not net._bodies.has(peer) or (not move.is_empty() and Sword.stats(move).is_empty()):
		return
	for guest: int in net._links:
		if guest != peer:
			receive_move.rpc_id(guest,peer,move,held)
	receive_move(peer,move,held)

@rpc("authority","call_remote","reliable")
func receive_move(peer: int, move: String, held: bool) -> void:
	if net._bodies.has(peer) and peer != net._local_peer and not is_down(peer):
		net._bodies[peer].show_move(move,held)
