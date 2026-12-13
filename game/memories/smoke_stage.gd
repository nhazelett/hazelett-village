extends Node3D
## Local-only spectator view. Nothing in a memory is submitted to the host.
## World/Players stays simulated, even while its render branch is hidden.

const Flock = preload("res://wonders/firefly_flock.gd")
const Pair = preload("res://wonders/whale_pair.gd")
const Spirit = preload("res://wonders/stag_spirit.gd")
const StagPath = preload("res://wonders/stag_path.gd")
const StagCrouch = preload("res://wonders/stag_crouch.gd")
const Duet = preload("res://memories/stage_duet.gd")
const Moments = preload("res://memories/smoke_moments.gd")
const Echo = preload("res://memories/stage_echo.gd")
const Wisps = preload("res://memories/stage_wisps.gd")
const Framing = preload("res://world/evening/scene_framing.gd")
const Ground = preload("res://world/ground.gd")
var camera := Camera3D.new()
var echoes := {}
var _wisps := Wisps.new()
var duet: Duet
var migration: Flock
var _swarm_offset := 0.0
var whales: Pair
var stag: Spirit
var _visit := {}
var _ears: AudioListener3D
var _live_ears: AudioListener3D
var _crossing := 0.0
var _lights: Wisps
var _song_at := 0.0
var _clip: Dictionary
var _viewer: Camera3D
var _live: Node3D
var _was_visible := false
var _label_layers := {}
var _start: Transform3D
var _subject := ""
var _focus := Vector3.ZERO
var _angle := 0.0
var _center := Vector3.ZERO
var _range := 0.0
var _last := -INF
var _watching := false
var _turn := 0.0
var _lift := 0.0
var _zoom := 1.0


func begin(clip: Dictionary, viewer_camera: Camera3D, view = null) -> void:
	_clip = clip
	_viewer = viewer_camera
	_start = _viewer.get_camera_transform()
	_live = get_parent().get_node_or_null("Players") as Node3D
	if _live:
		_was_visible = _live.visible
		_live.hide()
	# Keep live notices out of the shot without changing the visibility
	# state that gameplay updates while this viewer is watching.
	for label: Label3D in get_parent().find_children("*", "Label3D", true, false):
		_label_layers[label] = label.layers
		label.layers = 0
	_watching = true
	# Keep live wonders out of the recording.
	NetTransport.whales.watching = true
	for key: String in clip.people:
		var echo := Echo.new()
		add_child(echo)
		echo.dress(clip.people[key])
		echoes[key] = echo
	add_child(_wisps)
	for event: Dictionary in clip.events:
		if clip.id == "wonder-firefly_swarm" and event.verb == "wonder_witnessed" and event.target == "firefly_swarm":
			_swarm_offset = event.migration_time - event.t
			migration = Flock.new()
			add_child(migration)
			NetTransport.migration.replay = true
			break
		if event.verb == "wonder_witnessed" and event.target == "glowing_deer" and clip.id == "wonder-glowing_deer":
			_visit = event.merged({"approach":true}, true)
			stag = Spirit.new()
			add_child(stag)
			break
		if event.verb == "wonder_witnessed" and event.target == "sky_whales" and clip.id == "wonder-sky_whales":
			_crossing = event.flight_time - event.t
			whales = Pair.new()
			add_child(whales)
			break
		if event.verb == "hearth_song" and clip.id != "wonder-firefly_swarm":
			_song_at = event.t
			_lights = Wisps.new()
			add_child(_lights)
			duet = Duet.new()
			add_child(duet)
			duet.begin(view, clip)
			break
	camera.near = 0.07
	add_child(camera)
	camera.global_transform = _start
	camera.make_current()
	if whales or stag or migration:
		# The normal listener belongs to the villager still at the fire.
		# The viewer should hear the scene through the memory camera.
		_live_ears = get_viewport().get_audio_listener_3d()
		_ears = AudioListener3D.new()
		camera.add_child(_ears)
		_ears.make_current()
	_choose_shot()
	render_at(0.0, 0.0)


func finish() -> void:
	if not _watching:
		return
	_watching = false
	if whales:
		whales.fly(-1.0, false)
	if stag:
		stag.silence()
	if _ears and _ears.is_inside_tree() and _ears.is_current():
		_ears.clear_current()
		if is_instance_valid(_live_ears) and _live_ears.is_inside_tree():
			_live_ears.make_current()
	NetTransport.migration.replay = false
	NetTransport.whales.watching = false
	if duet:
		duet.finish()
	for label in _label_layers:
		if is_instance_valid(label):
			label.layers = _label_layers[label]
	_label_layers.clear()
	if is_instance_valid(_live):
		_live.visible = _was_visible
	if is_instance_valid(_viewer) and _viewer.is_inside_tree() and camera.current:
		_viewer.make_current()
	hide()


func _exit_tree() -> void:
	finish()


func _index(seconds: float) -> int:
	var frames: Array = _clip.frames
	var lo := 0
	var hi := frames.size()
	while lo + 1 < hi:
		var mid := (lo + hi) >> 1
		if float(frames[mid][0]) <= seconds:
			lo = mid
		else:
			hi = mid
	return lo


func _choose_shot() -> void:
	var xyz: Array = _clip.focus
	_focus = Vector3(xyz[0], xyz[1], xyz[2])
	_focus.y = maxf(_focus.y, Ground.height_at(_focus.x, _focus.z) + 0.9)
	var cast: Dictionary = _clip.frames[_index(_clip.moment)][1]
	var nearest := INF
	for key: String in cast:
		var point: Array = cast[key]
		var distance := Vector3(point[0], point[1], point[2]).distance_squared_to(_focus)
		if distance < nearest:
			nearest = distance
			_subject = key
	for event: Dictionary in _clip.events:
		var trigger: bool = event.verb in Moments.TRIGGERS and absf(event.t - _clip.moment) < .025
		if (trigger or (event.verb == "mission_completed" and event.target == _clip.id)) and cast.has(event.actor):
			_subject = event.actor
			break
	if cast.has(_subject):
		# Look toward the face at the celebration, not over the shoulder.
		_angle = float(cast[_subject][3]) + PI + 0.41


func render_at(seconds: float, delta: float) -> void:
	if not _watching:
		return
	var frames: Array = _clip.frames
	var idx := _index(seconds)
	var a: Array = frames[idx]
	var b: Array = frames[mini(idx + 1, frames.size() - 1)]
	var u := clampf((seconds - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])), 0, 1)
	var present: Dictionary = a[1]
	var upcoming: Dictionary = b[1]
	for key: String in echoes:
		var echo: Echo = echoes[key]
		echo.visible = present.has(key)
		if echo.visible:
			echo.pose(present[key], upcoming.get(key, present[key]), u)
	if whales:
		whales.fly(seconds + _crossing, delta > 0.0 and DisplayServer.get_name() != "headless")
	if stag:
		var t := _visit_time(seconds)
		stag.show_at(_visit, t, delta > 0.0 and DisplayServer.get_name() != "headless")
		if echoes.has(_visit.actor):
			StagCrouch.apply(echoes[_visit.actor], StagPath.kneel(_visit, t))
	if migration:
		NetTransport.migration.replay_time = seconds + _swarm_offset
		migration.fly(seconds + _swarm_offset, delta > 0.0)
	_direct(seconds, delta)
	_wisps.drift(seconds, _center, _clip.events)
	if _lights:
		_lights.song(seconds - _song_at)
	_last = seconds


func compose(motion: Vector2, wheel: float) -> void:
	_turn -= motion.x * 0.008
	_lift = clampf(_lift + motion.y * 0.004, -0.32, 0.95)
	_zoom = clampf(_zoom * pow(1.13, wheel), 0.55, 1.6)
	_direct(_last, 0.0)


func reset_composition() -> void:
	_turn = 0.0
	_lift = 0.0
	_zoom = 1.0


func _direct(seconds: float, delta: float) -> void:
	var lead := _focus
	var actor := echoes.get(_subject) as Node3D
	if actor and actor.visible:
		lead = actor.global_position
	# Use the fire as our measure when the family surrounds it. The people
	# on opposite benches can be twice the Hearth radius apart.
	var fire := Vector3.UP * 0.9
	var around_fire := 1.0 - smoothstep(4.6, 6.0, lead.distance_to(fire))
	var middle := lead
	var weight := 1.0
	var group := {}
	for echo: Node3D in echoes.values():
		if not echo.visible or echo == actor:
			continue
		var gap := echo.global_position.distance_to(lead)
		var near_fire := 1.0 - smoothstep(4.6, 6.0, echo.global_position.distance_to(fire))
		var influence := maxf(1.0 - smoothstep(3.8, 6.0, gap), around_fire * near_fire)
		middle += echo.global_position * influence
		weight += influence
		group[echo] = influence
	middle /= weight
	var spread := lead.distance_to(middle)
	for echo: Node3D in group:
		spread = maxf(spread, echo.global_position.distance_to(middle) * float(group[echo]))
	var from_event := seconds - float(_clip.moment)
	var close := 1.0 - smoothstep(1.0, 6.0, absf(from_event))
	var distance := 5.1 + spread * 1.24 - close * 0.85
	var seek := seconds < _last or seconds - _last > 0.4 or delta <= 0.0
	var damping := 1.0 if seek else 1.0 - exp(-delta * 5.2)
	_center = _center.lerp(middle, damping)
	_range = lerpf(_range, distance, damping)
	var angle := _angle + _turn + 0.30 * sin(from_event * 0.17)
	var height := 0.38 - close * 0.13 + 0.22 * smoothstep(1.8, 4.0, spread) + _lift
	var offset := Vector3(sin(angle), height, cos(angle)) * _range * _zoom
	var target := _center + Vector3.UP * 0.11
	Framing.frame(camera, target, offset)
	var intro := minf(2.4, minf(float(_clip.duration) * 0.24, float(_clip.moment) * 0.8))
	var drift := smoothstep(0.0, intro, seconds) if intro >= 0.1 else 1.0
	if drift < 1.0:
		var end := camera.global_transform
		var travel := _start.interpolate_with(end, drift)
		travel.origin.y += sin(drift * PI) * minf(12.0, _start.origin.distance_to(end.origin) * 0.22)
		camera.global_transform = travel
	camera.fov = lerpf(_viewer.fov, 46.0 - 3.0 * close, drift)
	if migration:
		_follow_lights(seconds + _swarm_offset, lead, drift)
	if whales and seconds + _crossing >= 0.0:
		_follow_whales(seconds, from_event)
	if stag:
		_follow_stag(_visit_time(seconds), lead, drift)


# Drift from the recorded witness toward the Hearth. As the streams
# lift, pull back to hold the treetops and the bonfire in the same shot.
func _follow_lights(t: float, lead: Vector3, drift: float) -> void:
	var weight := drift * smoothstep(0.0, 6.0, t) * (1.0 - smoothstep(56.0, 63.0, t))
	if weight <= 0.0:
		return
	var before := camera.global_transform
	var gather := smoothstep(23.0, 39.0, t)
	var lift := smoothstep(39.0, 53.0, t)
	var target := lead.lerp(Vector3.UP, 0.51 + 0.49 * gather)
	target.y += 0.77 + gather * 0.72 + lift * 8.3
	var radius := 10.0 + 0.6 * lead.distance_to(target) + 4.8 * gather + 9.0 * lift
	var bearing := atan2(_focus.x, _focus.z) - 0.52 + t * 0.027 + _turn
	var arm := Vector3(sin(bearing), 0.17 + 0.16 * gather - 0.38 * lift + _lift, cos(bearing))
	Framing.frame(camera, target, arm * radius * _zoom)
	camera.global_transform = before.interpolate_with(camera.global_transform, weight)
	camera.fov = lerpf(camera.fov, 57.0, weight)


func _visit_time(seconds: float) -> float:
	return seconds - float(_visit.t) + float(_visit.visit_time)


# Ease around to the villager's side. A profile keeps the offered hand,
# muzzle and antlers clear of each other as the two heads come down.
func _follow_stag(t: float, lead: Vector3, drift: float) -> void:
	camera.near = 0.07
	var blend := drift * smoothstep(0.0, 3.5, t) * (1.0 - smoothstep(0.0, 3.0, t - StagPath.DURATION))
	if blend <= 0.0:
		return
	var before := camera.global_transform
	var axis := Vector3(_visit.axis[0], 0.0, _visit.axis[1])
	var feet := StagPath.place(_visit, clampf(t, 0.0, StagPath.DURATION))
	var close := stag.bow_weight
	var sparks := smoothstep(21.0, 25.5, t)
	# Leave room above the tines and in front of the departing animal.
	var exit := smoothstep(18.7, 21.4, t)
	var target := lead.lerp(feet, 0.59 + 0.05 * exit) + Vector3.UP * (1.04 - 0.18 * close + 0.44 * sparks)
	var radius := 4.18 + 0.50 * maxf(lead.distance_to(feet) - 2.0, 0.0) - 0.42 * close + 0.52 * exit
	var angle := -1.98 + 0.55 * smoothstep(2.0, 20.0, t) + _turn
	var rise := 0.155 + 0.22 * (1.0 - smoothstep(6.0, 12.0, t))
	var arm := axis.rotated(Vector3.UP, angle) + Vector3.UP * (rise + _lift)
	Framing.frame(camera, target, arm * radius * _zoom)
	camera.global_transform = before.interpolate_with(camera.global_transform, blend)
	camera.fov = lerpf(camera.fov, 46.0, blend)
	# The camera sweep catches trunks and walls. Decorative leaves have no
	# collider. Clip only the foreground, retaining both silhouettes even
	# when the viewer orbits behind the stag or zooms into the pair.
	var eye := camera.global_transform
	var depth := -eye.basis.z
	var clearance := minf(depth.dot(lead - eye.origin) - 0.95, depth.dot(feet - eye.origin) - 1.75)
	var view := camera.get_viewport().get_visible_rect().size
	var near_limit := lerpf(0.07, clampf(clearance, 0.07, 1.75), blend)
	camera.near = trail_clearance(eye, view.aspect(), camera.fov, near_limit)


static func trail_clearance(eye: Transform3D, aspect: float, fov: float, limit: float) -> float:
	# On a hillside the lower edge of the near plane can meet the trail
	# long before the centre ray does. Allow for the full width of the view.
	var height := tan(deg_to_rad(fov * 0.5))
	for attempt in 7:
		var above := true
		for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var p := eye * (Vector3(x * height * aspect, -height, -1.0) * limit)
			if p.y < Ground.height_at(p.x, p.z) + 0.08:
				above = false
				break
		if above:
			return limit
		limit *= 0.72
		if limit <= 0.07:
			break
	return 0.07


# Leave the family in the foreground for the lead-in. Drift up for the
# sighting, then follow both animals at cloud level. Seeking is deterministic.
func _follow_whales(seconds: float, from_event: float) -> void:
	var t := minf(seconds + _crossing, Pair.Flight.DURATION)
	var approach := smoothstep(-7.0, -0.3, from_event)
	var weight := approach * smoothstep(0.0, 5.0, t)
	if weight <= 0.0:
		return
	var end := flight_shot(t, _turn, _lift, _zoom)
	var shot := camera.global_transform.interpolate_with(end, weight)
	shot.origin.y += sin(PI * weight) * 14.0
	camera.global_transform = shot
	camera.fov = lerpf(camera.fov, 32.0, weight)


static func _pair_center(t: float) -> Vector3:
	return Pair.Flight.place(t, false).lerp(Pair.Flight.place(t, true), 0.41)


static func flight_shot(t: float, turn: float, lift: float, zoom: float) -> Transform3D:
	# Move around to the front for the answer. From the side the calf
	# would be silhouetted against her mother's fin for several seconds.
	var angle := 0.68 + 0.48 * smoothstep(29.0, 41.0, t) - 0.54 * smoothstep(44.0, 60.0, t)
	var height := 0.05 - 0.31 * smoothstep(35.0, 48.0, t)
	var distance := 54.0 - 10.0 * exp(-pow((t - 44.0) / 7.0, 2.0))
	var arm := Vector3(sin(angle), height + lift, cos(angle)) * distance
	var aim := _pair_center(t)
	# Coast to a stop above the valley and pan after them. Holding the
	# last view also covers clips ending just after the crossing.
	if t > 60.0:
		var u := minf(t - 60.0, 12.0)
		arm += _pair_center(60.0 + u - u * u / 24.0) - aim
	var offset := arm.rotated(Vector3.UP, turn) * zoom
	return Transform3D(Basis.looking_at(-offset), aim + offset)
