extends Node3D
## A broken twig, four soft footfalls, breath, and the faint ringing left
## in the trees. All four mono tracks follow the stag in the world.
enum { TWIG, HOOVES, BREATH, LIGHT }
const RATE := 22050
const STRIDE := 1.2
const LEAD := 0.03
const DISSOLVE := 3.5
static var _clips: Array = []
var _worker: Thread
var _sources: Array[AudioStreamPlayer3D] = []


func _ready() -> void:
	for size: float in [12.0, 4.0, 1.9, 7.0]:
		var source := AudioStreamPlayer3D.new()
		source.bus = &"Effects"
		source.max_db = 0.0
		source.unit_size = size
		source.max_distance = size * 4.0
		source.panning_strength = 0.7
		source.attenuation_filter_cutoff_hz = 6500.0
		add_child(source)
		_sources.append(source)
	_sources[LIGHT].position.y = 1.8


func _exit_tree() -> void:
	if _worker:
		_clips = _worker.wait_to_finish()
		_worker = null


func play_at(t: float, walking: bool, bow: float, fade: float, audible: bool, walk_seconds := -1.0) -> void:
	if not audible or t < 0.0 or fade >= 1.0:
		for source in _sources:
			if source.playing:
				source.stop()
		return
	# Render once on a worker during the quiet lead-in. A guest arriving
	# halfway through an encounter picks up the current phrase immediately.
	if _worker:
		if _worker.is_alive():
			return
		_clips = _worker.wait_to_finish()
		_worker = null
	if _clips.is_empty():
		_worker = Thread.new()
		if _worker.start(_render) == OK:
			return
		_worker = null
		_clips = _render()
	_sources[BREATH].position = Vector3(0.0, 1.52 - 0.63 * bow, -0.85)
	var body := 1.0 - smoothstep(0.0, 0.68, fade)
	_sync(TWIG, t, 1.0)
	_sync(HOOVES, (t if walk_seconds < 0.0 else walk_seconds) + LEAD, body if walking else 0.0)
	_sync(BREATH, t, body * (0.55 + 0.45 * bow) * smoothstep(2.5, 3.5, t))
	_sync(LIGHT, fade * DISSOLVE, 1.0 if fade > 0.0 else 0.0)


func _sync(index: int, at: float, gain: float) -> void:
	var player := _sources[index]
	var stream: AudioStreamWAV = _clips[index]
	var length := stream.get_length()
	var loop := stream.loop_mode != AudioStreamWAV.LOOP_DISABLED
	if gain <= 0.0001 or (not loop and at >= length):
		if player.playing:
			player.stop()
		return
	if player.stream != stream:
		player.stream = stream
	player.volume_db = linear_to_db(gain)
	var cursor := fposmod(at, length) if loop else at
	var error := absf(player.get_playback_position() - cursor)
	if not player.playing or (error > 0.12 and (not loop or length - error > 0.12)):
		player.play(cursor)


static func _render() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7321
	var twig := PackedFloat32Array()
	twig.resize(2 * RATE)
	_leaves(twig, rng, 0.22, 0.5, 0.06)
	# The first fibres give way just before the louder split.
	_hit(twig, rng, 0.702, 1270.0, 0.23)
	_hit(twig, rng, 0.75, 730.0, 0.64)
	_hit(twig, rng, 0.771, 1820.0, 0.38)
	_hit(twig, rng, 0.862, 490.0, 0.17)
	_leaves(twig, rng, 0.77, 1.02, 0.23)
	var steps := PackedFloat32Array()
	steps.resize(roundi(STRIDE * RATE * 2.0))
	for cycle in 2:
		for hoof in 4:
			var at := STRIDE * (cycle + hoof * 0.25) + LEAD
			var force := rng.randf_range(0.15, 0.21) * (1.0 if hoof % 2 == 0 else 0.78)
			_hit(steps, rng, at, rng.randf_range(95, 139), force)
			_leaves(steps, rng, at - 0.018, 0.21, force * 0.62)
	var breath := PackedFloat32Array()
	breath.resize(roundi(4.4 * RATE))
	_air(breath, rng, 0.16, 0.98, 0.15)
	_air(breath, rng, 1.46, 1.78, 0.25)
	var light := PackedFloat32Array()
	light.resize(roundi(DISSOLVE * RATE))
	_air(light, rng, 0.06, 2.56, 0.075)
	for i in 13:
		var at := 0.04 + i * 0.13 + rng.randf_range(0.0, 0.1)
		var hz: float = [392.0, 587.33, 783.99, 1174.66, 1318.51][i % 5]
		var gain := 0.054 / (1.0 + 0.17 * i)
		for j in range(roundi(at * RATE), light.size()):
			var t := float(j) / RATE - at
			var a := TAU * t * hz
			var env := smoothstep(0.0, 0.11, t) * exp(-1.8 * t)
			light[j] += gain * env * (sin(a) + 0.68 * sin(a * 1.003) + 0.18 * sin(a * 2.02))
	return [_wav(twig), _wav(steps, true), _wav(breath, true), _wav(light)]


static func _hit(buf: PackedFloat32Array, rng: RandomNumberGenerator, at: float, hz: float, gain: float) -> void:
	var start := roundi(at * RATE)
	var decay := 75.0 if hz > 400.0 else 31.0
	for i in mini(buf.size() - start, roundi(0.19 * RATE)):
		var t := float(i) / RATE
		var a := TAU * hz * t
		var tap := 0.57 * sin(a) + 0.23 * sin(2.37 * a) + 0.13 * sin(3.8 * a)
		var grit := rng.randf_range(-0.62, 0.62) * exp(-144.0 * t) * (1.0 if hz > 400.0 else 0.26)
		buf[start + i] += gain * (tap + grit) * exp(-decay * t) * smoothstep(0.0, 0.001, t)


static func _leaves(buf: PackedFloat32Array, rng: RandomNumberGenerator, at: float, span: float, gain: float) -> void:
	# Many short scraps of filtered noise, fewer as the leaves settle.
	for leaf in ceili(52 * span):
		var u := rng.randf()
		var start := roundi((at + span * u * u) * RATE)
		var size := mini(buf.size() - start, rng.randi_range(95, 1024))
		var low := 0.0
		var strength := gain * rng.randf_range(0.12, 0.52) * (1.0 - u * 0.7)
		for i in size:
			var noise := rng.randf_range(-1.0, 1.0)
			low += 0.27 * (noise - low)
			buf[start + i] += strength * (noise - low) * sin(PI * i / size)


static func _air(buf: PackedFloat32Array, rng: RandomNumberGenerator, at: float, span: float, gain: float) -> void:
	var start := roundi(at * RATE)
	var low := 0.0
	var high := 0.0
	for i in roundi(span * RATE):
		var t := float(i) / RATE
		var u := t / span
		high += (0.32 - 0.15 * u) * (rng.randf_range(-1.0, 1.0) - high)
		low += 0.09 * (high - low)
		var pulse := 0.82 + 0.14 * sin(12.3 * t) + 0.04 * sin(85.0 * t)
		buf[start + i] += gain * pulse * (high - low) * sin(PI * u) * (1.0 - u * 0.45)


static func _wav(buf: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(buf.size() * 2)
	for i in buf.size():
		var tail := smoothstep(0.0, 0.01 if loop else 0.19, float(buf.size() - i) / RATE)
		pcm.encode_s16(i * 2, roundi(clampf(buf[i] * tail, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = buf.size()
	return stream
