extends Node3D
## The saved village clock owns the migration. A host can also show a
## rehearsal, which changes neither the clock nor the album.
const Whales = preload("res://wonders/sky_whales.gd")
const Flock = preload("res://wonders/firefly_flock.gd")
const Path = preload("res://wonders/firefly_path.gd")
const MEMORY := "wonder-firefly_swarm"
const CYCLE := Whales.SkyDriver.CYCLE
const SPAN := Whales.DAYS * CYCLE
const RANGE := 46.0
var net
var flock: Flock
var replay := false
var replay_time := 0.0
var _preview_at := -INF
var _watch := 0.0
var _sample := 0.0
var _seen := false
var _asked := {}


static func passage(start: float, block: int) -> float:
	# Reserve a separate evening from the crossing and the following stag
	# visit. Rotate among the remaining evenings, never the welcome day.
	var whale_day := floori((Whales.passage(start, block) - start) / CYCLE) % Whales.DAYS
	var night := 1 + (whale_day + 1) % 4
	return start + block * SPAN + night * CYCLE + Path.HOUR


static func phase(town: Dictionary, now: float) -> float:
	if not town.get("welcomed", false) or now < town.start:
		return -1.0
	var block := floori((now - town.start) / SPAN)
	var age := now - passage(town.start, block)
	return age if age >= 0.0 and age < Path.DURATION else -1.0


static func room_for_preview(town: Dictionary, now: float) -> bool:
	if not town.get("welcomed", false) or now < town.start:
		return true
	var block := floori((now - town.start) / SPAN)
	var at := passage(town.start, block)
	# The longest preview is longer than a migration. Check interval overlap.
	return now >= at + Path.DURATION or now + Whales.Flight.DURATION - Whales.PREVIEW_START < at


func elapsed() -> float:
	if net.state not in [net.State.HOST, net.State.CLIENT] or not net.evening:
		return -1.0
	var now: float = net.evening_time()
	if now - _preview_at < Path.DURATION:
		return maxf(0.0, now - _preview_at)
	return phase(net.evening.data.town, now)


func preview() -> bool:
	if not net.can_preview_wonder() or net.memories.recording():
		return false
	_preview_at = net.evening_time()
	for peer: int in net._links:
		sync_peer(peer)
	return true


func sync_peer(peer: int) -> void:
	if net.evening_time() - _preview_at < Path.DURATION:
		_preview.rpc_id(peer, _preview_at)


@rpc("authority","call_remote","reliable")
func _preview(at: float) -> void:
	_preview_at = at


func sky_time() -> float:
	# Only the watching client sees a remembered night. Actual play time,
	# the band, villagers and every other viewer continue normally.
	if replay:
		return Path.HOUR + replay_time
	if not net.whales.watching and net.evening_time() - _preview_at < Path.DURATION:
		return Path.HOUR + maxf(0.0, net.evening_time() - _preview_at)
	return -1.0


func reset() -> void:
	_preview_at = -INF
	_watch = 0.0
	_sample = 0.0
	_seen = false
	_asked.clear()
	replay = false
	if flock:
		flock.queue_free()
		flock = null


func _process(_delta: float) -> void:
	var age := elapsed()
	if age < 0.0 or net.whales.watching:
		if flock and flock.visible:
			flock.fly(-1.0)
		return
	if not flock:
		flock = Flock.new()
		add_child(flock)
	flock.fly(age)


func _physics_process(delta: float) -> void:
	if _seen or not flock or not flock.visible or net.whales.watching:
		_watch = 0.0
		return
	var t := elapsed()
	if not Path.valid_time(t) or net.evening_time() - _preview_at < Path.DURATION:
		_watch = 0.0
		return
	if not net.memories._card(MEMORY).is_empty():
		_seen = true
		return
	_sample += delta
	if _sample < 0.1:
		return
	var step := minf(0.15, _sample)
	_sample = 0.0
	var body = net._bodies.get(net._local_peer)
	if not body or not body.controls_enabled or body.downed or not body.orbit or not _in_view(body.orbit.camera):
		_watch = 0.0
		return
	_watch += step
	if _watch >= 1.35:
		_watch = 0.0
		if net.state == net.State.HOST:
			_witness(1)
		else:
			_notice.rpc_id(1)


func _in_view(camera: Camera3D) -> bool:
	# Look for several separate, unoccluded groups in the actual picture.
	# Ordinary night particles and the small duet flourish never qualify.
	if not camera.current:
		return false
	var eye := camera.get_camera_transform()
	var hits := 0
	for i in range(0, Path.COUNT, 7):
		var p := flock.centers[i]
		var offset := p - eye.origin
		if offset.length_squared() > RANGE * RANGE or -eye.basis.z.dot(offset.normalized()) < 0.86:
			continue
		if not camera.is_position_in_frustum(p):
			continue
		var ray := PhysicsRayQueryParameters3D.create(eye.origin, p, 1 | 4 | 8)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			hits += 1
			if hits >= 3:
				return true
	return false


@rpc("any_peer","call_remote","reliable")
func _notice() -> void:
	if net.state == net.State.HOST:
		_witness(multiplayer.get_remote_sender_id())


func _witness(peer: int) -> void:
	if not net._bodies.has(peer) or not net._motion.has(peer) or net.combat.is_down(peer):
		return
	var now: float = net.evening_time()
	if now - _preview_at < Path.DURATION or now < float(_asked.get(peer, -INF)):
		return
	_asked[peer] = now + 1.0
	var t := phase(net.evening.data.town, now)
	if not Path.valid_time(t) or not net.memories._card(MEMORY).is_empty():
		return
	# Guests report only a glimpse. Resolve identity, time and proximity
	# to the migration from the host's state, allowing for the camera boom.
	var body = net._bodies[peer]
	var p: Vector3 = body.position if peer == 1 else net._motion[peer].position
	var hits := 0
	for i in range(0, Path.COUNT, 7):
		if p.distance_to(Path.place(i, t)) <= RANGE + 6.0:
			hits += 1
			if hits >= 3:
				net._world.events.append(body.stable_id, "wonder_witnessed", "firefly_swarm",
					[p.x,p.y,p.z], {"migration_time":t})
				return
