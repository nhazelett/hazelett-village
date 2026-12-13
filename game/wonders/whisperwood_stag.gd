extends Node3D
## A single woodland guest per village. The host chooses the clearing and
## visitor. Nobody sends a path, a position or a player identity to the host.
const SkyWhales = preload("res://wonders/sky_whales.gd")
const Path = preload("res://wonders/stag_path.gd")
const Spirit = preload("res://wonders/stag_spirit.gd")
const Crouch = preload("res://wonders/stag_crouch.gd")
const Areas = preload("res://world/world_areas.gd")
const Ground = preload("res://world/ground.gd")
const MEMORY := "wonder-glowing_deer"
const WINDOW := 22.0
const BLOCK := SkyWhales.DAYS * SkyWhales.SkyDriver.CYCLE
var net
var spirit: Spirit
var visit := {}
var quiet := 0.0
var _visitor := ""
var _look := 0.0
var _retry := 0.0
var _scan := 0.0
var _posed: Node3D


static func passage(start: float, block: int) -> float:
	# The sunset on the day after the whales. Leave the welcome and
	# the other wonder their own days, including at the block boundary.
	var day := floorf((SkyWhales.passage(start, block) - start) / SkyWhales.SkyDriver.CYCLE) + 1.0
	return start + day * SkyWhales.SkyDriver.CYCLE + 274.0


static func _window(town: Dictionary, now: float) -> float:
	if not town.get("welcomed", false):
		return -1.0
	var block := floori((now - town.start) / BLOCK)
	if block < 0:
		return -1.0
	return passage(town.start, block)


static func room_for_preview(town: Dictionary, now: float) -> bool:
	var lead := SkyWhales.Flight.DURATION - SkyWhales.PREVIEW_START
	var next := _window(town, now + lead)
	return next < 0.0 or now >= next + WINDOW or now + lead < next


func elapsed() -> float:
	if visit.is_empty() or net.state not in [net.State.HOST, net.State.CLIENT]:
		return -1.0
	var t: float = net.evening_time() - visit.at
	return t if t >= 0.0 and t < Path.DURATION else -1.0


func preview() -> bool:
	if not net.can_preview_wonder() or not _eligible(1):
		return false
	var body = net._bodies[1]
	if not body.orbit or not body.controls_enabled:
		return false
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, body.orbit.yaw)
	return _begin(1, Vector2(ahead.x, ahead.z), true)


func _eligible(peer: int) -> bool:
	return net._bodies.has(peer) and net._motion.has(peer) and not net.combat.is_down(peer)


func _position(peer: int) -> Vector3:
	return net._bodies[peer].position if peer == 1 else net._motion[peer].position


func _find_guest(now: float) -> void:
	if now < _scan or net.whales.elapsed() >= 0.0:
		return
	_scan = now + 0.3
	var at := _window(net.evening.data.town, now)
	if at < 0.0 or now < at or now >= at + WINDOW or net.gathering.stag_visit.get("at", -1.0) >= at:
		return
	for peer: int in net._bodies:
		if not _eligible(peer) or (peer == 1 and net.whales.watching):
			continue
		var p := _position(peer)
		var toward := Areas.threshold - Vector2(p.x, p.z)
		if not Areas.inside(p) and toward.length() > 32.0:
			continue
		var axis := -Areas.outward
		if Areas.inside(p):
			var forward := Vector3.FORWARD.rotated(Vector3.UP, net._motion[peer].yaw)
			axis = Vector2(forward.x, forward.z)
		elif toward.length() > 1.0:
			axis = toward.normalized()
		if _begin(peer, axis, false):
			return


func _begin(peer: int, axis: Vector2, previewing: bool) -> bool:
	var p := _position(peer)
	var floor_y := Ground.height_at(p.x, p.z)
	if absf(p.y - floor_y - 0.9) > 0.38:
		return false
	var lane := _lane(Vector3(p.x, floor_y, p.z), axis)
	if lane == Vector2.ZERO:
		return false
	_visitor = net._bodies[peer].stable_id
	visit = {"at":net.evening_time(), "preview":previewing, "peer":peer, "approach":false,
		"bow":-1.0, "home":[p.x, floor_y, p.z], "axis":[lane.x, lane.y]}
	_look = 0.0
	_retry = 0.0
	_broadcast()
	return true


func _lane(home: Vector3, preferred: Vector2) -> Vector2:
	# Try the trail first, then openings between trees. Include both the
	# incoming and returning tracks, the antlers and the standing stones.
	for angle: float in [0.0, 0.42, -0.42, 0.86, -0.86, 1.45, -1.45, PI]:
		var axis := preferred.rotated(angle)
		var side := Vector2(-axis.y, axis.x)
		var prev := home.y
		var clear := true
		for i in range(1, 18):
			var d := i * 0.52
			var xy := Vector2(home.x, home.z) + axis * d
			var h := Ground.height_at(xy.x, xy.y)
			if absf(prev - h) > 0.25 or maxf(absf(xy.x), absf(xy.y)) > Ground.HALF_SIZE - 1.0 or Ground.Valley.water_scale(Vector3(xy.x,h,xy.y),h) < 1.0:
				clear = false
				break
			prev = h
			for offset: float in [0.13, -0.35, -0.78]:
				var p := xy + side * (0.12 * d + offset)
				if not net._clear_of_geometry(Vector3(p.x,h + 1.19,p.y), 4 | 8):
					clear = false
					break
			if not clear:
				break
		if clear:
			return axis
	return Vector2.ZERO


func _broadcast() -> void:
	if not visit.preview:
		var data := visit.duplicate(true)
		data.erase("peer")
		data.erase("preview")
		data.visitor = _visitor
		net.gathering.stag_visit = data
	for peer: int in net._links:
		_share.rpc_id(peer, visit)


func restore() -> void:
	var saved: Dictionary = net.gathering.stag_visit
	if saved.is_empty() or net.evening_time() - saved.at >= Path.DURATION:
		return
	visit = saved.duplicate(true)
	_visitor = visit.visitor
	visit.erase("visitor")
	visit.peer = 1 if net._bodies[1].stable_id == _visitor else 0
	visit.preview = false


func sync_peer(peer: int) -> void:
	if elapsed() < 0.0:
		return
	if net._bodies[peer].stable_id == _visitor:
		visit.peer = peer
		_broadcast()
	else:
		_share.rpc_id(peer, visit)


@rpc("authority","call_remote","reliable")
func _share(data: Dictionary) -> void:
	if data.at != visit.get("at"):
		_look = 0.0
		_retry = 0.0
	visit = data


func _near(p: Vector3) -> bool:
	var home: Array = visit.home
	return Vector2(p.x - home[0], p.z - home[2]).length() < 0.54 and absf(p.y - home[1] - 0.9) < 0.38


func _still() -> bool:
	var id := int(visit.peer)
	return _eligible(id) and net._bodies[id].stable_id == _visitor and _near(_position(id))


func _decide(t: float) -> void:
	if t < 4.4 or visit.has("startled"):
		return
	# A guest re-entering a saved visit can reclaim the same spot.
	# Continue the clock without mistaking a missing avatar for movement.
	if not net._bodies.has(visit.peer):
		return
	if not _still():
		visit.startled = t
		_broadcast()
	elif not visit.approach and Path.APPROACH <= t and t < Path.APPROACH + 0.4:
		visit.approach = true
		_broadcast()


func _physics_process(delta: float) -> void:
	if net.state not in [net.State.HOST, net.State.CLIENT] or not net._bodies.has(net._local_peer):
		return
	var t := elapsed()
	if t < 0.0:
		if net.state == net.State.HOST:
			_find_guest(net.evening_time())
		return
	if net.state == net.State.HOST and t < Path.TURN:
		_decide(t)
	if not visit.approach or visit.has("startled") or visit.peer != net._local_peer or net.whales.watching:
		return
	var body = net._bodies[visit.peer]
	if not body.orbit or not body.controls_enabled or body.downed or body.building or not _near(body.position):
		_look = 0.0
		return
	if Path.kneel(visit, t) > 0.0:
		var toward := Vector3(body.position - Path.place(visit, t))
		body.rotation.y = lerp_angle(body.rotation.y, atan2(toward.x, toward.z), 1.0 - exp(-8.0 * delta))
	if t < 10.5 or t >= Path.TURN or t < _retry:
		return
	if not _looking_at(body.orbit.camera, t):
		_look = 0.0
		return
	_look += delta
	if _look < 1.0 or t < Path.CLOSE:
		return
	var gesture: bool = visit.bow < 0.0 and t <= Path.LAST_BOW and Input.is_action_pressed("stag_crouch")
	var ready: bool = t >= (visit.bow + 2.0 if visit.bow >= 0.0 else 18.75)
	if not gesture and (not ready or visit.preview or not net.memories._card(MEMORY).is_empty()):
		return
	_retry = t + 0.2
	if net.state == net.State.HOST:
		_respond(1, gesture)
	else:
		_notice.rpc_id(1, gesture)


func _looking_at(camera: Camera3D, t: float) -> bool:
	var head := Path.place(visit, t) + Vector3.UP * 1.45
	if not camera.current or not camera.is_position_in_frustum(head):
		return false
	var eye := camera.get_camera_transform()
	if -eye.basis.z.dot(eye.origin.direction_to(head)) < 0.75:
		return false
	var ray := PhysicsRayQueryParameters3D.create(eye.origin, head, 1 | 4 | 8)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


@rpc("any_peer","call_remote","reliable")
func _notice(gesture: bool) -> void:
	if net.state == net.State.HOST:
		_respond(multiplayer.get_remote_sender_id(), gesture)


func _respond(peer: int, gesture: bool) -> void:
	var t := elapsed()
	if t < Path.CLOSE or t >= Path.TURN + 0.25 or peer != visit.peer:
		return
	if not visit.approach or visit.has("startled") or not _still():
		return
	var p := _position(peer)
	if gesture:
		if visit.bow < 0.0 and t <= Path.LAST_BOW:
			visit.bow = t
			_broadcast()
			if not visit.preview:
				net._world.events.append(_visitor, "knelt", "glowing_deer", [p.x,p.y,p.z], {})
		return
	if visit.preview or not net.memories._card(MEMORY).is_empty():
		return
	if t < (visit.bow + 2.0 if visit.bow >= 0.0 else 18.75):
		return
	net._world.events.append(_visitor, "wonder_witnessed", "glowing_deer", [p.x,p.y,p.z],
		{"home":visit.home, "axis":visit.axis, "visit_time":t, "bow":visit.bow})


func _pose(body: Node3D, weight: float) -> void:
	if is_instance_valid(_posed) and (_posed != body or weight <= 0.0):
		Crouch.apply(_posed, 0.0)
		_posed = null
	if body and weight > 0.0:
		_posed = body
		Crouch.apply(body, weight)


func _process(_delta: float) -> void:
	var t := elapsed()
	quiet = 0.0
	if t < 0.0 or net.whales.watching or not net._bodies.has(net._local_peer):
		if spirit and spirit.visible:
			spirit.show_at({}, -1.0, false)
		_pose(null, 0.0)
		return
	if not spirit:
		spirit = Spirit.new()
		add_child(spirit)
	spirit.show_at(visit, t, DisplayServer.get_name() != "headless")
	var local := net._bodies[net._local_peer] as Node3D
	var distance := local.global_position.distance_to(spirit.global_position)
	quiet = smoothstep(0.0, 1.35, t) * (1.0 - smoothstep(22.0, Path.DURATION, t))
	quiet *= 1.0 - smoothstep(12.0, 33.0, distance)
	var guest := net._bodies.get(visit.peer) as Node3D
	var crouch := Path.kneel(visit, t) if guest and _near(guest.position) and not visit.has("startled") else 0.0
	_pose(guest, crouch)


func reset() -> void:
	_pose(null, 0.0)
	visit = {}
	_visitor = ""
	_scan = 0.0
	quiet = 0.0
	if spirit:
		spirit.silence()
		spirit.queue_free()
		spirit = null
