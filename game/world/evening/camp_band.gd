extends Node3D
## All players use the host's play clock; the fiddle and banjo seek to the
## same sample time even when a listener joins halfway through the duet.
const ROOT := "res://audio/music/"
const PARTS := {"first_embers":{"bramble":"first_embers_banjo"},
	"two_old_friends":{"bramble":"two_old_friends_banjo","clem":"two_old_friends_fiddle"}}
var streams := {}
static var missing := {}
var players := {}
var active := ""
var epoch := -1
var check_at := 0.0

func stem(path: String) -> AudioStream:
	if not streams.has(path):
		var audio: AudioStream
		if ResourceLoader.exists(path):
			audio = load(path) as AudioStream
		elif not missing.has(path):
			missing[path] = true
			SessionLog.sink.write_line("INFO","Music stem missing: " + path)
		streams[path] = audio
	return streams[path]

func setup(positions: Dictionary) -> void:
	for id: String in ["bramble","clem"]:
		var player := AudioStreamPlayer3D.new()
		player.bus = &"Music"
		player.position = positions[id] + Vector3.UP * 1.1
		player.unit_size = 8
		player.max_distance = 155
		player.attenuation_filter_cutoff_hz = 2600
		player.attenuation_filter_db = -22
		player.volume_db = -4
		add_child(player)
		players[id] = player

func length_of(song: String) -> float:
	var length := 0.0
	for name_part: String in PARTS[song].values():
		var audio := stem(ROOT+name_part+".ogg")
		if audio:
			length = maxf(length,audio.get_length())
	return maxf(length,1.0)

func playback(flags: Dictionary, clock: float) -> Dictionary:
	if not flags.has("bright_fire"):
		return {}
	var solo := length_of("first_embers")
	if not flags.has("duet_at") or clock < float(flags.duet_at):
		var elapsed := maxf(0,clock-float(flags.bright_fire))
		return {"song":"first_embers","offset":fmod(elapsed,solo),"epoch":floori(elapsed/solo)}
	var duet := length_of("two_old_friends")
	var elapsed := maxf(0,clock-float(flags.duet_at))
	var phase := fmod(elapsed,duet+solo)
	return {"song":"two_old_friends" if phase < duet else "first_embers",
		"offset":phase if phase < duet else phase-duet,"epoch":floori(elapsed/(duet+solo))}

func update(flags: Dictionary, clock: float) -> void:
	var plan := playback(flags,clock)
	var song: String = plan.get("song","")
	var cycle := int(plan.get("epoch",-1))
	var switched := song != active or epoch != cycle
	if not switched and clock < check_at:
		return
	check_at = clock + 2
	active = song
	epoch = cycle
	for who: String in players:
		var source: AudioStreamPlayer3D = players[who]
		var part: String = PARTS.get(song,{}).get(who,"")
		var audio := stem(ROOT+part+".ogg") if part != "" else null
		if not audio:
			source.stop()
			source.stream = null
			continue
		if source.stream != audio:
			source.stream = audio
		if float(plan.offset) < audio.get_length() and (switched or not source.playing or absf(source.get_playback_position()-float(plan.offset)) > .35):
			source.play(plan.offset)
