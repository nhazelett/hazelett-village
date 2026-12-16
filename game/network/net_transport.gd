extends Node

signal online_worlds(worlds: Dictionary, message: String)
signal online_invite(lobby: int)
signal online_notice(message: String)
const Placement = preload("res://world/build_placement.gd")
const Build = preload("res://world/build_rules.gd")
signal build_hint(message: String)
signal object_event(event: Dictionary)
signal gather_event(event: Dictionary)
signal evening_changed(lines: Array, arrival: bool)
const Evening = preload("res://world/evening/first_evening.gd")
const Nights = preload("res://world/evening/hearth_nights.gd")
var evening := Evening.new()
const Morning = Evening.Morning
var welcome_live := false
var _next_dog_check := 0.0
var _clock_offset := 0.0
var _talk_time := {}
var _evening_retry_at := 0.0
signal hosted
signal joined
signal player_connected(peer_id: int, stable_id: String, display_name: String)
signal player_disconnected(peer_id: int, stable_id: String, display_name: String)
signal host_closed(message: String)
signal connect_failed(reason: String)

const Slots = preload("res://network/player_slots.gd")
const SteamLobbies = preload("res://network/steam_lobbies.gd")
const SessionArgs = preload("res://logging/session_args.gd")
const SteamPeer = preload("res://network/steam_peer.gd")
const InternetShim = preload("res://network/internet_shim.gd")
const LinkStats = preload("res://network/link_stats.gd")
const STEAM_APP_ID := 480
const PORT := 27463
const LOOPBACK := "127.0.0.1"
const SERVER := 1
const AUTOJOIN_MS := 20000
const HOST_SILENCE_MS := 15000
const WorldRegistry = preload("res://world/world_registry.gd")
const WorldSave = preload("res://persistence/world_save.gd")
const MotionState = preload("res://network/motion_state.gd")
const SEND_INTERVAL := MotionState.SEND_INTERVAL
const Movement = preload("res://world/movement.gd")
const PLAYER = preload("res://world/player.tscn")

enum State { IDLE, LOBBY, CONNECTING, REGISTERING, HOST, CLIENT }
var state := State.IDLE
var online := false
var steam_id := 0
var _lobbies: SteamLobbies
var _steam: Object
var _steam_initialized := false
var _spawner: MultiplayerSpawner
var _players: Node3D
const Gathering = preload("res://world/gathering.gd")
var gathering: Gathering
var combat := preload("res://network/combat_session.gd").new()
var critters := preload("res://network/critter_session.gd").new()
var _next_regrow_check := 0.0
var registry: WorldRegistry
var _fresh_requested := false
var _host_lease := TCPServer.new()
var _world: WorldSave
var _next_save: int
signal host_cost_sampled(sent_bytes: int)
var _cost_start_us := 0
var _cost_start_frame := 0
var _cost_peak_ms := 0.0
var _local_peer := 0
var _slot: int
var _display_name: String
var _address: String
var _retry: bool
var _deadline: int
var _next_attempt: int
var _client_joined_at: int
var _next_ping: int
var _links: Dictionary[int, LinkStats] = {}
var _wire: MultiplayerPeer
var _shim_rtt := 0
var _movement_counts: Dictionary[int, Vector2i] = {}
var _elapsed := 0.0
var _clearance_probe: PhysicsShapeQueryParameters3D
var _motion: Dictionary = {} # Host-accepted poses keyed by the actual sender's peer ID.
var _bodies: Dictionary = {}
var migration := preload("res://wonders/firefly_migration.gd").new()
var stag := preload("res://wonders/whisperwood_stag.gd").new()
var whales := preload("res://wonders/sky_whales.gd").new()
var memories := preload("res://memories/smoke_session.gd").new()


func _ready() -> void:
	memories.name = "SmokeMemories"
	memories.net = self
	add_child(memories)
	whales.name = "SkyWhales"
	whales.net = self
	add_child(whales)
	stag.name = "WhisperwoodStag"
	stag.net = self
	add_child(stag)
	migration.name = "FireflyMigration"
	migration.net = self
	add_child(migration)
	combat.name = "Combat"
	combat.net = self
	add_child(combat)
	critters.net = self
	add_child(critters)
	for arg in OS.get_cmdline_user_args():
		if arg == "--internet-shim":
			_shim_rtt = 150
		elif arg.begins_with("--internet-shim="):
			var value := arg.get_slice("=", 1)
			if value.is_valid_int() and value.to_int() >= 100 and value.to_int() <= 200:
				_shim_rtt = value.to_int()
			else:
				_log("Internet shim expects a round-trip time from 100 to 200 ms.", "WARN")
	if _shim_rtt:
		_log("Internet shim enabled: RTT=%dms jitter=+/-20ms per leg loss=2%%" % _shim_rtt)
	multiplayer.server_relay = false
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_attempt_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func bind_world(spawner: MultiplayerSpawner, players: Node3D) -> void:
	_spawner = spawner
	_players = players
	combat.bind_map(players)
	critters.bind_map(players)
	_spawner.spawn_limit = Slots.count()
	_spawner.spawn_function = _make_body
	_players.child_entered_tree.connect(_body_entered)
	_players.child_exiting_tree.connect(_body_exiting)


func is_local_player(peer_id: int) -> bool:
	return peer_id == _local_peer


func _log(message: String, level := "INFO") -> void:
	SessionLog.sink.write_line(level, message)


func _rpc_log(method: String, direction: String, remote: int) -> void:
	_log("RPC %s %s peer=%d" % [method, direction, remote])


func _count_movement(id: int, submits: int, snapshots: int) -> void:
	var counts: Vector2i = _movement_counts.get(id, Vector2i.ZERO)
	_movement_counts[id] = counts + Vector2i(submits, snapshots)


func _report_movement() -> void:
	for id: int in _movement_counts:
		var counts := _movement_counts[id]
		var direction := "received/sent" if state == State.HOST else "sent/received"
		_log("Movement RPCs peer=%d submit_move=%d world_poses=%d (%s, 10s)" % [id, counts.x, counts.y, direction])
	_movement_counts.clear()


func _prepare_steam(report := true) -> bool:
	if not _steam:
		if not Engine.has_singleton("Steam"):
			if report:
				_fail("Steam support is missing from this build. Local play is available.")
			return false
		_steam = Engine.get_singleton("Steam")
	if not _steam_initialized:
		var result: Dictionary = _steam.steamInitEx(STEAM_APP_ID, false)
		_steam_initialized = result.get("status", -1) == 0
		if not _steam_initialized and report:
			_log("Steam initialization failed: %s" % result.get("verbal", "unknown"), "WARN")
	if not _steam_initialized or not _steam.loggedOn():
		steam_id = 0
		if report:
			_fail("Open Steam, sign in, and try again. You can also play locally.")
		return false
	steam_id = _steam.getSteamID()
	if steam_id <= 0:
		if report:
			_fail("Steam could not identify your account. Sign in and try again.")
		return false
	if not _lobbies:
		_steam.initRelayNetworkAccess()
		_lobbies = SteamLobbies.new(_steam, STEAM_APP_ID, ProjectSettings.get_setting("application/config/version"))
		_lobbies.host_ready.connect(_start_host)
		_lobbies.guest_ready.connect(_lobby_entered)
		_lobbies.failed.connect(_fail)
		_lobbies.worlds_found.connect(online_worlds.emit)
		_lobbies.invited.connect(online_invite.emit)
		_lobbies.notice.connect(online_notice.emit)
	return true


func online_persona() -> String:
	if not _prepare_steam(false):
		return ""
	return str(_steam.getPersonaName()).strip_edges().replace("\n", " ").replace("\r", " ").left(24)


func listen_for_invites() -> void:
	if _prepare_steam(false):
		var id := SessionArgs.lobby_from_args(str(_steam.getLaunchCommandLine()).split(" ", false))
		if id:
			_lobbies.offer_invite(id, 0)


func browse_worlds() -> void:
	if state == State.IDLE and _prepare_steam():
		_lobbies.browse()


func invite_friends() -> void:
	if state == State.HOST and online:
		_lobbies.invite_friends()


func join_lobby(id: int, display_name: String, slot: int) -> void:
	if state != State.IDLE or not _prepare_steam():
		return
	_display_name = display_name
	_slot = slot
	online = true
	state = State.LOBBY
	_lobbies.enter(id)


func _lobby_entered(owner: int) -> void:
	if state != State.LOBBY:
		return
	_address = str(owner)
	_retry = false
	state = State.CONNECTING
	_deadline = Time.get_ticks_msec() + AUTOJOIN_MS
	_log("Joined Steam lobby %d" % _lobbies.active)
	_start_attempt()


func host(display_name: String, slot: int, use_steam := false, fresh := false) -> void:
	if state != State.IDLE:
		return
	if not Slots.contains_slot(slot):
		_fail("Choose a player number between 1 and %d." % Slots.count())
		return
	_fresh_requested = fresh
	online = use_steam
	_slot = slot
	_display_name = display_name
	if online:
		if _prepare_steam():
			_log("Creating friends-only Steam lobby")
			state = State.LOBBY
			_lobbies.create(display_name)
	else:
		_start_host()


func _attach(peer: MultiplayerPeer) -> void:
	_wire = peer
	multiplayer.multiplayer_peer = InternetShim.new(peer, _shim_rtt) if _shim_rtt else peer


func _start_host() -> void:
	var peer: MultiplayerPeer
	var err: Error
	var endpoint := "%s:%d" % [LOOPBACK, PORT]
	if online:
		var sockets := SteamPeer.new(_steam)
		err = sockets.listen(_lobbies.admits)
		peer = sockets
		endpoint = "Steam lobby %d" % _lobbies.active
	else:
		var local := ENetMultiplayerPeer.new()
		local.set_bind_ip(LOOPBACK)
		err = local.create_server(PORT, Slots.count() - 1)
		peer = local
	if err != OK:
		peer.close()
		_fail("Could not host on %s (%s)." % [endpoint, error_string(err)])
		return
	var loaded := WorldRegistry.new()
	var world := WorldSave.new()
	# Both transports share this save. Keep the local lease until the last save
	# closes so a second process cannot archive a live Steam or LAN world.
	if _host_lease.listen(PORT,LOOPBACK) != OK:
		peer.close()
		_fail("Another host is already using this world. Leave it before starting a new one.")
		return
	if (_fresh_requested and not world.archive_current()) or not world.open_world():
		peer.close()
		_fail(world.failure)
		return
	Build.Ground.set_deeds(world.evening.data.town.claims)
	Build.Ground.pins = world.terrain_pins
	if not loaded.load_layers() or not loaded.restore(world.object_changes):
		peer.close()
		world.events.close()
		_fail(loaded.failure)
		return
	registry = loaded
	world.object_changes = registry.changes
	_log("World registry loaded objects=%d drops=%d changes=%d" % [registry.objects.size(), registry.drop_ops.size(), registry.changes.size()])
	_world = world
	combat.start(world.combat)
	evening = world.evening
	Opening.setup(evening.data.town)
	registry.town = evening.data.town
	welcome_live = false
	_next_dog_check = 0
	var resumed_duet: bool = evening.data.flags.has("duet_at") and world.gathering.play_seconds >= float(evening.data.flags.duet_at)
	if not evening.configure_sites(loaded):
		_log("No clear spot for every story fixture. Waiting for a building to be reclaimed.", "WARN")
	if evening.data.flags.has("duet_at"):
		evening.data.flags.duet_at = minf(evening.data.flags.duet_at,world.gathering.play_seconds)
	gathering = world.gathering
	gathering.habitat = loaded
	critters.start(world,loaded.critter_zones)
	gathering.regrow_seconds = maxf(0.1, ProjectSettings.get_setting("gathering/regrow_seconds", 1200.0))
	gathering.pickup_respawn_seconds = maxf(0.1, ProjectSettings.get_setting("gathering/pickup_respawn_seconds", 600.0))
	_next_regrow_check = gathering.play_seconds
	_next_save = Time.get_ticks_msec() + WorldSave.INTERVAL_MS
	_local_peer = SERVER
	state = State.HOST
	_attach(peer)
	_next_ping = Time.get_ticks_msec() + 10000
	_log("Hosted on %s peer=1" % endpoint)
	var key := str(steam_id) if online else "local-%d" % _slot
	var slot := _online_slot(key, _slot) if online else _slot
	memories.start(world)
	if not evening.data.town.has("chapter") and resumed_duet:
		Morning.welcome(evening,_world.players,gathering.play_seconds,true,registry)
	Days.migrate(evening.data)
	Morning.schedule(evening.data,gathering.play_seconds)
	_spawn_player(SERVER, key, slot, _display_name, Preferences.requested_color, Preferences.join_look())
	stag.restore()
	_send_farm(SERVER)
	hosted.emit()
	var start: Vector3 = _bodies[SERVER].position
	if evening.sites_ready():
		evening.recheck(registry,key,evening_roster(),gathering.play_seconds,[start.x,start.y,start.z],registry.sector_at(start).get("number",1))
	if not evening.rows.is_empty():
		_publish_evening()
	_restore_decor(loaded)


func _restore_decor(loaded: WorldRegistry) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if state != State.HOST or registry != loaded:
		return
	var scene := _players.get_parent().get_node("Objects")
	for id: String in registry.objects.keys():
		var item: Dictionary = registry.objects[id]
		if item.get("piece") not in ["lantern", "fence"] or item.has("supports"):
			continue
		var body := scene.get_node_or_null(NodePath(id)) as CollisionObject3D
		if body:
			var plan := Placement.restore_item(item, body, registry, _players.get_world_3d().direct_space_state)
			if not plan.is_empty():
				var binding := {"supports":plan.supports}
				if plan.piece=="hanging_lantern":
					binding.piece = plan.piece
				_commit_object(registry.event_for("world", id, {"op":"change", "fields":binding}))

func join(address: String, display_name: String, slot: int, retry := false, use_steam := false) -> void:
	if state != State.IDLE:
		return
	if not Slots.contains_slot(slot):
		_fail("Choose a player number between 1 and %d." % Slots.count())
		return
	online = use_steam
	_address = address.strip_edges()
	if online:
		if not _prepare_steam():
			return
		if _address.length() != 17 or str(_address.to_int()) != _address:
			_fail("Enter your friend’s Steam ID.")
			return
		join_lobby(_lobbies.friend_lobby(_address.to_int()), display_name, slot)
		return
	elif _address.to_lower() not in [LOOPBACK, "localhost"]:
		_fail("Local play uses 127.0.0.1 or localhost.")
		return
	_slot = slot
	_display_name = display_name
	_retry = retry and not online
	state = State.CONNECTING
	_deadline = Time.get_ticks_msec() + AUTOJOIN_MS
	_start_attempt()


func _start_attempt() -> void:
	_drop_peer()
	if online:
		var sockets := SteamPeer.new(_steam)
		var error := sockets.dial(_address.to_int())
		if error == OK:
			_log("Connecting to Steam host %s" % _address)
			_attach(sockets)
		else:
			sockets.close()
			_fail("Could not reach the Steam host (%s)." % error_string(error))
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(_address, PORT)
	_next_attempt = 0
	_log("Connecting to %s:%d instance=%d" % [_address, PORT, _slot])
	if err == OK:
		# ENet retransmits the handshake. Replacing a live attempt leaves half-open peers on the host.
		peer.get_peer(SERVER).set_timeout(4, 1000, 4000)
		_attach(peer)
	elif _retry:
		_next_attempt = Time.get_ticks_msec() + 250
	else:
		_fail("Could not join (%s)." % error_string(err))


func _process(delta: float) -> void:
	if state == State.HOST:
		gathering.play_seconds += delta
		if gathering.play_seconds >= _next_regrow_check:
			Opening.settle(self)
			evening.tick(gathering.play_seconds)
			Days.tick(self)
			Projects.tick(self)
			if (not evening.speech.is_empty() or not evening.rows.is_empty()) and gathering.play_seconds >= _evening_retry_at:
				_publish_evening()
			_next_regrow_check = gathering.play_seconds + 0.25
			if evening.data.town.welcomed and gathering.play_seconds >= _next_dog_check:
				_next_dog_check = gathering.play_seconds + .75
				_update_dog()
			for id: String in gathering.sites.keys():
				var row := gathering.regrow_event(id, registry.objects.get(id, {}))
				if not row.is_empty():
					_publish_gather(row)
	var now := Time.get_ticks_msec()
	if _lobbies:
		_steam.run_callbacks()
		_lobbies.tick(now)
	if state in [State.CONNECTING, State.REGISTERING] and now >= _deadline:
		_fail("Could not join the host within 20 seconds.")
	elif state == State.CONNECTING and _retry and _next_attempt > 0 and now >= _next_attempt:
		_start_attempt()
	if state == State.HOST and not online:
		_sample_host_cost()
	if _world and now >= _next_save:
		_next_save = now + WorldSave.INTERVAL_MS
		for body in _bodies.values():
			_capture(body)
		critters.capture()
		_world.save("autosave")
	if state not in [State.HOST, State.CLIENT]:
		return
	if state == State.CLIENT and _links[SERVER].is_silent(now, _client_joined_at, HOST_SILENCE_MS):
		# The world stream continues while players stand still. Its silence also
		# detects an abrupt host loss while the wire is still retrying.
		_log("No world updates from host for %d ms" % HOST_SILENCE_MS)
		_host_gone("Host left the world.")
		return
	if now >= _next_ping:
		_next_ping = now + LinkStats.REPORT_INTERVAL_MS
		_report_movement()
		if state == State.HOST and evening.data.flags.has("bright_fire"):
			for peer: int in _links:
				music_clock.rpc_id(peer,gathering.play_seconds)
	# Each guest gets a full first interval, even if they join just before the host clock ticks.
	for id: int in _links:
		var report := _links[id].interval_report(id, now)
		if not report.is_empty():
			_log(report)


# Measure a complete ten seconds with the full roster. ENet counts actual bytes sent to all clients.
func _sample_host_cost() -> void:
	if _bodies.size() != Slots.count():
		_cost_start_us = 0
		return
	var host_peer := _wire as ENetMultiplayerPeer
	var now := Time.get_ticks_usec()
	if _cost_start_us == 0:
		host_peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
		_cost_start_us = now
		_cost_start_frame = Engine.get_process_frames()
		_cost_peak_ms = 0.0
	var frame_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_cost_peak_ms = maxf(_cost_peak_ms, frame_ms)
	var elapsed := (now - _cost_start_us) / 1000000.0
	if elapsed >= 10.0:
		var sent := int(host_peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA))
		var frames := Engine.get_process_frames() - _cost_start_frame
		_log("Host cost players=%d seconds=%.3f frames=%d cpu_frame_peak_ms=%.3f sent_bytes=%d upload_bytes_s=%.1f" %
			[_bodies.size(), elapsed, frames, _cost_peak_ms, sent, sent / elapsed])
		host_cost_sampled.emit(sent)
		_cost_start_us = 0


func _on_attempt_failed() -> void:
	if state != State.CONNECTING:
		return
	_log("Connection attempt failed")
	if not _retry:
		_fail.call_deferred("Could not connect to the host.")
	else:
		_next_attempt = Time.get_ticks_msec() + 250


func _on_connected() -> void:
	if state != State.CONNECTING:
		return
	state = State.REGISTERING
	_local_peer = multiplayer.get_unique_id()
	_links[SERVER] = LinkStats.new()
	_log("Connected peer=%d host=1" % _local_peer)
	_rpc_log("register_player", "send", SERVER)
	register_player.rpc_id(SERVER, _slot, _display_name, Preferences.requested_color, Preferences.join_look())


func _on_peer_connected(id: int) -> void:
	_log("Peer connected id=%d" % id)
	var transport := _wire as ENetMultiplayerPeer
	if transport:
		var link := transport.get_peer(id)
		if link:
			# The short timeout is for a before-host handshake only. Restore ENet's
			# connected defaults before a peer synchronously constructs the world.
			link.set_timeout(0, 0, 0)


@rpc("any_peer", "call_remote", "reliable")
func register_player(slot: int, display_name: String, preferred := 0, appearance := {}) -> void:
	var sender := multiplayer.get_remote_sender_id()
	_rpc_log("register_player", "receive", sender)
	if state != State.HOST or _bodies.has(sender):
		return
	var key := "local-%d" % slot
	var denial := ""
	if online:
		var peer := _wire as SteamPeer
		var account := peer.account_for_peer(sender)
		key = str(account)
		if account <= 0:
			denial = "Steam could not identify your account."
		elif _players.has_node(key):
			denial = "That Steam account is already in the world."
		else:
			slot = _online_slot(key)
			if slot == 0:
				denial = "The world is full."
	elif not Slots.contains_slot(slot) or _players.has_node(key):
		denial = "That player number is unavailable. Use Join Local for the next free player."
	if not denial.is_empty():
		_rpc_log("registration_denied", "send", sender)
		registration_denied.rpc_id(sender, denial)
		return
	_links[sender] = LinkStats.new()
	_spawn_player(sender, key, slot, display_name, preferred, appearance)
	_rpc_log("registration_accepted", "send", sender)
	registration_accepted.rpc_id(sender, registry.drop_ops, registry.changes, gathering.snapshot(false), evening.data,welcome_active(),Build.Ground.pins,_cards)
	_send_farm(sender)
	combat.sync_peer(sender)
	critters.sync_peer(sender)
	memories.sync_peer(sender)
	whales.sync_peer(sender)
	stag.sync_peer(sender)
	migration.sync_peer(sender)


@rpc("authority", "call_remote", "reliable")
func registration_accepted(drops: Array, changes: Dictionary, harvest: Dictionary, story: Dictionary, speaking := false, terrain_pins := {}, cards := {}) -> void:
	_rpc_log("registration_accepted", "receive", SERVER)
	if state == State.REGISTERING:
		# Timestamp the snapshot on receipt. Building the village can take
		# longer than a banjo note, and the host keeps playing meanwhile.
		var received_at := Time.get_ticks_msec()
		for id: int in cards:
			_receive_card(id,cards[id])
		Build.Ground.set_deeds(story.town.claims)
		Build.Ground.pins = terrain_pins
		var loaded := WorldRegistry.new()
		if not loaded.load_layers(WorldRegistry.ROOT, drops) or not loaded.restore(changes):
			_fail.call_deferred(loaded.failure)
			return
		registry = loaded
		gathering = Gathering.new()
		gathering.restore(harvest)
		evening = Evening.new()
		evening.data = story
		registry.town = story.town
		welcome_live = speaking
		registry.fixture_positions = story.get("fixture_positions",{})
		registry.fixture_stage = int(story.index)
		gathering.habitat = registry
		_clock_offset = gathering.play_seconds - received_at / 1000.0
		_log("World registry joined objects=%d drops=%d changes=%d" % [registry.objects.size(), drops.size(), changes.size()])
		state = State.CLIENT
		_next_ping = Time.get_ticks_msec() + 10000
		_log("Joined world peer=%d" % _local_peer)
		joined.emit()
		_client_joined_at = Time.get_ticks_msec()


func _apply_object(event: Dictionary) -> void:
	registry.apply_event(event)
	if event.verb=="piece_removed":
		gathering.farm.plots.erase(event.target)
	if event.details.has("stockpile"):
		gathering.stockpile.assign(event.details.stockpile)


const FenceLine = preload("res://world/fence_line.gd")

func draw_fence(start: Vector2, finish: Vector2) -> void:
	if state == State.CLIENT:
		request_fence_run.rpc_id(SERVER,start,finish)
	elif state == State.HOST:
		_place_fence_run(SERVER,start,finish)

@rpc("any_peer","call_remote","reliable")
func request_fence_run(start: Vector2, finish: Vector2) -> void:
	if state==State.HOST:
		_place_fence_run(multiplayer.get_remote_sender_id(),start,finish)

func _place_fence_run(peer: int, start: Vector2, finish: Vector2) -> void:
	if combat.is_down(peer):
		return
	if not _motion.has(peer) or not _bodies.has(peer) or not start.is_finite() or not finish.is_finite():
		return
	var origin: Vector3 = _bodies[peer].position if peer==SERVER else _motion[peer].position
	if maxf(start.distance_to(FenceLine.flat(origin)),finish.distance_to(FenceLine.flat(origin)))>Build.REACH+1.1:
		_build_reason(peer,"Move closer")
		return
	var actor: String = _bodies[peer].stable_id
	var plans := FenceLine.plans(start,finish,registry,int(evening.data.index)==2)
	var players := []
	for id: int in _motion:
		players.append(_bodies[id].position if id==SERVER else _motion[id].position)
	var reason := FenceLine.check(plans,registry,gathering,origin,players,actor)
	if reason!="":
		_build_reason(peer,reason)
		return
	var segments := []
	var pile: Dictionary = gathering.stockpile.duplicate()
	for plan: Dictionary in plans:
		plan.erase("error")
		var cost: Dictionary = Build.catalog.pieces.fence.cost
		plan.merge({"kind":"building","builder":actor,"paid":cost.duplicate(),"open":false})
		var id := "p-"+Crypto.new().generate_random_bytes(12).hex_encode()
		var row := registry.event_for(actor,id,{"op":"add","fields":plan})
		if row.is_empty():
			return
		row.verb = "piece_placed"
		row.details.piece = "fence"
		segments.append(row)
		pile = Build.balance(pile,cost,false)
	segments.back().details.stockpile = pile
	var batch: Dictionary = segments[0].duplicate(true)
	batch.verb = "fence_run_placed"
	batch.details = {"piece":"fence","segments":segments,"stockpile":pile,"sector":segments[0].details.sector}
	_commit_object(batch)

func build(action: String, piece: String, aim: Vector3, turn: float, target: String, normal := Vector3.UP) -> void:
	if state == State.HOST:
		_handle_build(SERVER, action, piece, aim, turn, target, normal)
	elif state == State.CLIENT:
		request_build.rpc_id(SERVER, action, piece, aim, turn, target, normal)


@rpc("any_peer", "call_remote", "reliable")
func request_build(action: String, piece: String, aim: Vector3, turn: float, target: String, normal: Vector3) -> void:
	if state == State.HOST:
		_handle_build(multiplayer.get_remote_sender_id(), action, piece, aim, turn, target, normal)


@rpc("authority", "call_remote", "reliable")
func building_denied(reason: String) -> void:
	build_hint.emit(reason)


func _handle_build(peer: int, action: String, piece: String, aim: Vector3, turn: float, target: String, normal: Vector3) -> void:
	if combat.is_down(peer):
		return
	if not _motion.has(peer) or not _bodies.has(peer) or target.length() > 80 or not aim.is_finite() or not is_finite(turn) or absf(turn) > TAU + 0.01:
		return
	var positions := []
	for id: int in _motion:
		positions.append(_bodies[id].position if id == SERVER else _motion[id].position)
	var origin: Vector3 = _bodies[peer].position if peer == SERVER else _motion[peer].position
	var actor: String = _bodies[peer].stable_id
	var anchor: Dictionary = registry.objects.get(target,{})
	var event := {}
	var reason := ""
	if action=="place" and piece=="gate" and anchor.get("piece")=="fence":
		if origin.distance_to(Build.point(anchor))>Build.REACH or registry.changes.get(target,{}).get("op")!="add":
			return
		var gate := FenceLine.upgrade(anchor)
		var dependent := _supported_item(target)
		reason = "Pick up the %s first"%dependent if dependent!="" else Build.validate(gate,registry,gathering,origin,positions,false,actor,target)
		if reason=="":
			var paid: Dictionary = Build.catalog.pieces.gate.cost
			var fields := {"piece":"gate","paid":paid,"builder":actor,"open":false,"yaw":gate.yaw}
			if gate.has("rise"):
				fields.rise = gate.rise
			event = registry.event_for(actor,target,{"op":"change","fields":fields})
			if not event.is_empty():
				event.verb = "piece_placed"
				event.details.replaced = "fence"
				event.details.refund = anchor.paid
				event.details.stockpile = Build.balance(Build.balance(gathering.stockpile,anchor.paid,true),paid,false)
	elif action == "place":
		if not Build.catalog.pieces.has(piece):
			return
		var snapped := lantern_snap(piece,aim)
		if origin.distance_to(snapped if snapped.is_finite() else aim) > Build.REACH+2:
			return
		if not snapped.is_finite() and not Build.is_item(piece) and not target.is_empty() and (anchor.get("kind") != "building" or Build.point(anchor).distance_to(aim) > 4.5):
			return
		var space := _players.get_world_3d().direct_space_state
		var plan := placement_plan(piece,aim,turn,target,normal,space)
		reason = Build.validate(plan,registry,gathering,origin,positions,road_permit(plan),actor)
		if reason.is_empty():
			plan.erase("error")
			var cost: Dictionary = Build.catalog.pieces[piece].cost
			plan.merge({"kind":"building","builder":actor,"paid":cost.duplicate(),"open":false})
			var id := "p-" + Crypto.new().generate_random_bytes(12).hex_encode()
			event = registry.event_for(actor,id,{"op":"add","fields":plan})
			if not event.is_empty():
				event.verb = "piece_placed"
				event.details.stockpile = Build.balance(gathering.stockpile,cost,false)
	elif anchor.get("kind") == "building" and origin.distance_to(Build.point(anchor)) <= Build.REACH:
		if action == "remove":
			var ownership := Morning.build_reason(registry.town,Build.bounds(anchor),actor,true)
			if ownership != "":
				_build_reason(peer,ownership)
				return
		piece = anchor.piece
		var dependent := _supported_item(target) if action in ["remove", "door"] else ""
		if dependent != "":
			reason = "Pick up the %s first" % dependent
		elif action == "remove" and registry.changes.get(target,{}).get("op") == "add":
			event = registry.event_for(actor,target,{"op":"remove"})
			event.verb = "piece_removed"
			event.details.stockpile = Build.balance(gathering.stockpile,anchor.paid,true)
			event.details.paid = anchor.paid
		elif action == "door" and piece in ["door", "gate"] and origin.distance_to(Build.point(anchor)) <= 3.2:
			var next := anchor.duplicate()
			next.open = not anchor.open
			for body: Vector3 in positions:
				if Build.touches_player(next,body):
					reason = "Player in the way"
			if reason.is_empty() and piece == "gate":
				var gate := _players.get_parent().get_node("Objects").get_node_or_null(NodePath(target)) as CollisionObject3D
				if gate:
					var exclude: Array[RID] = [gate.get_rid()]
					reason = Placement.physical_clearance(next, _players.get_world_3d().direct_space_state, registry, exclude)
			if reason.is_empty():
				event = registry.event_for(actor,target,{"op":"change","fields":{"open":next.open}})
				event.verb = piece + ("_opened" if next.open else "_closed")
	if not event.is_empty():
		event.details.piece = piece
		_commit_object(event)
	elif not reason.is_empty():
		_log("Build check %s actor=%s piece=%s aim=%s: %s" % [action,actor,piece,aim,reason])
		if reason == "Build in the village" and piece == "lantern" and evening.sites_ready() and int(evening.data.index) == 3:
			evening.apply({"verb":"lantern_missed","actor":actor,"target":"","pos":[aim.x,aim.y,aim.z],
				"details":{"piece":"lantern","sector":registry.sector_at(aim).get("number",0)}},
				registry,evening_roster(),gathering.play_seconds)
			if not evening.rows.is_empty():
				_publish_evening()
		_build_reason(peer, reason)

func _build_reason(peer: int, reason: String) -> void:
	if peer == SERVER:
		build_hint.emit(reason)
	else:
		building_denied.rpc_id(peer, reason)


func _supported_item(target: String) -> String:
	var anchor: Dictionary = registry.objects[target]
	for id: String in registry.nearby(Build.point(anchor)):
		var item: Dictionary = registry.objects[id]
		if item.get("supports", []).has(target):
			return Build.catalog.pieces[item.piece].label.to_lower()
	return ""

func _clear_of_geometry(p: Vector3, mask: int) -> bool:
	if not _clearance_probe:
		_clearance_probe = PhysicsShapeQueryParameters3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.26
		capsule.height = 1.56
		_clearance_probe.shape = capsule
	_clearance_probe.collision_mask = mask
	_clearance_probe.transform.origin = p
	return _players.get_world_3d().direct_space_state.intersect_shape(_clearance_probe,1).is_empty()


func _inside_timber(p: Vector3) -> bool:
	for id: String in registry.nearby(p):
		var r: Dictionary = registry.objects[id]
		if r.kind == "building" and Build.touches_player(r,p):
			return true
	return false


func _safe_start(p: Vector3, embedded := false) -> Vector3:
	if not embedded and not _inside_timber(p):
		return p
	for radius in range(1,12):
		for step in 16:
			var test := p + Vector3.RIGHT.rotated(Vector3.UP,TAU*step/16)*radius*0.6
			test.y = Build.Ground.height_at(test.x,test.z)+0.93
			if not _inside_timber(test) and _clear_of_geometry(test,1):
				return test
	return Vector3(0,0.94,2.2)


func apply_hit(target_peer: int, amount: float, source_id: String, kind: String) -> bool:
	return combat.apply_hit(target_peer,amount,source_id,kind)

func damage_critter(critter_id: String, amount: float, attacker_peer: int, kind: String, light := 0) -> bool:
	return state == State.HOST and critters.damage(critter_id,amount,attacker_peer,kind,light)

func parry_window(critter_id: String) -> bool:
	return state == State.HOST and critters.parry_window(critter_id)

func stagger_critter(critter_id: String, seconds: float) -> bool:
	return state == State.HOST and critters.stagger_critter(critter_id,seconds)

func spend_stamina(peer: int, action: String) -> bool:
	return combat.spend(peer,action)

func can_spend_stamina(peer: int, action: String) -> bool:
	return combat.can_spend(peer,action)

func set_respawn_at(peer: int, at: Vector3) -> bool:
	return combat.set_respawn_at(peer,at)

func combat_floor(peer: int, at: Vector3) -> Vector3:
	var floor := Vector3(at.x,Build.Ground.height_at(at.x,at.z),at.z)
	var from := at
	var query := PhysicsRayQueryParameters3D.create(from,floor-Vector3.UP*Movement.HALF_HEIGHT,1,[_bodies[peer].get_rid()])
	var hit := _players.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		floor = hit.position
	return floor+Vector3.UP*Movement.HALF_HEIGHT

func combat_relocate(peer: int, at: Vector3, yaw: float) -> void:
	var motion := MotionState.new(at,Time.get_ticks_msec())
	motion.yaw = yaw
	_motion[peer] = motion

func gather(id: String, pickup := false) -> bool:
	if state == State.HOST:
		return _accept_gather(SERVER,id,pickup)
	if state == State.CLIENT:
		var ticket := -1 if pickup else combat.predict("gather")
		if not pickup and ticket<0:
			return false
		request_gather.rpc_id(SERVER,id,pickup,ticket)
		return true
	return false

@rpc("any_peer", "call_remote", "reliable")
func request_gather(id: String, pickup: bool, ticket: int) -> void:
	if state == State.HOST:
		_accept_gather(multiplayer.get_remote_sender_id(),id,pickup,ticket)

func _accept_gather(peer: int, id: String, pickup: bool, ticket := -1) -> bool:
	if not _motion.has(peer) or not _bodies.has(peer):
		return false
	if combat.is_down(peer) or (not pickup and combat.is_staggered(peer)) or id.length()>80:
		combat.gather_result(peer,ticket,false)
		return false
	var body: CharacterBody3D = _bodies[peer]
	var origin: Vector3 = body.position if peer == SERVER else _motion[peer].position
	var now := Time.get_ticks_msec()
	var record: Dictionary = registry.objects.get(id, {})
	var row := gathering.pickup_event(body.stable_id,origin,id,record) if pickup else gathering.hit_event(body.stable_id,origin,id,record,now)
	if row.is_empty():
		combat.gather_result(peer,ticket,false)
		return false
	var dependent := _supported_item(id)
	if dependent!="":
		_build_reason(peer,"Pick up the %s first" % dependent)
		combat.gather_result(peer,ticket,false)
		return false
	if not pickup and not combat.can_spend(peer,"gather"):
		combat.gather_result(peer,ticket,false,true)
		return false
	if pickup and _world.combat.drop_collected:
		row.details.carried = true
		row.details.total = gathering.stockpile[row.details.material]
	var accepted := _publish_gather(row,now)
	if not pickup:
		combat.gather_result(peer,ticket,accepted)
	return accepted

func _publish_gather(row: Dictionary, now := -1) -> bool:
	if _world.events.write(row):
		gathering.apply_event(row, now)
		if row.details.get("carried",false):
			_world.combat.add(row.actor,{"id":row.details.material,"kind":"loose_pickup","count":row.details.amount})
		for peer: int in _links:
			gather_changed.rpc_id(peer, row)
		gather_event.emit(row)
		_advance_evening(row)
		return true
	return false


@rpc("authority", "call_remote", "reliable")
func gather_changed(row: Dictionary) -> void:
	if state == State.CLIENT:
		gathering.apply_event(row)
		gather_event.emit(row)


# Host-only entry point for validated gameplay actions. Every observer receives the
# same timestamped row that was flushed to the world's event log.
func change_world_object(actor: String, id: String, edit: Dictionary) -> bool:
	if state != State.HOST or (actor != "world" and not _world.players.has(actor)):
		return false
	var event := registry.event_for(actor, id, edit)
	return _commit_object(event)


func _commit_object(event: Dictionary) -> bool:
	if event.is_empty() or not _world.events.write(event):
		return false
	_apply_object(event)
	for peer_id: int in _links:
		_rpc_log("world_object_changed", "send", peer_id)
		world_object_changed.rpc_id(peer_id, event)
	for row: Dictionary in event.details.get("segments",[event]):
		object_event.emit(row)
		_advance_evening(row)
	return true


@rpc("authority", "call_remote", "reliable")
func world_object_changed(event: Dictionary) -> void:
	if state == State.CLIENT:
		_rpc_log("world_object_changed", "receive", SERVER)
		_apply_object(event)
		for row: Dictionary in event.details.get("segments",[event]):
			object_event.emit(row)


@rpc("authority", "call_remote", "reliable")
func registration_denied(reason: String) -> void:
	_rpc_log("registration_denied", "receive", SERVER)
	if state == State.REGISTERING:
		_fail.call_deferred(reason)


func _online_slot(key: String, default_slot := 0) -> int:
	var free := range(1, Slots.count() + 1)
	for body in _bodies.values():
		free.erase(body.slot)
	var preferred := int(_world.players.get(key, {}).get("slot", default_slot))
	if free.has(preferred):
		return preferred
	return 0 if free.is_empty() else free[0]


signal card_changed(peer: int)
const BodyShape = preload("res://characters/appearance.gd")
var _cards := {}
const Projects = preload("res://world/evening/projects.gd")
const Days = preload("res://world/evening/story_days.gd")
const Opening = preload("res://world/evening/opening.gd")
const Gear = preload("res://world/gear.gd")
signal mastery_notice(words: String, seconds: float)


func select_gear(kind: String, pick: Dictionary) -> void:
	if state == State.HOST:
		_choose_gear(SERVER, kind, pick)
	elif state == State.CLIENT:
		request_gear.rpc_id(SERVER, kind, pick)


@rpc("any_peer","call_remote","reliable")
func request_gear(kind: String, pick: Dictionary) -> void:
	if state == State.HOST:
		_choose_gear(multiplayer.get_remote_sender_id(), kind, pick)


func _choose_gear(peer: int, kind: String, pick: Dictionary) -> void:
	if not _motion.has(peer) or not _bodies.has(peer) or combat.is_down(peer):
		return
	var body = _bodies[peer]
	var at: Vector3 = body.position if peer == SERVER else _motion[peer].position
	if Days.waiting_for_blade(evening.data.town,body.stable_id) or Opening.locked(evening.data.town) or not Gear.choose(body.gear, at, kind, pick):
		return
	body.apply_gear(body.gear)
	_capture(body)
	_world.events.append(body.stable_id, "gear_equipped", kind, [at.x,at.y,at.z], {"pick":body.gear.pick if kind == "sword" else {}})
	for id: int in _links:
		gear_update.rpc_id(id, peer, body.gear)
	_world.save("gear rack")


@rpc("authority","call_remote","reliable")
func gear_update(peer: int, record: Dictionary) -> void:
	if _cards.has(peer):
		_cards[peer].gear = record
	if _bodies.has(peer):
		_bodies[peer].apply_gear(record)


func landed_hit(peer: int, kind: String) -> void:
	if state != State.HOST or not _bodies.has(peer):
		return
	var body = _bodies[peer]
	if kind != body.gear.kind:
		return
	var words := Gear.landed(body.gear, kind)
	if peer == SERVER:
		receive_mastery(kind, body.gear.hits[kind], words)
	else:
		receive_mastery.rpc_id(peer, kind, body.gear.hits[kind], words)


@rpc("authority","call_remote","reliable")
func receive_mastery(kind: String, hits: int, words: String) -> void:
	if _bodies.has(_local_peer):
		_bodies[_local_peer].gear.hits[kind] = hits
	if not words.is_empty():
		mastery_notice.emit(words, 2.5)


func _choose_color(preferred: int, except_peer: int, saved_color := 0) -> int:
	var taken := []
	for id: int in _bodies:
		if id!=except_peer:
			taken.append(Slots.color_index(_bodies[id].color.to_html(false)))
	if Slots.contains_slot(saved_color) and not taken.has(saved_color):
		return saved_color
	return Slots.available_color(preferred,taken)

func _spawn_player(id: int, stable_id: String, slot: int, display_name: String, preferred := 0, appearance := {}) -> void:
	var label := display_name.strip_edges().replace("\n", " ").replace("\r", " ").left(24)
	if label.is_empty():
		label = "Player %d" % slot
	var pose := _world.spawn_pose(stable_id, slot, registry)
	var start := Vector3(pose.x, pose.y, pose.z)
	start = _safe_start(start)
	var saved: Dictionary = _world.players.get(stable_id, {})
	preferred = preferred if Slots.contains_slot(preferred) else 0
	var previous := Slots.color_index(saved.get("color",""))
	var wanted := preferred if Slots.contains_slot(preferred) else slot
	if preferred != 0 and saved.get("preferred", -1) != preferred:
		previous = 0
	var shade := _choose_color(wanted, id, previous)
	var source: Variant = appearance.get("value",{})
	if appearance.get("requested",false)!=true and saved.has("look"):
		source = saved.look
	var look := BodyShape.clean(source)
	_cards[id] = {"gear":saved.get("gear",Gear.starter()),"name":label,"shade":shade,"preferred":preferred,"look":look}
	_motion[id] = MotionState.new(start, Time.get_ticks_msec())
	_motion[id].yaw = pose.w
	_spawner.spawn({"gear":_cards[id].gear, "peer": id, "slot": slot, "stable_id": stable_id, "display_name": label, "start": start,
		"yaw":pose.w,"look":look,"preferred":preferred,"color":Slots.color_for(shade).to_html(false),
		"world_stamp":_world.created_at,"welcome":not saved.get("welcomed",false)})


func edit_card(label: String,preferred: int,look := {}) -> void:
	if state==State.HOST:
		_change_card(SERVER,label,preferred,look)
	elif state==State.CLIENT:
		request_card.rpc_id(SERVER,label,preferred,look)

@rpc("any_peer","call_remote","reliable")
func request_card(label: String,preferred: int,look := {}) -> void:
	if state==State.HOST:
		_change_card(multiplayer.get_remote_sender_id(),label,preferred,look)

func _change_card(peer: int,label: String,preferred: int,look := {}) -> void:
	if not _bodies.has(peer) or not Slots.contains_slot(preferred):
		return
	label = label.strip_edges().replace("\n"," ").replace("\r"," ").left(24)
	if label.is_empty():
		return
	# A complete conventional card replaces the studio recipe. Partial
	# edits (name, shade or height) must retain the equipped outfit.
	var merged: Dictionary = _bodies[peer].look.merged(look,true)
	if look.has("hair") and not look.has("outfit"):
		merged.erase("outfit")
	var shape := BodyShape.clean(merged)
	var card := {"gear":_bodies[peer].gear,"look":shape,"name":label,"shade":_choose_color(preferred,peer),"preferred":preferred}
	_receive_card(peer,card)
	for id: int in _links:
		card_update.rpc_id(id,peer,card)
	var body: Node = _bodies[peer]
	_capture(body)
	_player_event(body,"player_card_changed")
	_world.save("player card")

@rpc("authority","call_remote","reliable")
func card_update(id: int,card: Dictionary) -> void:
	_receive_card(id,card)

func _receive_card(id: int,card: Dictionary) -> void:
	_cards[id] = card
	if _bodies.has(id):
		_bodies[id].apply_gear(card.gear)
		_bodies[id].apply_card(card.name,card.shade,card.preferred,card.get("look",{}))
		card_changed.emit(id)

func _make_body(data: Variant) -> Node:
	var body := PLAYER.instantiate()
	body.configure(data)
	return body


func _body_entered(body: Node) -> void:
	_bodies[body.peer_id] = body
	combat.attach_player(body)
	if state==State.HOST:
		combat._publish(body.peer_id)
	if _cards.has(body.peer_id):
		var card: Dictionary = _cards[body.peer_id]
		body.apply_gear(card.gear)
		body.apply_card(card.name,card.shade,card.preferred,card.get("look",{}))
	_log("Spawn %s peer=%d name=%s" % [body.stable_id, body.peer_id, body.player_name])
	if _world:
		evening.arrived(body.stable_id)
		_capture(body)
		_player_event(body, "player_joined")
		if body.first_visit:
			_world.save("first visit")
	player_connected.emit(body.peer_id, body.stable_id, body.player_name)


func _body_exiting(body: Node) -> void:
	_cost_start_us = 0
	_finish_player(body)
	_bodies.erase(body.peer_id)
	combat.remove_player(body.peer_id)
	critters.clear_peer(body.peer_id)
	_cards.erase(body.peer_id)
	_log("Despawn %s peer=%d name=%s" % [body.stable_id, body.peer_id, body.player_name])
	player_disconnected.emit(body.peer_id, body.stable_id, body.player_name)


func _physics_process(delta: float) -> void:
	if state not in [State.HOST, State.CLIENT] or not _bodies.has(_local_peer):
		return
	_elapsed += delta
	if _elapsed + 0.000001 < SEND_INTERVAL:
		return
	_elapsed = maxf(0.0, _elapsed - SEND_INTERVAL)
	var own: CharacterBody3D = _bodies[_local_peer]
	if state == State.CLIENT:
		_count_movement(SERVER, 1, 0)
		submit_move.rpc_id(SERVER, own.position, own.rotation.y, _links[SERVER].header(Time.get_ticks_msec()), own.motion_revision)
		return
	var own_state: MotionState = _motion[SERVER]
	if not _clear_of_geometry(own.position,8):
		own.correct_pose(_safe_start(own.position,true),own.rotation.y)
	own_state.position = own.position
	own_state.yaw = own.rotation.y
	own_state.pose_ms = Time.get_ticks_msec()
	memories.tick()
	var poses := {}
	for id: int in _motion:
		var motion: MotionState = _motion[id]
		var pose := Vector4(motion.position.x, motion.position.y, motion.position.z, motion.yaw)
		# Keep the sample time across relays. Sending an old pose again must not restart its blend.
		poses[id] = [motion.pose_ms, pose, combat.revisions.get(id,0)]
	for id: int in _motion:
		if id != SERVER:
			_count_movement(id, 0, 1)
			world_poses.rpc_id(id, poses, _links[id].header(Time.get_ticks_msec()))


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func submit_move(next: Vector3, yaw: float, timing: PackedInt64Array, revision := 0) -> void:
	var sender := multiplayer.get_remote_sender_id()
	_count_movement(sender, 1, 0)
	if state != State.HOST or not _motion.has(sender):
		return
	var motion: MotionState = _motion[sender]
	var now := Time.get_ticks_msec()
	var link := _links[sender]
	if not link.observe(timing, now):
		return
	if combat.is_down(sender) or revision!=int(combat.revisions.get(sender,0)):
		return
	if motion.accept(next, yaw, now, link.gap, timing[1], Build.ceiling_at(registry,next) if next.is_finite() and absf(next.x)<80 and absf(next.z)<80 else -INF):
		if not _clear_of_geometry(next,8):
			motion.position = _safe_start(next,true)
			correct_move.rpc_id(sender,motion.position,motion.yaw)
		_bodies[sender].receive_pose(motion.position, motion.yaw, timing[1], now)
	else:
		link.corrections += 1
		_log("Rejected move %s peer=%d proposed=%s accepted=%s" % [_bodies[sender].stable_id, sender, next, motion.position], "WARN")
		_rpc_log("correct_move", "send", sender)
		correct_move.rpc_id(sender, motion.position, motion.yaw)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func world_poses(poses: Dictionary, timing: PackedInt64Array) -> void:
	var now := Time.get_ticks_msec()
	if not _links.has(SERVER) or not _links[SERVER].observe(timing, now):
		return
	_count_movement(SERVER, 0, 1)
	for id: int in poses:
		if id != _local_peer and _bodies.has(id):
			var sample: Array = poses[id]
			if int(sample[2])!=_bodies[id].motion_revision:
				continue
			var pose: Vector4 = sample[1]
			_bodies[id].receive_pose(Vector3(pose.x, pose.y, pose.z), pose.w, sample[0], now)


@rpc("authority", "call_remote", "reliable")
func correct_move(next: Vector3, yaw: float) -> void:
	_rpc_log("correct_move", "receive", SERVER)
	if _bodies.has(_local_peer):
		_links[SERVER].corrections += 1
		_bodies[_local_peer].correct_pose(next, yaw)


func _on_peer_disconnected(id: int) -> void:
	_log("Peer disconnected id=%d" % id)
	if state == State.HOST:
		memories.forget_peer(id)
		_links.erase(id)
		if _bodies.has(id):
			_finish_player(_bodies[id])
			_bodies[id].queue_free()


func _on_server_lost() -> void:
	if state == State.CLIENT:
		_host_gone.call_deferred("Host left the world.")
	elif state == State.REGISTERING:
		_fail.call_deferred("The host disconnected while joining.")


@rpc("authority", "call_remote", "reliable")
func world_closing() -> void:
	_rpc_log("world_closing", "receive", SERVER)
	_host_gone.call_deferred("Host closed the world.")


func announce_close() -> void:
	if state != State.HOST:
		return
	var guests := multiplayer.get_peers()
	for id in guests:
		_rpc_log("world_closing", "send", id)
		world_closing.rpc_id(id)
	# Let guests see the notice and disconnect before closing the underlying sockets.
	var deadline := Time.get_ticks_msec() + 1000
	while state == State.HOST and not multiplayer.get_peers().is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _host_gone(message: String) -> void:
	if state != State.CLIENT:
		return
	_log(message)
	leave()
	host_closed.emit(message)


func _fail(reason: String) -> void:
	_log(reason, "WARN")
	leave()
	connect_failed.emit(reason)


func _drop_peer() -> void:
	_cards.clear()
	var old := multiplayer.multiplayer_peer
	if old and not old is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		old.close()
	_wire = null


# Remote bodies interpolate on the host. Persist the validated network pose, not the rendering pose.
func _capture(body: Node) -> void:
	if not _motion.has(body.peer_id):
		return
	combat.capture(body)
	var motion: MotionState = _motion[body.peer_id]
	var pos: Vector3 = body.position if body.peer_id == SERVER else motion.position
	var yaw: float = body.rotation.y if body.peer_id == SERVER else motion.yaw
	_world.players[body.stable_id] = {"name": body.player_name, "slot": body.slot, "color": body.color.to_html(false),
		"position":[pos.x,pos.y,pos.z],"yaw":yaw,"look":body.look,"preferred":body.requested_color,"welcomed":true,"gear":body.gear}


func _player_event(body: Node, verb: String) -> void:
	var record: Dictionary = _world.players[body.stable_id]
	_world.events.append(body.stable_id, verb, WorldSave.WORLD, record.position, {"name":record.name,"slot":record.slot,"color":record.color,"look":record.get("look",{})})


func _finish_player(body: Node) -> void:
	if _world and _motion.has(body.peer_id):
		_capture(body)
		_player_event(body, "player_left")
		_motion.erase(body.peer_id)


func _close_world(reason: String) -> void:
	if _world:
		for body in _bodies.values():
			_finish_player(body)
		critters.capture()
		_world.save(reason)
		memories.finish()
		_world.events.close()
		_world = null


func _exit_tree() -> void:
	_close_world("shutdown")
	if _lobbies:
		_lobbies.reset()
	if online:
		_drop_peer()


func leave() -> void:
	_close_world("host_quit")
	migration.reset()
	stag.reset()
	whales.reset()
	memories.reset()
	combat.reset()
	critters.reset()
	Build.Ground.set_deeds({})
	Build.Ground.pins = {}
	_host_lease.stop()
	_fresh_requested = false
	registry = null
	gathering = null
	if _lobbies:
		_lobbies.reset()
	if state != State.IDLE:
		_log("Disconnect local peer=%d" % _local_peer)
	state = State.IDLE
	online = false
	_local_peer = 0
	_elapsed = 0.0
	_drop_peer()
	_movement_counts.clear()
	_links.clear()
	_motion.clear()
	_talk_time.clear()
	_evening_retry_at = 0.0
	evening = Evening.new()
	if is_instance_valid(_players):
		for body in _players.get_children():
			_players.remove_child(body)
			body.queue_free()
	_bodies.clear()

func evening_roster() -> Array:
	var roster := []
	for body in _bodies.values():
		roster.append(body.stable_id)
	return roster

# Both the build preview and the host use the same road-marker plan.
const RoadPost = preload("res://world/evening/road_post.gd")
const LANTERN_SNAP := 6.0

func lantern_snap(piece: String, aim: Vector3) -> Vector3:
	if piece not in ["lantern","hanging_lantern"] or not evening or not evening.sites_ready() or int(evening.data.get("index",0)) != 3:
		return Vector3.INF
	var markers: Array = evening.road()
	var lit: Array = evening.data.get("lit",[])
	var best := -1
	var nearest := LANTERN_SNAP
	for i in markers.size():
		if lit.has(i):
			continue
		var m := Vector2(markers[i][0],markers[i][1])
		var d := m.distance_to(Vector2(aim.x,aim.z))
		if d < nearest or (best < 0 and d == nearest):
			nearest = d
			best = i
	if best < 0:
		return Vector3.INF
	if piece == "hanging_lantern":
		return RoadPost.mount(markers[best])
	var center := Vector2(markers[best][0],markers[best][1])
	var dir := Vector2(aim.x,aim.z)-center
	dir = Vector2.RIGHT if dir.length() < .2 else dir.normalized()
	var spot := center+dir
	return Vector3(spot.x,Build.Ground.height_at(spot.x,spot.y),spot.y)

func placement_plan(piece: String, aim: Vector3, turn: float, target: String, normal: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var snapped := lantern_snap(piece,aim)
	if snapped.is_finite():
		if piece == "hanging_lantern":
			return {"piece":piece,"pos":[snapped.x,snapped.y,snapped.z],"yaw":0.0,"level":0,"supports":[],"error":""}
		return Placement.resolve(piece,snapped,turn,"",Vector3.UP,registry,space)
	return Placement.resolve(piece,aim,turn,target,normal,registry,space)

func road_permit(plan: Dictionary) -> bool:
	if not evening.sites_ready():
		return false
	var at := Build.point(plan)
	if plan.piece == "hanging_lantern" and int(evening.data.index) == 3:
		return lantern_snap(plan.piece,at).is_equal_approx(at)
	return plan.piece == "lantern" and int(evening.data.index) >= 3 and Evening.Home.marker_index(
		at, evening.road(), Evening.chain.marker_radius) >= 0

# A test showing must leave both natural windows and other previews free.
func can_preview_wonder() -> bool:
	if state != State.HOST or not evening or not Preferences.testing_enabled() or whales.watching:
		return false
	if whales.elapsed() >= 0.0 or stag.elapsed() >= 0.0 or migration.elapsed() >= 0.0:
		return false
	var clock := evening_time()
	var town: Dictionary = evening.data.town
	return whales.room_for_preview(town, clock) and stag.room_for_preview(town, clock) and migration.room_for_preview(town, clock)


func evening_time() -> float:
	return gathering.play_seconds if state == State.HOST else Time.get_ticks_msec()/1000.0 + _clock_offset

@rpc("authority","call_remote","reliable")
func music_clock(now: float) -> void:
	_clock_offset = now - Time.get_ticks_msec()/1000.0

# Host and prompt use the same live, reachable rock. Never prefer
# petting Baxter to an available mining interaction.
func _mining_rock(at: Vector3) -> Vector2:
	if not gathering or not registry:
		return Vector2.INF
	var key := gathering.closest(registry.objects,at,registry.nearby(at))
	var obj: Dictionary = registry.objects.get(key,{})
	if obj.get("kind")=="boulder":
		return Vector2(obj.pos[0],obj.pos[2])
	return Vector2.INF

func nearby_speaker(at: Vector3, identity := "") -> String:
	if not evening.sites_ready():
		return ""
	if identity.is_empty() and _bodies.has(_local_peer):
		identity = _bodies[_local_peer].stable_id
	if Days.at_bed(self,at,identity):
		return "bed"
	var task := Projects.near(evening.data.town,at,identity)
	if not task.is_empty():
		return task
	var closest := ""
	var distance := 2.9
	for who: String in ["bramble","clem","board"]:
		if who == "clem" and (not evening.data.flags.has("clem_present") or evening_time() < float(evening.data.flags.duet_at)):
			continue
		var site := evening.position_of(who)
		if site.is_empty():
			continue
		if who != "board" and evening.data.town.welcomed:
			# A16: Bramble and Clem keep a day/night rhythm after the welcome.
			var spot: Vector2 = Nights.live(who, evening, registry, evening_time()).pos
			site = [spot.x, spot.y]
		var p := Evening.Home.point(site) + Vector3.UP*.9
		var gap := at.distance_to(p)
		if gap < distance:
			closest = who
			distance = gap
	if evening.data.town.welcomed:
		if identity.is_empty() and _bodies.has(_local_peer):
			identity = _bodies[_local_peer].stable_id
		var town: Dictionary = evening.data.town
		var sites := {"mayor":Morning.mayor_at(town,evening_time())}
		if not town.dog.is_empty() and not _mining_rock(at).is_finite():
			sites["baxter"] = Morning.dog_at(town.dog,evening_time())
		if not town.claims.has(identity):
			var plots := Morning.plots(town)
			for id: String in plots:
				var edges: Array = plots[id]
				if Vector2(at.x,at.z).distance_to(Morning.marker(edges)) <= 3 and Morning.free_plot(town,edges,registry):
					sites["flag-"+id] = Morning.marker(edges)
		for id: String in sites:
			var gap := at.distance_to(Morning.ground(sites[id])+Vector3.UP*.65)
			if gap < distance:
				closest = id
				distance = gap
	return closest

func converse(who: String, request := "") -> void:
	if state == State.HOST:
		_talk(SERVER,who,request)
	elif state == State.CLIENT:
		ask_speaker.rpc_id(SERVER,who,request)

@rpc("any_peer","call_remote","reliable")
func ask_speaker(who: String, request: String) -> void:
	if state == State.HOST:
		_talk(multiplayer.get_remote_sender_id(),who,request)

func _talk(peer: int, who: String, request: String) -> void:
	if combat.is_down(peer):
		return
	if not _motion.has(peer) or not _bodies.has(peer) or who.length()>60 or request.length() > 64:
		return
	var body = _bodies[peer]
	var p: Vector3 = body.position if peer == SERVER else _motion[peer].position
	var now := Time.get_ticks_msec()
	if who.is_empty() or nearby_speaker(p,body.stable_id) != who or (now < int(_talk_time.get(peer,0)) and not (who=="job-wall" and request=="cancel")):
		return
	_talk_time[peer] = now + 450
	if who.begins_with("job-"):
		Projects.use(self,body.stable_id,p,who,request)
		return
	if who=="bed":
		Days.put_to_bed(self,body.stable_id,p)
		_publish_evening()
		return
	if who.begins_with("flag-"):
		if Morning.claim(evening,registry,body.stable_id,body.player_name,who.trim_prefix("flag-"),p):
			_publish_evening()
		return
	if who in ["mayor","baxter"]:
		var town: Dictionary = evening.data.town
		if who == "baxter":
			if gathering.play_seconds < float(town.dog.get("pet_end",0)):
				return
			var here := Morning.dog_at(town.dog,gathering.play_seconds)
			town.dog.from = [here.x,here.y]
			town.dog.to = town.dog.from.duplicate()
			town.dog.start = gathering.play_seconds
			town.dog.end = gathering.play_seconds
			town.dog.pet_pose = "PettedSitting" if town.dog.resting else "PettedStanding"
			town.dog.pet_end = gathering.play_seconds+6.67
		else:
			var person: Dictionary = evening.arrived(body.stable_id)
			var today := int(Time.get_unix_time_from_system())
			var last := int(person.get("mayor_last",0))
			var count := int(person.get("mayor_talks",0))
			var line: String = Morning.catalog.returning if last>0 and today-last>=172800 else Morning.catalog.idle[count%2]
			evening._say("mayor",[line],{"name":body.player_name,"color":body.color.to_html(false)})
			person.mayor_last = today
			person.mayor_talks = count+1
		evening._log(body.stable_id,"dog_petted" if who=="baxter" else "villager_talked",who,[p.x,p.y,p.z],registry.sector_at(p).get("number",1))
		_publish_evening()
		return
	evening.talk(who,body.stable_id,body.player_name,evening_roster(),[p.x,p.y,p.z],
		registry.sector_at(p).get("number",1),gathering.play_seconds,request)
	for line: Dictionary in evening.speech:
		if line.get("addressee","")==body.player_name:
			line.color = body.color.to_html(false)
	_publish_evening()

func _advance_evening(row: Dictionary) -> void:
	if not evening.sites_ready():
		if row.verb == "piece_removed":
			var former := registry.fixture_positions
			var ready := evening.configure_sites(registry)
			if ready:
				evening.recheck(registry,row.actor,evening_roster(),gathering.play_seconds,row.pos,row.details.sector)
			if former != registry.fixture_positions:
				_publish_evening()
		return
	evening.apply(row,registry,evening_roster(),gathering.play_seconds)
	if not evening.rows.is_empty():
		_publish_evening()

func _publish_evening() -> void:
	Days.sync(evening.data,gathering.play_seconds)
	Morning.schedule(evening.data,gathering.play_seconds)
	registry.fixture_stage = int(evening.data.index)
	# Commit the unlock before offering the once-only arrival to any viewer.
	if not evening.rows.is_empty() and not _world.save("mission"):
		_evening_retry_at = gathering.play_seconds + 3.0
		return
	var arrival := false
	while not evening.rows.is_empty():
		var row: Dictionary = evening.rows.front()
		if not _world.events.write(row):
			_evening_retry_at = gathering.play_seconds + 3.0
			return
		arrival = arrival or (row.verb == "scene_played" and row.target == Evening.chain.scene.id)
		if row.verb == "scene_played" and row.target == "mayor_welcome":
			welcome_live = true
		evening.rows.pop_front()
	var lines := evening.speech.duplicate()
	evening.speech.clear()
	for peer: int in _links:
		evening_update.rpc_id(peer,evening.data,lines,arrival,gathering.play_seconds,welcome_active())
	evening_changed.emit(lines,arrival)

@rpc("authority","call_remote","reliable")
func evening_update(snapshot: Dictionary, lines: Array, arrival: bool, clock: float, speaking := false) -> void:
	if state == State.CLIENT:
		evening.data = snapshot
		registry.town = snapshot.town
		welcome_live = speaking
		registry.fixture_positions = snapshot.get("fixture_positions",{})
		registry.fixture_stage = int(snapshot.index)
		music_clock(clock)
		evening_changed.emit(lines,arrival)

func welcome_active() -> bool:
	return welcome_live and evening.data.town.welcomed and evening_time()-evening.data.town.start < Morning.speech_times(evening.data.town.facts)[-1]

func _update_dog() -> void:
	var players := {}
	var mining := {}
	for id: int in _motion:
		# A departing body stays in the scene until the end of this frame.
		if not _bodies.has(id):
			continue
		var p: Vector3 = _bodies[id].position if id==SERVER else _motion[id].position
		players[_bodies[id].stable_id] = Vector2(p.x,p.z)
		var rock := _mining_rock(p)
		if rock.is_finite():
			mining[_bodies[id].stable_id] = rock
	var park := evening.position_of("park")
	if park.size() != 2:
		return
	var landing := Morning.point(park)+Vector2(.80,-1.90)
	if Morning.update_dog(evening.data.town,gathering.play_seconds,players,landing,mining):
		for peer: int in _links:
			baxter_moved.rpc_id(peer,evening.data.town.dog)

@rpc("authority","call_remote","reliable")
func baxter_moved(dog: Dictionary) -> void:
	if state == State.CLIENT:
		evening.data.town.dog = dog

var seed_choices := []

func _send_farm(peer: int) -> void:
	if not _bodies.has(peer):
		return
	var owner: String = _bodies[peer].stable_id
	var choices := Gathering.Farm.seeds(_world.combat.carried.get(owner,[]))
	if peer==SERVER:
		seed_choices = choices
	else:
		receive_farm.rpc_id(peer,gathering.farm.snapshot(),choices,gathering.stockpile,gathering.farm.now())

@rpc("authority","call_remote","reliable")
func receive_farm(snapshot: Dictionary, choices: Array, pile: Dictionary, clock: float) -> void:
	if state==State.CLIENT and gathering:
		gathering.farm.restore(snapshot)
		gathering.farm.offset = clock-Time.get_unix_time_from_system()
		gathering.stockpile.assign(pile)
		seed_choices = choices

func tend(id: String,crop: String) -> void:
	if state==State.CLIENT:
		request_crop.rpc_id(SERVER,id,crop)
	elif state==State.HOST:
		_tend(SERVER,id,crop)

@rpc("any_peer","call_remote","reliable")
func request_crop(id: String,crop: String) -> void:
	if state==State.HOST:
		_tend(multiplayer.get_remote_sender_id(),id,crop)

func _tend(peer: int,id: String,crop: String) -> void:
	if not _bodies.has(peer) or not _motion.has(peer) or combat.is_down(peer) or id.length()>80 or crop.length()>32:
		return
	var farm := gathering.farm
	var clock := farm.now()
	var origin: Vector3 = _bodies[peer].position if peer==SERVER else _motion[peer].position
	var owner: String = _bodies[peer].stable_id
	var items: Array = _world.combat.carried.get(owner,[])
	var bushes := Gathering.Farm.bushes()
	var pos: Vector3
	var plan: Dictionary
	if bushes.has(id):
		pos = bushes[id]
		if origin.distance_to(pos)>3 or clock<float(farm.picked.get(id,0)) or not Gathering.Farm.clear_site(pos,registry):
			return
		var seed: String = farm.data.crops.keys().pick_random() if randf()<float(farm.data.chance) else ""
		plan = {"verb":"bush_gathered","crop":seed}
	else:
		var bed: Dictionary = registry.objects.get(id,{})
		if bed.get("piece")!="garden_bed":
			return
		pos = Build.point(bed)
		if origin.distance_to(pos)>3:
			return
		plan = farm.action(id,crop,items,clock)
		if plan.is_empty():
			return
	var row := Gathering.Events.row(owner,plan.verb,id,[pos.x,pos.y,pos.z],{"bed":id,"crop":plan.crop,"at":clock})
	if not _world.events.write(row):
		return
	if bushes.has(id):
		farm.picked[id] = clock+Gathering.Farm.DayCycle.CYCLE
		if plan.crop!="":
			_world.combat.add(owner,{"kind":"seed","id":plan.crop,"count":1})
			_build_reason(peer,"Found a "+plan.crop+" seed")
		else:
			_build_reason(peer,"No seeds this time")
	else:
		farm.apply(id,plan,items,gathering.stockpile,clock)
	_send_farm(SERVER)
	for guest: int in _links:
		_send_farm(guest)
	_world.save(plan.verb)
