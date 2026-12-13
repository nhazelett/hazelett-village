extends RefCounted
## Steer real player cameras and the fixture clock. No injected sightings.
const Path = preload("res://wonders/firefly_path.gd")


static func run(command: Dictionary, seat: int) -> Dictionary:
	var show = NetTransport.migration
	var body = NetTransport._bodies[NetTransport._local_peer]
	var session = NetTransport.get_tree().current_scene.get_node("Session")
	var state := {}
	if command.has("look"):
		if seat == command.look:
			var dir: Vector3 = body.orbit.global_position.direction_to(Vector3(0, 2.3, 0))
			body.orbit.yaw = atan2(-dir.x, -dir.z)
			body.orbit.pitch = asin(dir.y)
		else:
			body.orbit.pitch = 1.46
	if seat == command.get("preview", 0):
		var unlocked: bool = Preferences.values.testing_unlocked
		Preferences.values.testing_unlocked = true
		var key := InputEventKey.new()
		key.pressed = true
		key.shift_pressed = true
		key.physical_keycode = KEY_I
		var before := NetTransport.evening_time()
		session._input(key)
		state.change = NetTransport.evening_time() - before
		Preferences.values.testing_unlocked = unlocked
	if seat == 1 and command.has("block"):
		var start := float(NetTransport.evening.data.town.start)
		var block := int(command.block)
		var at: float = start + 110.0 if block < 0 else show.passage(start, block) + command.age
		NetTransport.gathering.play_seconds = at
		NetTransport._publish_evening()
	state.players = NetTransport._bodies.size()
	state.current = body.orbit.camera.current
	state.cards = NetTransport.memories.catalog.size()
	state.seconds = show.elapsed()
	state.visual = show.sky_time()
	if show.flock and show.flock.is_visible_in_tree():
		var p: Vector3 = show.flock.centers[56]
		state.point = [p.x,p.y,p.z]
		state.error = p.distance_to(Path.place(56,show.flock.age))
	var album = session.album
	if command.get("moment", false) and album.stage:
		for event: Dictionary in album.clip.events:
			if event.verb != "wonder_witnessed" or event.target != "firefly_swarm":
				continue
			state.event = event
			state.moment = album.clip.moment
			var lights = album.stage.migration
			album._jump(album.clip.duration)
			state.gone = not lights.visible
			album._moment()
			state.replay = lights.visible and not show.flock.visible and show.replay
			state.seek = lights.centers[56].distance_to(Path.place(56, event.migration_time))
	return state
