extends Node
## Only the host records. A guest receives the album, then just the requested
## clip in paced reliable chunks. Playback never calls gameplay RPCs.
signal album_changed
signal clip_ready(clip: Dictionary)
signal notice(message: String)

const Archive = preload("res://memories/smoke_archive.gd")
const Recorder = preload("res://memories/smoke_recorder.gd")
const Events = preload("res://persistence/event_log.gd")
const Moments = preload("res://memories/smoke_moments.gd")
const Band = preload("res://world/evening/camp_band.gd")
const Nights = preload("res://world/evening/hearth_nights.gd")
const Morning = preload("res://world/evening/village_morning.gd")
const SERVER := 1
const CHUNK := 12288
const MANUAL_SLOTS := 64
const VERBS := ["tree_felled","rock_mined","piece_placed","piece_removed",
	"item_picked_up","mission_completed","request_completed"]

var catalog: Array = []
var net
var _archive: Archive
var _recorder: Recorder
var _outgoing := {}
var _incoming := PackedByteArray()
var _requested := ""
var _request_at := 0
var _throttle := {}
var _keep_at := 0.0
var _send_at := 0
var _packing := []
var _listening: Moments
var _band: Band
var _check_at := 0.0


static func near_hearth(at: Vector3) -> bool:
	return at.distance_to(Vector3.UP * .9) <= 4.6


func start(world) -> void:
	reset()
	_archive = Archive.new(world.directory)
	_recorder = Recorder.new()
	catalog = _archive.cards()
	if _card(Moments.SONG).is_empty():
		_listening = Moments.new()
	world.events.written.connect(_event)


func finish() -> void:
	if _recorder:
		net._world.events.written.disconnect(_event)
		_collect(true)
		for clip: Dictionary in _recorder.drain(_now(), true):
			_publish(clip, false, false)
	reset()


func _exit_tree() -> void:
	# A direct SceneTree quit can bypass the usual host leave path.
	for job: Dictionary in _packing:
		job.thread.wait_to_finish()
	_packing.clear()


func reset() -> void:
	_archive = null
	_recorder = null
	_listening = null
	_check_at = 0.0
	catalog = []
	_outgoing.clear()
	_incoming.clear()
	_requested = ""
	_throttle.clear()
	_keep_at = 0.0
	_send_at = 0


func _now() -> float:
	return net.gathering.play_seconds


func _at(peer: int) -> Vector3:
	return net._bodies[peer].position if peer == SERVER else net._motion[peer].position


func _sample(now: float) -> void:
	var people := {}
	var poses := {}
	for peer: int in net._bodies:
		var body = net._bodies[peer]
		if not body.is_node_ready() or not net._motion.has(peer):
			continue
		var visual = body.get_node("Settler")
		var animation: AnimationPlayer = visual.animation
		var clip_name := str(animation.current_animation)
		var cursor := animation.current_animation_position if not clip_name.is_empty() else 0.0
		var tool: String = visual._tool_kind
		var swing = visual.swing
		if swing and swing.active and swing.seconds > 0 and swing.weight > .35:
			clip_name = "swing"
			cursor = minf(1.0, swing.time / swing.seconds)
			tool = swing.kind
		var p := _at(peer)
		var yaw: float = body.rotation.y if peer == SERVER else net._motion[peer].yaw
		poses[body.stable_id] = [p.x,p.y,p.z,yaw,clip_name,cursor,tool]
		people[body.stable_id] = {"name":body.player_name,"color":body.color.to_html(false),"look":body.look,"pick":body.gear.pick}
	_recorder.sample(now, poses, people)


# Piggyback on the host's existing 20 Hz tick without sending extra poses.
func tick() -> void:
	if not _recorder:
		return
	var now := _now()
	_sample(now)
	if _listening and now >= _check_at:
		_check_at = now + .25
		_listen(now)
	_collect(false)
	for clip: Dictionary in _recorder.drain(now):
		var stamp: String = _card(clip.id).get("stamp", Events.utc())
		var thread := Thread.new()
		if thread.start(Archive.prepare.bind(clip, stamp)) == OK:
			_packing.append({"thread":thread, "clip":clip, "stamp":stamp})
		else:
			_publish(clip, false)


# The early snapshot stays readable throughout compression. Only the main
# thread replaces files, applies the current favorite and notifies peers.
func _collect(closing: bool) -> void:
	for i in range(_packing.size() - 1, -1, -1):
		var job: Dictionary = _packing[i]
		var worker: Thread = job.thread
		if not closing and worker.is_alive():
			continue
		var data: PackedByteArray = worker.wait_to_finish()
		_packing.remove_at(i)
		var card := _archive.store_prepared(job.clip, job.stamp, data)
		_update_card(job.clip, card, false, not closing)


func recording() -> bool:
	return catalog.any(func(card): return card.recording)


func _listen(now: float) -> void:
	# Give the little duet its own evening. Do not trigger its flourish
	# from a testing preview, or record two firsts over the same lights.
	if recording() or net.migration.elapsed() >= 0.0 or net.migration.phase(net.evening.data.town, now + 16.0) >= 0.0:
		_listening.listening(now, -1, [])
		return
	var town: Dictionary = net.evening.data.town
	var flags: Dictionary = net.evening.data.flags
	if not town.get("welcomed", false) or not Morning.night(town, now) or not Nights.performing(town, now) or not flags.get("clem_present", false):
		_listening.listening(now, -1, [])
		return
	var nearby := []
	for peer: int in net._bodies:
		if net._motion.has(peer) and not net.combat.is_down(peer) and near_hearth(_at(peer)):
			nearby.append(net._bodies[peer].stable_id)
	if nearby.size() < 2:
		_listening.listening(now, -1, [])
		return
	if not _band:
		# Reuse the live soundtrack's timing code. No audio players are set up.
		_band = Band.new()
		add_child(_band)
	var plan := _band.playback(flags, now)
	var duet: bool = plan.get("song") == "two_old_friends"
	if not _listening.listening(now, int(plan.epoch) if duet else -1, nearby):
		return
	var age := fmod(now - float(town.start), Morning.DAY_SECONDS)
	var info := {"offset":plan.offset, "night_age":age, "night_left":Morning.DAY_SECONDS - age,
		"seconds":Moments.LISTEN, "listeners":nearby.size()}
	net._world.events.append("world", "hearth_song", "two_old_friends", [0, 0.9, 0], info)
	_listening = null


func _event(row: Dictionary) -> void:
	if not row.pos is Array or row.pos.size() != 3:
		return
	if row.verb in VERBS:
		_recorder.event(_now(), row)
		return
	if row.verb not in Moments.TRIGGERS:
		return
	var who := ""
	for body in net._bodies.values():
		if body.stable_id == row.actor:
			who = body.player_name
			break
	var pick := Moments.choose(row, net._world.created_at, who)
	if pick.is_empty() or not _card(pick.id).is_empty():
		return
	_recorder.event(_now(), row)
	var focus := Vector3(row.pos[0], row.pos[1], row.pos[2])
	_mark(pick.id, pick.title, focus, row.actor)


func _card(id: String) -> Dictionary:
	for entry: Dictionary in catalog:
		if entry.id == id:
			return entry
	return {}


func _mark(id: String, title: String, focus: Vector3, actor: String) -> bool:
	var now := _now()
	_sample(now)
	if not _recorder.mark(now, id, title, focus):
		push_warning("Could not start smoke memory %s" % id)
		return false
	net._world.events.append(actor, "memory_marked", id, [focus.x,focus.y,focus.z], {})
	# A snapshot protects the lead-in even if the app exits during the tail.
	for clip: Dictionary in _recorder.snapshot(now, id):
		if clip.id == id:
			return _publish(clip, true)
	return false


func _publish(clip: Dictionary, pending: bool, broadcast := true) -> bool:
	var stamp: String = _card(clip.id).get("stamp", Events.utc())
	return _update_card(clip, _archive.store_clip(clip, stamp), pending, broadcast)


func _update_card(clip: Dictionary, card: Dictionary, pending: bool, broadcast: bool) -> bool:
	var old := _card(clip.id)
	if card.is_empty():
		push_warning("Could not save smoke memory " + clip.id)
		SessionLog.sink.write_line("WARN", "Could not save smoke memory " + clip.id)
		if broadcast and not pending and not old.is_empty():
			old.recording = false
			_broadcast()
		return false
	card.recording = pending
	if pending and clip.id == Moments.SONG:
		card.started = _now()
	if old.is_empty():
		catalog.push_front(card)
	else:
		catalog[catalog.find(old)] = card
	catalog.sort_custom(Archive.newest_favorites_first)
	if not pending:
		net._world.events.append("world", "memory_saved", clip.id, clip.focus, {"duration":clip.duration})
	if broadcast:
		_broadcast()
	return true


func _broadcast() -> void:
	for peer: int in net._links:
		sync_peer(peer)
	album_changed.emit()


func sync_peer(peer: int) -> void:
	_receive_album.rpc_id(peer, catalog)


func forget_peer(peer: int) -> void:
	_outgoing.erase(peer)
	_throttle.erase(peer)


@rpc("authority","call_remote","reliable")
func _receive_album(entries: Array) -> void:
	catalog = entries
	album_changed.emit()


func keep() -> void:
	if _recorder:
		_request(SERVER, "")
	elif net.state == net.State.CLIENT:
		ask.rpc_id(SERVER, "")


# The host curates the family favorites. Guests only see the shared result.
func favorite(id: String) -> void:
	if not _recorder or not net._bodies.has(SERVER) or net.combat.is_down(SERVER):
		return
	var card := _card(id)
	var origin := _at(SERVER)
	if card.is_empty() or not near_hearth(origin):
		return
	if not _archive.set_favorite(id, not card.favorite):
		notice.emit("The favorite could not be saved.")
		return
	card.favorite = not card.favorite
	catalog.sort_custom(Archive.newest_favorites_first)
	net._world.events.append(net._bodies[SERVER].stable_id, "memory_favorite", id,
		[origin.x, origin.y, origin.z], {"favorite":card.favorite})
	_broadcast()


func watch(id: String) -> void:
	if not Archive.valid_id(id):
		return
	_incoming.clear()
	_requested = id
	_request_at = Time.get_ticks_msec()
	if _recorder:
		_request(SERVER, id)
	elif net.state == net.State.CLIENT:
		ask.rpc_id(SERVER, id)


@rpc("any_peer","call_remote","reliable")
func ask(id: String) -> void:
	if _recorder:
		_request(multiplayer.get_remote_sender_id(), id)


func _request(peer: int, id: String) -> void:
	if not net._motion.has(peer) or not net._bodies.has(peer):
		return
	var origin := _at(peer)
	if not near_hearth(origin) or net.combat.is_down(peer):
		_tell(peer, "Come closer to the Hearth.")
		return
	var actor: String = net._bodies[peer].stable_id
	if id.is_empty():
		if recording() or _now() < _keep_at:
			_tell(peer, "The fire is still gathering that moment. It’s already in the album.")
			return
		for slot in range(1, MANUAL_SLOTS + 1):
			var key := "manual-%d" % slot
			if _card(key).is_empty():
				_keep_at = _now() + 30.0
				if not _mark(key, "By the fire  ·  %02d" % slot, origin, actor):
					_tell(peer, "Could not save this memory. Check the host’s storage.")
				return
		_tell(peer, "All %d fireside memories are full." % MANUAL_SLOTS)
		return
	if _now() < float(_throttle.get(peer, -1.0)):
		_tell(peer, "Give the smoke a moment to clear.")
		return
	_throttle[peer] = _now() + .5
	if _card(id).is_empty():
		_tell(peer, "That memory is unavailable.")
		return
	var bytes := _archive.read(id)
	if bytes.is_empty():
		_tell(peer, "That memory could not be read.")
		return
	net._world.events.append(actor, "memory_opened", id, [origin.x,origin.y,origin.z], {})
	if peer == SERVER:
		_unpack(bytes)
	else:
		_outgoing[peer] = {"id":id, "bytes":bytes, "offset":0}


func _process(_delta: float) -> void:
	var clock := Time.get_ticks_msec()
	if not _requested.is_empty() and clock - _request_at > 20000:
		_message("The memory took too long to arrive. Try again.")
	if _outgoing.is_empty() or clock < _send_at:
		return
	_send_at = clock + 32
	for peer: int in _outgoing.keys():
		var tx: Dictionary = _outgoing[peer]
		var bytes: PackedByteArray = tx.bytes
		var end := mini(bytes.size(), tx.offset + CHUNK)
		_part.rpc_id(peer, tx.id, tx.offset, bytes.size(), bytes.slice(tx.offset,end))
		tx.offset = end
		if end == bytes.size():
			_outgoing.erase(peer)


@rpc("authority","call_remote","reliable")
func _part(id: String, offset: int, total: int, chunk: PackedByteArray) -> void:
	if id != _requested or _requested.is_empty():
		return
	if offset == 0:
		_incoming.clear()
	if total > Archive.MAX_PACKED or offset != _incoming.size() or offset + chunk.size() > total:
		_message("Incomplete memory. Please try again.")
		return
	_incoming.append_array(chunk)
	if _incoming.size() == total:
		_unpack(_incoming)
		_incoming.clear()


func _unpack(bytes: PackedByteArray) -> void:
	var clip := Archive.decode(bytes)
	if clip.get("id") != _requested:
		_message("This memory is damaged. The village is safe.")
		return
	_requested = ""
	clip_ready.emit(clip)


func _tell(peer: int, words: String) -> void:
	if peer == SERVER:
		_message(words)
	else:
		_message.rpc_id(peer, words)


@rpc("authority","call_remote","reliable")
func _message(words: String) -> void:
	_requested = ""
	_incoming.clear()
	notice.emit(words)
