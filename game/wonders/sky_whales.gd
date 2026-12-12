extends Node3D
## A single shared passage. The saved village clock sets the route, so late
## guests see the same family without streaming movement or saving a timer.
const Flight = preload("res://wonders/whale_flight.gd")
const Pair = preload("res://wonders/whale_pair.gd")
const SkyDriver = preload("res://world/sky/sky_driver.gd")
const DAYS := 5
const PREVIEW_START := 25.0
const DWELL := 1.25
const RANGE := 165.0
const CLOUD_BASE := 54.0
const MEMORY := "wonder-sky_whales"
var net
var pair: Pair
var watching := false
var _preview_at := -INF
var _looking := 0.0
var _retry := -INF
var _seen := false
var _asked := {}


static func passage(start: float, block: int) -> float:
	# One of the three middle days of each five-day span. Never on the
	# welcome morning, never on consecutive days. Near noon for the shadow.
	var seed_ms := roundi(start * 1000.0)
	var h := ("%d/whales/%d" % [seed_ms, block]).hash()
	var day := block * DAYS + 1 + h % 3
	return start + day * SkyDriver.CYCLE + 83.0 + float((h >> 8) % 18)


static func phase(town: Dictionary, now: float) -> float:
	if not town.get("welcomed", false):
		return -1.0
	var start := float(town.start)
	var block := floori((now - start) / (DAYS * SkyDriver.CYCLE))
	if block < 0:
		return -1.0
	var t := now - passage(start, block)
	return t if t >= 0.0 and t < Flight.DURATION else -1.0


func elapsed() -> float:
	if net.state not in [net.State.HOST, net.State.CLIENT] or not net.evening:
		return -1.0
	var now: float = net.evening_time()
	if now - _preview_at < Flight.DURATION:
		return maxf(0.0, now - _preview_at)
	return phase(net.evening.data.get("town", {}), now)


static func room_for_preview(town: Dictionary, now: float) -> bool:
	# The remaining preview is shorter than a crossing. Testing both
	# endpoints protects the entire window, even across a five-day boundary.
	return phase(town, now) < 0.0 and phase(town, now + (Flight.DURATION - PREVIEW_START)) < 0.0


func preview() -> bool:
	if net.state != net.State.HOST or not Preferences.testing_enabled() or elapsed() >= 0.0:
		return false
	var now: float = net.evening_time()
	if not net.evening or not room_for_preview(net.evening.data.get("town", {}), now):
		return false
	# Start on approach. The preview neither advances time nor earns a first.
	_preview_at = now - PREVIEW_START
	for peer: int in net._links:
		sync_peer(peer)
	return true


func sync_peer(peer: int) -> void:
	if net.evening_time() - _preview_at < Flight.DURATION:
		_show_preview.rpc_id(peer, _preview_at)


@rpc("authority","call_remote","reliable")
func _show_preview(at: float) -> void:
	_preview_at = at


func reset() -> void:
	_preview_at = -INF
	watching = false
	_seen = false
	_looking = 0.0
	_retry = -INF
	_asked.clear()
	if pair:
		pair.fly(-1.0, false)
		pair.queue_free()
		pair = null


func _process(_delta: float) -> void:
	var t := elapsed()
	if t < 0.0 or watching:
		if pair and pair.visible:
			pair.fly(-1.0, false)
		return
	if not pair:
		pair = Pair.new()
		add_child(pair)
	pair.fly(t, DisplayServer.get_name() != "headless")


func _physics_process(delta: float) -> void:
	if _seen:
		return
	if not pair or not pair.visible or watching:
		_looking = 0.0
		return
	if not net.memories._card(MEMORY).is_empty():
		_seen = true
		return
	var now: float = net.evening_time()
	if now - _preview_at < Flight.DURATION or now < _retry:
		_looking = 0.0
		return
	var body = net._bodies.get(net._local_peer)
	if not body or not body.controls_enabled or body.downed or not body.orbit:
		_looking = 0.0
		return
	var camera: Camera3D = body.orbit.camera
	if not camera.current or not (_in_view(camera, pair.mother.global_position) or _in_view(camera, pair.calf.global_position)):
		_looking = 0.0
		return
	_looking += delta
	if _looking >= DWELL:
		_retry = now + 3.0
		_looking = 0.0
		if net.state == net.State.HOST:
			_witness(1)
		elif net.state == net.State.CLIENT:
			_notice.rpc_id(1)


func _in_view(camera: Camera3D, at: Vector3) -> bool:
	# The decorative clouds have no collider. Wait until the whales have
	# cleared their underside before counting a glimpse in the open sky.
	if at.y >= CLOUD_BASE:
		return false
	var eye := camera.get_camera_transform()
	var sight := at - eye.origin
	if sight.length() > RANGE or -eye.basis.z.dot(sight.normalized()) < 0.91:
		return false
	if not camera.is_position_in_frustum(at):
		return false
	var env := camera.environment
	if not env:
		env = camera.get_world_3d().environment
	if not _through_fog(env, -eye.basis.z.dot(sight)):
		return false
	var ray := PhysicsRayQueryParameters3D.create(eye.origin, at, 1 | 4 | 8)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


static func _through_fog(env: Environment, depth: float) -> bool:
	# Whisperwood can hide an animal long before it leaves the frustum.
	return not env or not env.fog_enabled or env.fog_mode != Environment.FOG_MODE_DEPTH or depth < env.fog_depth_end


@rpc("any_peer","call_remote","reliable")
func _notice() -> void:
	if net.state == net.State.HOST:
		_witness(multiplayer.get_remote_sender_id())


func _witness(peer: int) -> void:
	# A guest supplies no identity, pose, time, label or reward. Only their
	# camera direction is private. Recheck the actual world and proximity.
	if not net._bodies.has(peer) or not net._motion.has(peer) or net.combat.is_down(peer):
		return
	var now: float = net.evening_time()
	if now - _preview_at < Flight.DURATION or now < float(_asked.get(peer, -INF)):
		return
	_asked[peer] = now + 1.0
	var t := phase(net.evening.data.town, now)
	if t < 0.0 or not net.memories._card(MEMORY).is_empty():
		return
	var body = net._bodies[peer]
	var p: Vector3 = body.position if peer == 1 else net._motion[peer].position
	var a := Flight.place(t, false)
	var b := Flight.place(t, true)
	if not (_within_reach(p, a) or _within_reach(p, b)):
		return
	net._world.events.append(body.stable_id, "wonder_witnessed", "sky_whales",
		[p.x, p.y, p.z], {"flight_time":t})


static func _within_reach(eye: Vector3, animal: Vector3) -> bool:
	# Allow for camera offset and transit time, but the same animal must
	# satisfy both checks.
	return animal.y < CLOUD_BASE + 2.0 and eye.distance_to(animal) <= RANGE + 8.0
