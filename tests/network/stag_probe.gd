extends RefCounted
## Stage the hour and control a local villager. The real visit selects its
## guest, evaluates their view and gesture, and decides whether to record.
const StagPath = preload("res://wonders/stag_path.gd")


static func run(command: Dictionary, seat: int) -> Dictionary:
	var stag = NetTransport.stag
	var body = NetTransport._bodies[NetTransport._local_peer]
	var session = NetTransport.get_tree().current_scene.get_node("Session")
	if seat == 1 and (command.has("block") or command.get("day", false)):
		var start := float(NetTransport.evening.data.town.start)
		if command.has("block"):
			NetTransport.gathering.play_seconds = stag.passage(start, int(command.block)) + .1
		else:
			var cycle := 2.0 * NetTransport.Morning.DAY_SECONDS
			var day := ceilf((NetTransport.evening_time() - start - 100.0) / cycle)
			NetTransport.gathering.play_seconds = start + day * cycle + 100.0
		NetTransport._publish_evening()
	var state := {}
	if seat == command.get("preview", 0):
		var original: bool = Preferences.values.testing_unlocked
		Preferences.values.testing_unlocked = true
		var key := InputEventKey.new()
		key.pressed = true
		key.shift_pressed = true
		key.physical_keycode = KEY_L
		var before := NetTransport.evening_time()
		session._input(key)
		state.clock_change = NetTransport.evening_time() - before
		Preferences.values.testing_unlocked = original
	if command.has("hold"):
		if seat == command.hold:
			Input.action_press("stag_crouch")
		else:
			Input.action_release("stag_crouch")
	if stag.spirit and stag.spirit.is_visible_in_tree():
		var p: Vector3 = stag.spirit.global_position
		state.position = [p.x, p.y, p.z]
		state.height = stag.spirit.crown().y - p.y
		state.weight = stag.spirit.bow_weight
		state.crouched = []
		for peer: int in NetTransport._bodies:
			var player = NetTransport._bodies[peer]
			var pose = player.get_node_or_null("Settler/Model/Rig/GeneralSkeleton/StagCrouch")
			if pose and pose.amount > .25:
				state.crouched.append(peer)
		if seat == command.get("look", 0):
			var direction: Vector3 = body.orbit.global_position.direction_to(p + Vector3.UP * 1.45)
			body.orbit.yaw = atan2(-direction.x, -direction.z)
			body.orbit.pitch = asin(direction.y)
	if command.has("look") and seat != command.look:
		body.orbit.pitch = 1.3
	state.players = NetTransport._bodies.size()
	state.peer = NetTransport._local_peer
	state.current = body.orbit.camera.current
	state.cards = NetTransport.memories.catalog.size()
	state.seconds = stag.elapsed()
	state.visit = stag.visit
	var album = session.album
	if command.get("moment", false) and album.stage:
		for event: Dictionary in album.clip.events:
			if event.verb == "wonder_witnessed" and event.target == "glowing_deer":
				state.event = event
				state.moment = album.clip.moment
				var model = album.stage.stag
				album._jump(album.clip.duration)
				state.gone = not model.is_visible_in_tree()
				album._moment()
				state.replay = model.is_visible_in_tree()
				state.replay_weight = model.bow_weight
				state.error = model.global_position.distance_to(StagPath.place(event, event.visit_time))
				var echo = album.stage.echoes.get(event.actor)
				state.kneeling = echo != null and echo.find_child("StagCrouch", true, false) != null
	return state
