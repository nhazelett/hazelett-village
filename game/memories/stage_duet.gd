extends Node3D
## Local performance. The live band keeps its own clock, even during a seek.
const Band = preload("res://world/evening/camp_band.gd")
const Musician = preload("res://world/evening/musician.gd")
const SONG := "two_old_friends"

var band: Band
var musicians := {}
var _view
var _cue := {}
var _length := 0.0
var _layers := {}
var _levels := {}
var _day: AudioStreamPlayer
var _paused := false
var _last := -INF


func begin(view, clip: Dictionary) -> void:
	if not is_instance_valid(view):
		return
	for event: Dictionary in clip.events:
		if event.verb == "hearth_song" and event.target == SONG:
			_cue = event
			break
	if _cue.is_empty():
		return
	_view = view
	band = Band.new()
	add_child(band)
	var seats := {}
	for id: String in Band.INSTRUMENT:
		var live := view.get(id) as Musician
		if not live or not is_instance_valid(live.bench):
			return
		seats[id] = to_local(live.bench.global_position)
	band.setup(seats)
	band.score = Band.SongMap.new(SONG)
	band.active = SONG
	for id: String in seats:
		var source: AudioStreamPlayer3D = band.players[id]
		source.stream = band._part(SONG, id)
		if source.stream:
			_length = maxf(_length, source.stream.get_length())
		var actor := Musician.new()
		actor.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(actor)
		actor.bench = view.get(id).bench
		actor.global_transform = actor.bench.global_transform
		actor.setup(id)
		actor.model.remove_from_group("hearth_villagers")
		actor.model.remove_from_group("speaker_" + id)
		if actor.model.face and actor.model.face.is_in_group("face_" + id):
			actor.model.face.remove_from_group("face_" + id)
		actor.model.animation.play(&"Sit", 0.0)
		musicians[id] = actor
	hide()


func _enter_song() -> void:
	for id: String in musicians:
		var live := _view.get(id) as Musician
		for mesh: MeshInstance3D in live.find_children("*", "MeshInstance3D", true, false):
			_layers[mesh] = mesh.layers
			mesh.layers = 0
		var stem: AudioStreamPlayer3D = _view.band.players[id]
		_levels[stem] = stem.volume_db
		stem.volume_db = -80.0
	_day = _view.day_music.music
	_paused = _day.stream_paused
	show()


func render_at(seconds: float, playing: bool) -> void:
	if not is_instance_valid(_view) or _length <= 0.0:
		return
	var since := seconds - float(_cue.t)
	var t := float(_cue.offset) + since
	if since < -float(_cue.night_age) or since >= float(_cue.night_left) or t < 0.0 or t >= _length:
		finish()
		return
	if _levels.is_empty():
		_enter_song()
	if _day.playing:
		_day.stream_paused = true
	band.song_time = t
	for id: String in musicians:
		var stem: AudioStreamPlayer3D = band.players[id]
		if stem.stream:
			if not playing or t >= stem.stream.get_length():
				stem.stop()
			elif not stem.playing or t < _last or t - _last > 0.2 or absf(stem.get_playback_position() - t) > 0.35:
				stem.play(t)
		if t != _last:
			var actor: Musician = musicians[id]
			actor.follow_band(band)
			var motion := actor.model.animation
			motion.seek(fposmod(t, motion.current_animation_length), true)
			actor.set_pose(t)
	_last = t


func finish() -> void:
	if _levels.is_empty():
		return
	hide()
	for source: AudioStreamPlayer3D in band.players.values():
		source.stop()
	for stem in _levels:
		if is_instance_valid(stem):
			stem.volume_db = _levels[stem]
	for mesh in _layers:
		if is_instance_valid(mesh):
			mesh.layers = _layers[mesh]
	if is_instance_valid(_day):
		_day.stream_paused = _paused
	_levels.clear()
	_layers.clear()
	_last = -INF


func _exit_tree() -> void:
	finish()
