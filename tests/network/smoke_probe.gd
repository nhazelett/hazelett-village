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
		if event.verb == "hearth_song":
			moments.append(event.target)
	received = {"id":clip.id, "moved":moved, "actors":first.size(), "moments":moments,
		"names":clip.people.values().map(func(person): return person.name),
		"heights":clip.people.values().map(func(person): return person.look.get("height", 0)),
		"frames":clip.frames.size(), "digest":JSON.stringify(clip).sha256_text()}


# Stage the clock once, before the group gathers. Choose the start of a real
# duet with enough night left for the restart and the full minute recording.
func _next_duet(band, story: Dictionary) -> void:
	var duet: float = band.length_of("two_old_friends")
	var cycle: float = duet + band.length_of("first_embers")
	var town: Dictionary = story.town
	# The Mayor fixture is a story day. Time alone cannot end it. Stage
	# the last step and let the host start dusk as it does after a turn-in.
	var night_start: float = town.start + NetTransport.Morning.DAY_SECONDS
	if NetTransport.Days.active(town):
		town.step = NetTransport.Days.last(int(town.chapter)) + 1
		NetTransport.Days.sync(story, NetTransport.gathering.play_seconds)
		NetTransport._publish_evening()
		night_start = town.dusk_at + NetTransport.Days.DUSK
	# Keep the same authored soundtrack epoch. Pick an early phrase in a
	# nighttime rotation, leaving time for a listener to walk away and return.
	for second in 3600:
		var clock: float = night_start + 2.0 + second
		var offset := fmod(clock - float(story.flags.duet_at), cycle)
		if offset < 4.0 or offset > duet - 112.0:
			continue
		if NetTransport.Morning.night(story.town, clock) and NetTransport.Morning.night(story.town, clock + 130.0):
			NetTransport.gathering.play_seconds = clock
			NetTransport._publish_evening()
			return
	push_error("No nighttime duet found in the camp band rotation")


func run(command: Dictionary, seat: int) -> Dictionary:
	var memories = NetTransport.memories
	var session = NetTransport.get_tree().current_scene.get_node("Session")
	var album = session.album
	var body = NetTransport._bodies[NetTransport._local_peer]
	if seat == command.get("seat", 0):
		received = {}
		message = ""
		if command.has("viewer"):
			print("Smoke viewer ", command.viewer if command.viewer else "closing")
			if command.viewer:
				album.open_for(body)
				if album.opened:
					album._watch(command.viewer)
			else:
				album.close()
				print("Smoke viewer closed")
		elif command.has("pin"):
			memories.favorite(command.pin)
		elif command.has("watch"):
			memories.watch(command.watch)
		else:
			memories.keep()
	var state := {"catalog":memories.catalog, "received":received, "message":message,
		"players":NetTransport._bodies.size(), "watching":album.stage != null, "controls":body.controls_enabled,
		"cast_visible":session.get_node("World/Players").visible}
	state.fireflies = is_instance_valid(album._fireflies) and album._fireflies.visible and album._fireflies.multimesh.visible_instance_count > 0
	if album.stage:
		state.saved_names = album.clip.people.values().map(func(person): return person.name)
		state.live_names = NetTransport._bodies.values().map(func(person): return person.player_name)
	if seat == 1:
		var story: Dictionary = NetTransport.evening.data
		var band = session.evening_view.band
		if command.get("next_duet", false):
			_next_duet(band, story)
		state.clock = NetTransport.gathering.play_seconds
		state.night = story.town.welcomed and NetTransport.Morning.night(story.town, state.clock)
		state.song = band.active
		state.offset = band.song_time
		var distances := {}
		for peer: int in NetTransport._bodies:
			var player = NetTransport._bodies[peer]
			var at: Vector3 = player.position if peer == 1 else NetTransport._motion[peer].position
			distances[player.stable_id] = at.length()
		state.distances = distances
		state.bramble = NetTransport.evening.position_of("bramble")
		state.world = {"stage":story.index, "flags":story.flags, "items":story.family_items,
			"stockpile":NetTransport.gathering.stockpile, "edits":NetTransport.registry.changes.size()}
	return state
