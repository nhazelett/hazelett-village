extends Node3D
## Two moving voices follow the same clock as the fins and tails. Each row
## gives the start in seconds, whether this is the calf, phrase and gain in dB.
const SCORE := [
	[3.0, false, 0, -5.0], [9.0, true, 0, -8.0],
	[28.0, true, 1, -7.0], [31.0, false, 1, -5.0],
	[40.0, false, 2, -4.0], [43.4, true, 2, -8.0], [49.0, true, 0, -9.0],
	[69.0, false, 1, -5.0], [75.0, true, 1, -8.0]
]
const RATE := 12000
# Breath contours in seconds, fundamental Hz and strength. The calf copies
# the mother's first two-part phrase, then calls first as they draw together.
const MOTHER := [
	[Vector3(0,82,0), Vector3(.55,152,.25), Vector3(1.73,170,.88), Vector3(2.53,235,.95),
		Vector3(3.01,232,.7), Vector3(3.78,139,.09), Vector3(4.26,170,.41),
		Vector3(5.21,112,.07), Vector3(5.5,93,0)],
	[Vector3(0,106,0), Vector3(.45,117,.37), Vector3(1.32,164,.97), Vector3(2.2,148,.7),
		Vector3(3.83,109,.2), Vector3(4.39,102,0)],
	[Vector3(0,88,0), Vector3(.98,110,.62), Vector3(2.76,165,.95), Vector3(3.39,162,.82),
		Vector3(4.82,148,.74), Vector3(5.22,130,.51), Vector3(6.49,96,0)]
]
const CALF := [
	[Vector3(0,184,0), Vector3(.35,285,.31), Vector3(.91,311,.93), Vector3(1.34,411,.73),
		Vector3(1.9,283,.13), Vector3(2.5,362,.58), Vector3(3.27,224,0)],
	[Vector3(0,187,0), Vector3(.72,275,.85), Vector3(1.36,326,.85), Vector3(2.52,245,.21),
		Vector3(2.9,223,0)],
	[Vector3(0,192,0), Vector3(.71,241,.73), Vector3(1.52,307,.94), Vector3(2.34,291,.71),
		Vector3(2.9,282,.68), Vector3(3.86,219,0)]
]

static var _voices: Array = []
var _worker: Thread
var _singers: Array[AudioStreamPlayer3D] = []


func _ready() -> void:
	for _i in 2:
		var source := AudioStreamPlayer3D.new()
		source.bus = &"Effects"
		source.unit_size = 170.0
		source.max_distance = 780.0
		source.max_db = 0.0
		source.attenuation_filter_cutoff_hz = 1800.0
		source.panning_strength = .6
		add_child(source)
		_singers.append(source)


func _exit_tree() -> void:
	if _worker:
		_voices = _worker.wait_to_finish()
		_worker = null


func update_flight(seconds: float, mother: Vector3, calf: Vector3, audible: bool) -> void:
	if not audible:
		for singer in _singers:
			if singer.stream:
				singer.stop()
				singer.stream = null
		return
	# Generate the six clips during the quiet lead-in to the first flight.
	# Subsequent crossings, late seeks and replays reuse the same short clips.
	if _worker:
		if _worker.is_alive():
			return
		_voices = _worker.wait_to_finish()
		_worker = null
	if _voices.is_empty():
		_worker = Thread.new()
		if _worker.start(_render_all) == OK:
			return
		_worker = null
		_voices = _render_all()
	for i in 2:
		var source := _singers[i]
		source.global_position = calf if i == 1 else mother
		var line: AudioStreamWAV = null
		var elapsed := 0.0
		for cue: Array in SCORE:
			if int(cue[1]) != i or seconds < cue[0]:
				continue
			var voice: AudioStreamWAV = _voices[i][cue[2]]
			elapsed = seconds - cue[0]
			if elapsed < voice.get_length():
				line = voice
				source.volume_db = cue[3]
				break
		if line != source.stream:
			source.stop()
			source.stream = line
		if line and (not source.playing or absf(source.get_playback_position() - elapsed) > .25):
			source.play(elapsed)


static func _render_all() -> Array:
	var voices := [[], []]
	for i in 2:
		for phrase in MOTHER.size():
			voices[i].append(make_voice(i == 1, phrase))
	return voices


static func make_voice(is_calf: bool, phrase: int) -> AudioStreamWAV:
	var curve: Array = CALF[phrase] if is_calf else MOTHER[phrase]
	var duration: float = curve[-1].x + 2.15
	var frames := ceili(duration * RATE)
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	var echo := PackedFloat32Array()
	echo.resize(frames + 7147)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1784 + phrase + 3 * int(is_calf)
	var segment := 1
	var phase := 0.0
	var slow := 0.0
	var wind := 0.0
	for i in frames:
		var t := float(i) / RATE
		if t > curve[segment].x and segment + 1 < curve.size():
			segment += 1
		var a: Vector3 = curve[segment - 1]
		var b: Vector3 = curve[segment]
		var note := a.lerp(b, smoothstep(a.x, b.x, t))
		# Slightly wandering partials, a faster pulse for the calf and a
		# filtered breath that arrives before the sung part of each note.
		var noise := rng.randf_range(-1.0, 1.0)
		slow += .018 * (noise - slow)
		wind += .38 * (noise - wind)
		var u := t * (1.42 if is_calf else 1.0)
		var pulse := sin(9.7 * u + .94 * sin(4.5 * u) + phrase)
		phase += TAU * note.y / RATE * (1.0 + .014 * pulse + .004 * sin(17.0 * u) + .034 * slow)
		var open := .18 * (1.0 + sin(3.3 * u - 1.26)) + .64 * note.z
		var tone := .41 * sin(phase) + .038 * sin(1.996 * phase + .4) + .053 * sin(1.005 * phase + 2.0)
		tone += open * (.096 * sin(2.002 * phase + 1.1) + .032 * sin(3.006 * phase) + .018 * sin(4.001 * phase))
		tone += .009 * sin(6.008 * phase)
		var breath := .20 * (wind - slow) * (.71 + .36 * sin(phase))
		var dry := (tone * note.z + breath * sqrt(maxf(0.0, note.z))) * (.95 + .05 * pulse)
		# Three quiet, uneven reflections decay into open air.
		var j := i + 7147
		echo[j] = dry + .33 * echo[i] + .21 * echo[j - 3371] + .18 * echo[j - 1079]
		var sample := .84 * echo[j] * (1.0 - smoothstep(duration - .8, duration, t))
		pcm.encode_s16(i * 2, roundi(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream
