extends RefCounted
## Set the hour and steer a player's normal camera. The production sighting,
## guest request and host's memory rules remain in charge.
const Flight = preload("res://wonders/whale_flight.gd")


static func run(command: Dictionary, seat: int) -> Dictionary:
	var sky = NetTransport.whales
	var body = NetTransport._bodies[NetTransport._local_peer]
	if command.get("day", false) and seat == 1:
		NetTransport.gathering.play_seconds = NetTransport.evening.data.town.start + 100.0
		NetTransport._publish_evening()
	if command.get("preview", false) and seat == 1:
		var original: bool = Preferences.values.testing_unlocked
		Preferences.values.testing_unlocked = true
		var key := InputEventKey.new()
		key.pressed = true
		key.shift_pressed = true
		key.physical_keycode = KEY_J
		NetTransport.get_tree().current_scene.get_node("Session")._input(key)
		Preferences.values.testing_unlocked = original
	if command.get("start", false) and seat == 1:
		var start := float(NetTransport.evening.data.town.start)
		var block := 0 if NetTransport.memories.catalog.is_empty() else 1
		NetTransport.gathering.play_seconds = sky.passage(start, block) + 32.0
		NetTransport._publish_evening()
	var seconds: float = sky.elapsed()
	if command.has("look"):
		if seat == command.look and seconds >= 0.0:
			var target: Vector3 = Flight.pose(seconds, false).origin
			var direction: Vector3 = body.orbit.global_position.direction_to(target)
			body.orbit.yaw = atan2(-direction.x, -direction.z)
			body.orbit.pitch = minf(asin(direction.y), 1.49)
		else:
			body.orbit.pitch = -1.0
	var state := {"seconds":seconds, "current":body.orbit.camera.current,
		"players":NetTransport._bodies.size(), "cards":NetTransport.memories.catalog.size()}
	if sky.pair and sky.pair.is_visible_in_tree():
		state.positions = []
		for whale: Node3D in [sky.pair.mother, sky.pair.calf]:
			var p := whale.global_position
			state.positions.append([p.x, p.y, p.z])
	var album = NetTransport.get_tree().current_scene.get_node("Session").album
	if command.get("moment", false) and album.stage:
		album._moment()
		for event: Dictionary in album.clip.events:
			if event.verb == "wonder_witnessed":
				state.event = event
				state.moment = album.clip.moment
				var scene = album.stage.whales
				state.replay = scene.is_visible_in_tree() and not sky.pair.is_visible_in_tree()
				state.error = maxf(
					scene.mother.global_position.distance_to(Flight.pose(event.flight_time, false).origin),
					scene.calf.global_position.distance_to(Flight.pose(event.flight_time, true).origin))
	return state
