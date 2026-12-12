extends RefCounted
## Exercise the same memory requests and responses as the Hearth menu.
var received := {}
var message := ""


func _init() -> void:
	NetTransport.memories.clip_ready.connect(_clip)
	NetTransport.memories.notice.connect(_notice)


func _notice(words: String) -> void:
	message = words


func _clip(clip: Dictionary) -> void:
	var first := {}
	var moved := 0.0
	for frame: Array in clip.frames:
		for person: String in frame[1]:
			var pose: Array = frame[1][person]
			var point := Vector3(pose[0], pose[1], pose[2])
			if not first.has(person):
				first[person] = point
			moved = maxf(moved, point.distance_to(first[person]))
	var moments := []
	for event: Dictionary in clip.events:
		if event.verb == "mission_completed":
			moments.append(event.target)
	received = {"id":clip.id, "moved":moved, "actors":first.size(), "moments":moments,
		"names":clip.people.values().map(func(person): return person.name),
		"heights":clip.people.values().map(func(person): return person.look.get("height", 0)),
		"frames":clip.frames.size(), "digest":JSON.stringify(clip).sha256_text()}


func run(command: Dictionary, seat: int) -> Dictionary:
	var memories = NetTransport.memories
	var session = NetTransport.get_tree().current_scene.get_node("Session")
	var album = session.album
	var body = NetTransport._bodies[NetTransport._local_peer]
	if seat == command.get("seat", 0):
		received = {}
		message = ""
		if command.has("viewer"):
			if command.viewer:
				album.open_for(body)
				if album.opened:
					album._watch(command.viewer)
			else:
				album.close()
		elif command.has("pin"):
			memories.favorite(command.pin)
		elif command.has("watch"):
			memories.watch(command.watch)
		else:
			memories.keep()
	var state := {"catalog":memories.catalog, "received":received, "message":message,
		"players":NetTransport._bodies.size(), "watching":album.stage != null, "controls":body.controls_enabled,
		"cast_visible":session.get_node("World/Players").visible}
	if album.stage:
		state.saved_names = album.clip.people.values().map(func(person): return person.name)
		state.live_names = NetTransport._bodies.values().map(func(person): return person.player_name)
	if seat == 1:
		state.clock = NetTransport.gathering.play_seconds
		var distances := {}
		for peer: int in NetTransport._bodies:
			var player = NetTransport._bodies[peer]
			var at: Vector3 = player.position if peer == 1 else NetTransport._motion[peer].position
			distances[player.stable_id] = at.length()
		state.distances = distances
		var story: Dictionary = NetTransport.evening.data
		state.bramble = NetTransport.evening.position_of("bramble")
		state.world = {"stage":story.index, "flags":story.flags, "items":story.family_items,
			"stockpile":NetTransport.gathering.stockpile, "edits":NetTransport.registry.changes.size()}
	return state
