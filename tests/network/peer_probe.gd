extends Node

# This scene adds an observer to the real main scene and drives its normal input actions.
const Slots = preload("res://network/player_slots.gd")
const ACTIONS := ["walk_left", "walk_right", "walk_forward", "walk_back"]
const TestSteam = preload("res://tests/network/loopback_steam.gd")
var internet_test := false
var steam_wire := false
var directory: String
var slot: int
var bodies: Node
const REMOVED_PINE := "pine-001"
var harvest := preload("res://tests/network/gather_probe.gd").new()
var phase := "roster"
var frames := 0
var move_origin: Vector3
var jumped := false
var stationary_frames := 0
var previous_pose := Vector3.INF
var build_events := []
var extra_floor_sent := false
var decor_sent := false
const LOT := Vector3(-48,0,32)
var site_ready := 0

# Keep the real race, expense and refund checks. Stage all seats together
# beside a legal clearing, then return them to spawn for the movement run.
func stage_builders(outbound: bool) -> void:
	if slot != 1:
		return
	var movement = preload("res://world/movement.gd")
	for peer: int in NetTransport._bodies:
		var body = NetTransport._bodies[peer]
		var p: Vector3 = movement.spawn_position(body.slot)
		if outbound:
			p += LOT
			p.y = movement.Ground.height_at(p.x,p.z)+.93
		# Bump pose revisions on every seat so packets from before staging
		# cannot be mistaken for fresh moves on the other side of the map.
		NetTransport.combat._relocate(peer,p,"")

var departed_name: String
var corrected_target: Vector3
var drop_slot: int
var player_count: int
var all_slots: Array
var action: String
var clock_ticks := 0
var cpu_ticks_before := 0
var frame_before := 0
var circuit_start := 0
var circuit_direction := ""
var deadline: int


func _enter_tree() -> void:
	if OS.get_environment("HV_TEST_STEAM_WIRE") == "1":
		SessionLog.arguments.autojoin = false
		steam_wire = true
		NetTransport._steam = TestSteam.new()
		_start_online.call_deferred()
	var expected := OS.get_environment("HV_TEST_USER_ROOT").replace("\\", "/").simplify_path()
	var actual := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	if not expected.is_empty() and not actual.begins_with(expected + "/"):
		SessionLog.arguments.autojoin = false
		push_error("Test user directory is not isolated: " + actual)
		get_tree().quit(1)
		return
	if not expected.is_empty() and SessionLog.arguments.instance == 1 and not FileAccess.file_exists("user://worlds/hazelett/world.json"):
		seed_older_village()

func seed_older_village() -> void:
	var save := preload("res://persistence/world_save.gd").new()
	if not save.open_world():
		push_error(save.failure)
		return
	# Prior to v0.4.1 these two places were legal. Load this fixture through
	# the ordinary host path, then verify every peer sees the relocated sites.
	for fixture in [["board",-4.25,-1.65],["park",5.6,3.45]]:
		save.object_changes["legacy-"+fixture[0]] = {"op":"add","fields":{"kind":"building","piece":"pillar",
			"pos":[fixture[1],0,fixture[2]],"yaw":0,"level":0,"open":false,"builder":"local-1","paid":{"wood":1,"stone":0}}}
	save.save("network-fixture")
	save.events.close()

func player_key(instance: int) -> String:
	return str(TestSteam.HOST_ID + instance - 1) if steam_wire else "local-%d" % instance


func online_name(instance: int) -> String:
	if instance == 4 and OS.get_environment("HV_VERIFY_RESTART") == "1":
		return "Renamed on Steam"
	return "Village Guest" if instance in [2, 3] else "Steam Camper %d" % instance


func confirm_first_card(menu: Node) -> void:
	if menu.panels.page=="card":
		menu.panels.apply_card.pressed.emit()

func _start_online() -> void:
	NetTransport.hosted.connect(record.bind("entered"), CONNECT_ONE_SHOT)
	NetTransport.joined.connect(record.bind("entered"), CONNECT_ONE_SHOT)
	if SessionLog.arguments.invite_lobby:
		# The normal startup path has already read +connect_lobby.
		confirm_first_card(get_parent())
		return
	var menu := get_parent()
	var select: OptionButton = menu.get_node("%Transport")
	select.select(1)
	select.item_selected.emit(1)
	# Separate family PCs all default to instance 1. Let the server allocate each guest's seat.
	menu._slot = 1
	if slot == 1:
		menu.get_node("%Host").pressed.emit()
		confirm_first_card(menu)
	elif slot == 2:
		var field := menu.get_node("%PlayerName") as LineEdit
		var expected := "Steam Camper 2" if phase == "roster" else online_name(2)
		if field.text != expected:
			record("failure", "Wrong Steam persona or remembered name: " + field.text)
			get_tree().quit(1)
			return
		if phase == "roster":
			field.text = online_name(2)
		menu.get_node("%Join").pressed.emit()
		confirm_first_card(menu)
		await NetTransport.online_worlds
		var list := menu.get_node("%WorldList")
		if list.get_child_count() != 1 or list.get_child(0).text != "Steam Camper 1's world":
			record("failure", "Expected exactly the host's named world")
			get_tree().quit(1)
			return
		list.get_child(0).pressed.emit()
	elif slot == 3:
		NetTransport._steam.join_requested.emit(TestSteam.LOBBY, TestSteam.HOST_ID)
		await accept_invitation_card(menu)
	else:
		NetTransport._steam.join_game_requested.emit(TestSteam.HOST_ID, "+connect_lobby %d" % TestSteam.LOBBY)
		await accept_invitation_card(menu)


func accept_invitation_card(menu: Node) -> void:
	# Steam verifies the inviter before the production menu opens a first-time card.
	if not menu._card_ready and not menu.panels.visible:
		await menu.panels.visibility_changed
		await get_tree().process_frame
	confirm_first_card(menu)


func _ready() -> void:
	directory = OS.get_environment("HV_TEST_DIR")
	NetTransport.object_event.connect(_observe_world_event)
	NetTransport.gather_event.connect(harvest.observe)
	internet_test = OS.get_cmdline_user_args().has("--internet-shim=150")
	if OS.get_cmdline_user_args().has("--verify-rejoin"):
		phase = "rejoin"
	elif OS.get_environment("HV_VERIFY_RESTART") == "1":
		phase = "restore"
	player_count = OS.get_environment("HV_TEST_PLAYERS").to_int()
	harvest.prepare(player_count, false)
	drop_slot = player_count - 1
	all_slots = range(1, player_count + 1)
	slot = SessionLog.arguments.instance
	if slot > player_count and steam_wire:
		phase = "borrow_seat"
	action = ACTIONS[(slot - 1) % ACTIONS.size()]
	if slot == 1 and OS.get_name() == "Linux" and player_count == Slots.count():
		var result := []
		if OS.execute("getconf", ["CLK_TCK"], result) == 0:
			clock_ticks = str(result[0]).strip_edges().to_int()
	bodies = get_parent().get_node("World/Players")
	deadline = Time.get_ticks_msec() + 80000
	var location := FileAccess.open(directory.path_join("log-path-%d.txt" % slot), FileAccess.WRITE)
	location.store_string(SessionLog.sink.path)


func record(kind: String, data: Variant = true) -> void:
	var path := directory.path_join("%s-%d.json" % [kind, slot])
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)
	SessionLog.sink.write_line("INFO", "Probe %s %s" % [kind, JSON.stringify(data)])


func _observe_world_event(event: Dictionary) -> void:
	if event.verb in ["piece_placed","piece_removed"]:
		build_events.append(event)
	if event.target == REMOVED_PINE:
		record("object-event", event)


func _registry_matches(removed: bool) -> bool:
	var registry = NetTransport.registry
	var view := get_parent().get_node("World/Objects")
	if not registry or not view.has_node("stockpile-01") or not view.has_node("hearth-01"):
		return false
	return registry.objects.has(REMOVED_PINE) != removed and view.has_node(NodePath(REMOVED_PINE)) != removed


# Ordered on the same reliable channel as the construction intent. The host
# releases each barrier only after processing every contender's preceding RPC.
@rpc("any_peer","call_remote","reliable")
func build_barrier(stage: String) -> void:
	if slot == 1:
		var peer := multiplayer.get_remote_sender_id()
		var body = NetTransport._bodies.get(peer)
		if body:
			for n in all_slots:
				if player_key(n) == body.stable_id:
					record(stage+"-"+str(n))

func request_barrier(stage: String) -> void:
	if slot == 1:
		record(stage+"-1")
	else:
		build_barrier.rpc_id(1,stage)

func host_processed(stage: String) -> bool:
	for n in all_slots:
		if not all_recorded(stage+"-"+str(n),[1]):
			return false
	return true

func place_log_corner_fixture() -> void:
	# Authoritative world edits exercise the same replication and save paths
	# as building, without disturbing the stockpile race under test.
	for row: Array in [["front","wall",13,8,0.0],["side","window",14,7,PI/2]]:
		var fields := {"kind":"building","piece":row[1],"pos":[row[2],0,row[3]],"yaw":row[4],
			"builder":player_key(1),"level":0,"open":false,"paid":preload("res://world/build_rules.gd").catalog.pieces[row[1]].cost}
		NetTransport.change_world_object("world","probe-log-"+row[0],{"op":"add","fields":fields})

	# A garden built before accepting the mission and both roof styles must
	# survive the same live replication and restart as the log corner.
	var pieces := [["flat","flat_roof",12,8,PI/2,2.4],["slope","roof",14,8,PI,2.4],
		["bed","garden_bed",26,16,.23,0.0]]
	for i in 2:
		pieces.append(["north%d"%i,"gate" if i==0 else "fence",25+2*i,14,0.0,0.0])
		pieces.append(["south%d"%i,"fence",25+2*i,18,0.0,0.0])
		pieces.append(["east%d"%i,"fence",28,15+2*i,PI/2,0.0])
		pieces.append(["west%d"%i,"fence",24,15+2*i,PI/2,0.0])
	for row: Array in pieces:
		var part: String = row[1]
		var fields := {"kind":"building","piece":part,"pos":[row[2],row[5],row[3]],"yaw":row[4],
			"builder":player_key(1),"level":0,"open":false,"paid":NetTransport.Build.catalog.pieces[part].cost}
		if NetTransport.Build.is_item(part):
			fields.supports = []
		NetTransport.change_world_object("world","probe-garden-"+row[0],{"op":"add","fields":fields})

func house_restored() -> bool:
	var layout: Dictionary = NetTransport.registry.fixture_positions
	if not layout.has("board") or not layout.has("road-5") or layout != NetTransport.evening.data.get("fixture_positions",{}):
		return false
	for id: String in ["board","park"]:
		if layout[id] == NetTransport.evening.chain.positions[id] or not NetTransport.registry.objects.has("legacy-"+id):
			return false
	var path := directory.get_base_dir().path_join("move/kept-1.json") if phase == "restore" else directory.path_join("kept-1.json")
	if not FileAccess.file_exists(path):
		return false
	var ids: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	if NetTransport.evening.data.amount != harvest.expected.wood + 1 or NetTransport.evening.data.first_wood == "":
		return false
	var records := NetTransport.registry.objects
	for id: String in ["probe-garden-flat","probe-garden-slope","probe-garden-bed"]:
		if not records.has(id):
			return false
	var enclosure := preload("res://world/evening/garden_enclosure.gd").check(NetTransport.registry)
	if not enclosure.closed or not enclosure.gate or not is_equal_approx(records["probe-garden-slope"].yaw, PI):
		return false
	if get_parent().evening_view.markers.get_child_count() != 6:
		return false
	var view := get_parent().get_node("World/Objects")
	for id: String in ids:
		if not records.has(id) or not view.has_node(NodePath(id)):
			return false
	var joint := Vector4i(14000,0,8000,1000)
	if not view._joint_batches.has(joint):
		return false
	var key: String = view._joint_batches[joint]
	if view._batches[key].mesh != preload("res://world/build_mesh.gd").mesh("log_corner") or view._batches[key].instance_count != 1:
		return false
	var base: Dictionary = records[ids[0]]
	var tile: Dictionary = records[ids[1]]
	var lamp: Dictionary = records[ids[2]]
	var rules = preload("res://world/build_rules.gd")
	return base.builder == player_key(1) and tile.builder == player_key(2) and lamp.builder == player_key(2) \
		and rules.point(tile).is_equal_approx(rules.point(base) + Vector3.BACK * 2) \
		and rules.point(lamp).is_equal_approx(rules.point(tile) + Vector3(0.37, 0, 0.28)) \
		and is_equal_approx(lamp.yaw, 0.37) and lamp.supports == [ids[1]]

func visible_tunic_color(body: CharacterBody3D) -> Color:
	var mesh: MeshInstance3D = body.get_node("Settler").mesh
	for i in mesh.mesh.get_surface_count():
		if mesh.mesh.surface_get_material(i).resource_name == "Tunic":
			return mesh.get_active_material(i).albedo_color
	return Color.TRANSPARENT


func all_recorded(kind: String, slots: Array = []) -> bool:
	for n in (all_slots if slots.is_empty() else slots):
		if not FileAccess.file_exists(directory.path_join("%s-%d.json" % [kind, n])):
			return false
	return true


# Linux CI exposes the host process's user + kernel CPU ticks, including its worker threads.
func process_cpu_ticks() -> int:
	var stat := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if not stat:
		return 0
	var line := stat.get_line()
	var fields := line.substr(line.rfind(")") + 2).split(" ", false)
	if fields.size() < 13:
		return 0
	return fields[11].to_int() + fields[12].to_int()


func positions() -> Dictionary:
	var result := {}
	for body in bodies.get_children():
		result[body.stable_id] = [body.position.x, body.position.y, body.position.z, body.rotation.y]
	return result


func screenshot(label: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(directory.path_join("%s-%d.png" % [label, slot]))


func _physics_process(_delta: float) -> void:
	if Time.get_ticks_msec() > deadline:
		record("failure", {"phase": phase, "seen": positions(), "notice": get_parent().get_node("%Notice").text})
		set_physics_process(false)
		get_tree().quit(1)
		return
	var own := bodies.get_node_or_null(player_key(slot)) as CharacterBody3D
	if own and not NetTransport.is_local_player(own.peer_id):
		record("failure", "Another account controls this character")
		get_tree().quit(1)
		return
	if internet_test and phase in ["circuit", "begin_move", "move", "converge"] and bodies.get_child_count() != player_count:
		record("failure", "Lost a player during the impaired movement run")
		get_tree().quit(1)
		return
	match phase:
		"borrow_seat":
			if not own:
				return
			if own.slot != drop_slot:
				record("failure", "The newcomer did not take the vacant seat.")
				get_tree().quit(1)
				return
			record("occupied", own.slot)
			phase = "wait_for_return"
		"wait_for_return":
			var returning := bodies.get_node_or_null(player_key(drop_slot)) as CharacterBody3D
			if returning and own:
				if returning.slot == own.slot or returning.color == own.color:
					record("failure", "The returning account reused the occupied seat or color.")
					get_tree().quit(1)
					return
				record("distinct-seats", [own.slot, returning.slot])
				phase = "done"
				get_tree().quit()
		"restore":
			if bodies.get_child_count() != player_count or not own or not own.is_on_floor() or not _registry_matches(true) or not harvest.matches(get_parent(), player_count, true, 5, 1) or not house_restored():
				return
			for n in all_slots:
				var body := bodies.get_node_or_null(player_key(n)) as CharacterBody3D
				if not body or (steam_wire and body.player_name != online_name(n)):
					return
				var path := directory.get_base_dir().path_join("move/target-%d.json" % n)
				var target: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
				if body.position.distance_to(Vector3(target[0], target[1], target[2])) > 0.08 or absf(angle_difference(body.rotation.y, target[3])) > 0.05:
					return
			record("restored", positions())
			phase = "finish_restart"
		"finish_restart":
			if all_recorded("restored"):
				phase = "done"
				record("done", "verified restart")
				get_tree().quit()
		"roster":
			if bodies.get_child_count() == player_count and own and own.is_on_floor() and _registry_matches(false):
				if get_parent().get_node("%Sector").text != "Sector 1 · Campfire Clearing":
					return
				var colors := {}
				for n in all_slots:
					var body := bodies.get_node_or_null(player_key(n)) as CharacterBody3D
					if not body or (steam_wire and body.player_name != online_name(n)):
						return
					var actual: Color = visible_tunic_color(body)
					if actual != Slots.color_for(body.slot) or colors.has(actual):
						return
					colors[actual] = true
					if body.get_multiplayer_authority() != body.peer_id or body.get_node("Name").text != body.player_name:
						return
				screenshot("before")
				departed_name = bodies.get_node(player_key(drop_slot)).player_name
				record("ready", positions())
				phase = "start"
		"start":
			if not all_recorded("ready"):
				return
			if not _registry_matches(true):
				if slot == 1 and not NetTransport.change_world_object(own.stable_id, REMOVED_PINE, {"op":"remove"}):
					record("failure", "Host could not remove a pine")
					get_tree().quit(1)
				elif slot != 1 and NetTransport.change_world_object(own.stable_id, REMOVED_PINE, {"op":"remove"}):
					record("failure", "A guest changed the registry")
					get_tree().quit(1)
				return
			if not all_recorded("object-event"):
				return
			var host_row := FileAccess.get_file_as_string(directory.path_join("object-event-1.json"))
			if FileAccess.get_file_as_string(directory.path_join("object-event-%d.json" % slot)) != host_row:
				record("failure", "Different world event on a guest")
				get_tree().quit(1)
				return
			if slot == 1:
				NetTransport.converse("bramble")
				harvest.prepare(player_count, true)
				place_log_corner_fixture()
			phase = "harvest"
		"harvest":
			harvest.work(own.slot)
			if not harvest.matches(get_parent(), player_count, false) or harvest.contributors.size() != player_count:
				return
			if harvest.finishes.size() != player_count - 1 or harvest.finishes.values().any(func(n: int) -> bool: return n != 1):
				record("failure", "A gatherable paid out more than once")
				get_tree().quit(1)
				return
			record("harvest", {"contributors":harvest.contributors.keys(), "stockpile":harvest.expected, "finishes":harvest.finishes})
			phase = "harvest_complete"
		"harvest_complete":
			if not all_recorded("harvest"):
				return
			if slot == 1:
				harvest.place_pickups()
			phase = "pickup"
		"pickup":
			harvest.pick_up(own.slot)
			if not harvest.matches(get_parent(), player_count):
				return
			if NetTransport.evening.data.amount != harvest.expected.wood + 1 or NetTransport.evening.data.first_wood == "":
				return
			record("picked-up", NetTransport.gathering.stockpile)
			phase = "pickup_complete"
		"pickup_complete":
			if not all_recorded("picked-up"):
				return
			stage_builders(true)
			site_ready = Time.get_ticks_msec()+900
			phase = "at_site"
		"at_site":
			if Time.get_ticks_msec()<site_ready or own.position.distance_to(LOT)>8:
				return
			NetTransport.build("place","floor",LOT,0,"")
			request_barrier("tried")
			phase = "placed"
		"placed":
			if not host_processed("tried") or build_events.is_empty():
				return
			var event: Dictionary = build_events[0]
			if build_events.size() != 1 or event.verb != "piece_placed" or NetTransport.gathering.stockpile.wood != harvest.expected.wood-1:
				record("failure",{"race":"place","events":build_events})
				get_tree().quit(1)
				return
			record("saw-floor",event.target)
			phase = "pickup_floor"
		"pickup_floor":
			if all_recorded("saw-floor"):
				NetTransport.build("remove","",LOT,0,build_events[0].target)
				request_barrier("refunded")
				phase = "refunded"
		"refunded":
			if not host_processed("refunded") or build_events.size()<2:
				return
			if build_events.size()!=2 or build_events[1].verb!="piece_removed" or not harvest.matches(get_parent(),player_count):
				record("failure",{"race":"refund","events":build_events})
				get_tree().quit(1)
				return
			record("refund-seen",NetTransport.gathering.stockpile)
			phase = "keep_floor"
		"keep_floor":
			if not all_recorded("refund-seen"):
				return
			if slot == 1 and build_events.size()==2:
				NetTransport.build("place","floor",LOT,0,"")
			if build_events.size()!=3:
				return
			phase = "extend_floor"
		"extend_floor":
			if slot == 2 and not extra_floor_sent:
				extra_floor_sent = true
				var terrain_aim := LOT + Vector3(0.12, 0, 1.72)
				terrain_aim.y = preload("res://world/ground.gd").height_at(terrain_aim.x, terrain_aim.z)
				NetTransport.build("place", "floor", terrain_aim, 0, "")
			if build_events.size() < 4:
				return
			record("saw-extension")
			phase = "light_floor"
		"light_floor":
			if not all_recorded("saw-extension"):
				return
			if slot == 2 and not decor_sent:
				decor_sent = true
				var floor_id: String = build_events[3].target
				var tile: Dictionary = NetTransport.registry.objects[floor_id]
				var p := preload("res://world/build_rules.gd").point(tile) + Vector3(0.37, 0, 0.28)
				NetTransport.build("place", "lantern", p + Vector3.UP, 0.37, floor_id)
				NetTransport.build("place", "lantern", p, 0.37, floor_id)
				NetTransport.build("place", "lantern", p, 0.37, floor_id)
				request_barrier("decor-tried")
			if not all_recorded("decor-tried-2", [1]) or build_events.size() < 5:
				return
			if build_events.size() != 5 or not harvest.matches(get_parent(), player_count, true, 5, 1):
				record("failure", {"decor_events":build_events.size(), "pile":NetTransport.gathering.stockpile})
				get_tree().quit(1)
				return
			record("kept", [build_events[2].target, build_events[3].target, build_events[4].target])
			phase = "verify_decor"
		"verify_decor":
			if not all_recorded("kept") or not house_restored():
				return
			stage_builders(false)
			site_ready = Time.get_ticks_msec()+900
			phase = "back_at_fire"
		"back_at_fire":
			if Time.get_ticks_msec()<site_ready or own.position.length()>10:
				return
			if internet_test or player_count == Slots.count():
				circuit_start = Time.get_ticks_msec()
				if clock_ticks > 0:
					cpu_ticks_before = process_cpu_ticks()
					frame_before = Engine.get_process_frames()
				phase = "circuit"
			else:
				phase = "begin_move"
		"circuit":
			# Strafe back and forth while a fully occupied host sends its usual 20 Hz updates.
			var age := Time.get_ticks_msec() - circuit_start
			var direction := "walk_left" if (age % 1200) < 600 else "walk_right"
			if direction != circuit_direction:
				if not circuit_direction.is_empty():
					Input.action_release(circuit_direction)
				Input.action_press(direction)
				circuit_direction = direction
			if internet_test:
				Input.action_press("run")
			if age >= (23000 if internet_test else 12000):
				Input.action_release("run")
				Input.action_release(circuit_direction)
				if clock_ticks > 0:
					var ticks := process_cpu_ticks() - cpu_ticks_before
					var count := Engine.get_process_frames() - frame_before
					if ticks <= 0 or count <= 0 or clock_ticks <= 0:
						record("failure", "Missing host CPU measurement")
						get_tree().quit(1)
						return
					record("host-cpu", {"cpu_ms_per_frame": 1000.0 * ticks / clock_ticks / count,
						"process_ticks": ticks, "ticks_per_second": clock_ticks, "frames": count, "elapsed_ms": age})
				phase = "begin_move"
		"begin_move":
			if own.is_on_floor():
				move_origin = own.position
				Input.action_press(action)
				if slot == player_count:
					Input.action_press("run")
				Input.action_press("jump")
				phase = "move"
		"move":
			frames += 1
			if frames == 2:
				Input.action_release("jump")
			jumped = jumped or own.position.y > move_origin.y + 0.3
			if frames == 30:
				Input.action_release(action)
				Input.action_release("run")
			stationary_frames = stationary_frames+1 if own.is_on_floor() and own.position.distance_to(previous_pose)<0.001 else 0
			previous_pose = own.position
			if frames >= 65 and stationary_frames >= 15 and jumped:
				if own.position.distance_to(move_origin) < 1.25:
					record("failure", {"phase": "move", "from": str(move_origin), "to": str(own.position)})
					get_tree().quit(1)
					return
				record("target", positions()[own.name])
				phase = "converge"
		"converge":
			if not all_recorded("target"):
				return
			for n in all_slots:
				var body := bodies.get_node_or_null(player_key(n)) as CharacterBody3D
				if not body:
					return
				var path := directory.path_join("target-%d.json" % n)
				var target: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
				var point := Vector3(target[0], target[1], target[2])
				if body.position.distance_to(point) > 0.08 or absf(angle_difference(body.rotation.y, target[3])) > 0.05:
					return
			if bodies.get_child_count() == player_count:
				screenshot("after")
				record("converged", positions())
				var settled: Array = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("target-%d.json" % player_count)))
				corrected_target = Vector3(settled[0],settled[1],settled[2])
				phase = "removed" if internet_test else "check_correction"
		"check_correction":
			if all_recorded("converged"):
				if slot == player_count:
					own.position.x += 14.0
				phase = "corrected"
		"corrected":
			var subject := bodies.get_node_or_null(player_key(player_count)) as Node3D
			if not subject:
				record("failure", "Correction subject left before the assertion")
				get_tree().quit(1)
				return
			var distance := subject.position.distance_to(corrected_target)
			if slot == player_count:
				if distance < 0.08 and FileAccess.get_file_as_string(SessionLog.sink.path).contains("RPC correct_move receive"):
					record("corrected", positions()[own.name])
					phase = "drop"
			elif distance > 0.1:
				record("failure", {"error":"An unapproved move was displayed","expected":str(corrected_target),"displayed":str(subject.position),"distance":distance})
				get_tree().quit(1)
			elif all_recorded("corrected", [player_count]):
				phase = "drop"
		"drop":
			if all_recorded("converged"):
				if slot == drop_slot:
					phase = "done"
					record("done", "dropping client")
					get_tree().quit()
				else:
					phase = "removed"
		"removed":
			if bodies.get_child_count() == player_count - 1 and not bodies.has_node(player_key(drop_slot)) and get_parent().get_node("%Notice").text == departed_name + " left":
				record("removed", positions())
				phase = "rejoin"
		"rejoin":
			var returned := bodies.get_node_or_null(player_key(drop_slot)) as CharacterBody3D
			if not returned or bodies.get_child_count() != player_count or not get_parent().get_node("World").visible or not _registry_matches(true) or not harvest.matches(get_parent(), player_count, true, 5, 1) or not house_restored():
				return
			var target: Array = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("target-%d.json" % drop_slot)))
			if returned.position.distance_to(Vector3(target[0], target[1], target[2])) > 0.08 or absf(angle_difference(returned.rotation.y, target[3])) > 0.05:
				return
			if get_parent().get_node("%Notice").text == returned.player_name + " left":
				return
			record("rejoined", positions())
			phase = "close"
		"close":
			if internet_test and slot != 1 and get_parent().get_node("Menu").visible and get_parent().get_node("%Status").text == "Host left the world.":
				record("done", "Host left the world.")
				phase = "done"
				get_tree().quit()
			elif not internet_test and slot == 1 and all_recorded("rejoined"):
				phase = "done"
				record("done", "closing host")
				get_parent().get_node("%Leave").pressed.emit()
				while not get_parent().get_node("Menu").visible:
					await get_tree().process_frame
				get_tree().quit()
			elif slot != 1 and get_parent().get_node("Menu").visible and get_parent().get_node("%Status").text == "Host closed the world.":
				phase = "done"
				var version: Label = get_parent().get_node("%Version")
				if not version.is_visible_in_tree() or version.text != SessionLog.build_label:
					record("failure", "Wrong menu version after host shutdown")
					get_tree().quit(1)
					return
				record("done", "Host closed the world. " + version.text)
				get_tree().quit()
