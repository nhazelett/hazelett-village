extends RefCounted
## Sample the shared song clock directly. A late join, seek or loop needs
## no previous frame, note counter or extra network/save state.
const ROOT := "res://world/data/songs/"
var bpm: float
var offset: float
var sections: Array
var _tracks := {}


func _init(song: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + song + ".json"))
	bpm = data.bpm
	offset = data.offset
	sections = data.sections
	for part in data:
		if data[part] is Dictionary and data[part].has("notes"):
			_tracks[part] = _curve(data[part], part == "fiddle")


func _curve(track: Dictionary, bowed: bool) -> Dictionary:
	# Alternating extrema at the recorded attacks. A flat pair of keys holds
	# the hand at neutral through a rest, with room to prepare the next note.
	var keys := {0.0: 0.0}
	var notes: Array = track.notes
	for i in notes.size():
		var distance := 1.0
		if bowed:
			# Quick ornaments only need a short length of bow.
			var before: float = notes[i] - notes[i - 1] if i > 0 else INF
			var after: float = notes[i + 1] - notes[i] if i + 1 < notes.size() else INF
			distance = clampf(minf(before, after) / .43, .3, 1.0)
		keys[float(notes[i])] = distance if i % 2 == 0 else -distance
	for rest in track.rests:
		keys[float(rest[0])] = 0.0
		keys[float(rest[1])] = 0.0
	var times := keys.keys()
	times.sort()
	var values := PackedFloat32Array()
	for time in times:
		values.append(keys[time])
	return {"times": times, "values": values}


func stroke(part: String, seconds: float) -> float:
	if not _tracks.has(part):
		return 0.0
	var track: Dictionary = _tracks[part]
	var times: Array = track.times
	var right := clampi(times.bsearch(seconds), 1, times.size() - 1)
	var mix := smoothstep(times[right - 1], times[right], seconds)
	return lerpf(track.values[right - 1], track.values[right], mix)


func groove(seconds: float) -> float:
	# Ease into each phrase over half a beat so shoulders don't jump.
	var previous := 0.0
	for section: Dictionary in sections:
		var amount := float(section.energy) * (1.5 if section.mood == "happy" else .8)
		if seconds < section.end:
			var fade := smoothstep(section.start, section.start + 30.0 / bpm, seconds)
			return lerpf(previous, amount, fade)
		previous = amount
	return 0.0
