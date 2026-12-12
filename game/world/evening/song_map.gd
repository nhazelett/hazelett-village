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
	# A rest begins at the release and ends at the next attack. Between
	# consecutive notes with no gap, the next attack is the release.
	var notes: Array = track.notes
	var releases := {}
	for rest in track.rests:
		releases[float(rest[1])] = float(rest[0])
	var keys := {}
	for i in notes.size():
		var onset := float(notes[i])
		var next := float(notes[i+1]) if i + 1 < notes.size() else float(sections.back().end)
		var finish := float(releases.get(next, next))
		var distance := 1.0
		if bowed:
			# The bow must reach its parked position by the release. A long
			# silence after a short note gives it no extra travel time.
			var before: float = float(releases.get(onset, onset)) - notes[i-1] if i > 0 else INF
			distance = clampf(minf(before, finish - onset) / .43, .3, 1.0)
		var peak := distance if i % 2 == 0 else -distance
		if releases.has(onset) or i == 0:
			# Stop just short of the turnaround. Take up pressure over
			# the first 33 ms of sound, never during the preceding silence.
			var parked := peak * .97
			keys[float(releases.get(onset, 0.0))] = parked
			keys[onset] = parked
			keys[onset + minf(1.0 / 30, (finish - onset) * .45)] = peak
		else:
			keys[onset] = peak
		if i == notes.size() - 1:
			keys[finish] = -peak
	var times := keys.keys()
	times.sort()
	var values := PackedFloat32Array()
	for time in times:
		values.append(keys[time])
	return {"times": times, "values": values, "rests": track.rests}


# The fiddle follows the chin. Ease the torso sway down on either side
# of a gap so the stationary bow doesn't drift with the upper body.
func motion(part: String, seconds: float) -> float:
	if not _tracks.has(part):
		return 0.0
	var room := INF
	for span in _tracks[part].rests:
		if seconds <= span[1]:
			room = minf(room, float(span[0]) - seconds)
			break
		room = seconds - float(span[1])
	# Subtracting a song epoch can put an exact onset a few ULPs past
	# the boundary. Keep the manual sit clip parked through that sample.
	return 0.0 if room < .000001 else smoothstep(0.0, .14, room)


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


# A held note can be followed by a brief rest without putting the fiddle away.
# For a full break, release, lower onto the lap, then prepare BEFORE the next
# attack. Sampling the score directly also handles late joins, loops and seeks.
const LONG_REST := 4.0
const RELEASE := .18
const LOWER := .69
const PREPARE := .86
const READY := .15

func fiddle_lift(seconds: float) -> float:
	if not _tracks.has("fiddle"):
		return 0.0
	for span in _tracks.fiddle.rests:
		var start := float(span[0])
		var finish := float(span[1])
		if seconds < start:
			break
		if seconds > finish or finish - start < LONG_REST:
			continue
		var down := 0.0 if start <= 0.0 else 1.0 - smoothstep(start + RELEASE, start + RELEASE + LOWER, seconds)
		var up := 0.0 if finish >= float(sections.back().end) else smoothstep(finish - PREPARE, finish - READY, seconds)
		return maxf(down, up)
	return 1.0
