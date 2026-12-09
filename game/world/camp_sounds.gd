extends RefCounted

# Original mono PCM, built once and shared by positional audio players.
static var _step: AudioStreamWAV
static var _fire: AudioStreamWAV
const RATE := 16000
static var _harvest := {}


static func harvest(key: String) -> AudioStreamWAV:
	if _harvest.has(key):
		return _harvest[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	var duration := 0.58 if key == "fall" else 0.22
	var frames := ceili(RATE * duration)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var low := 0.0
	for i in frames:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.18)
		var sample: float
		match key:
			"pickup":
				sample = 0.42 * sin(TAU * (530.0 * t + 950.0 * t * t)) * exp(-36.0 * t)
			"fall":
				sample = 0.72 * sin(TAU * (58.0 * t - 21.0 * t * t)) * exp(-9.5 * t) + low * exp(-6.5 * t)
			"stone_pick":
				sample = (0.36 * sin(TAU * 1040.0 * t) + 0.20 * sin(TAU * 1607.0 * t)) * exp(-33.0 * t) + noise * exp(-50.0 * t) * 0.28
			"break":
				sample = low * exp(-13.0 * t) + noise * exp(-absf(t - 0.08) * 32.0) * 0.45
			_:
				sample = (0.54 * sin(TAU * 173.0 * t) + 0.26 * noise) * exp(-36.0 * t) + low * exp(-18.0 * t)
		sample *= minf(1.0, t * 550.0) * minf(1.0, (duration - t) * 75.0)
		data.encode_s16(i * 2, roundi(clampf(sample, -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	_harvest[key] = stream
	return stream


static func footstep() -> AudioStreamWAV:
	if _step == null:
		_step = _synthesize(false)
	return _step


static func crackle() -> AudioStreamWAV:
	if _fire == null:
		_fire = _synthesize(true)
	return _fire


static func _synthesize(fire: bool) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4071 if fire else 2267
	var frames := int(RATE * (5.0 if fire else 0.23))
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	var low := 0.0
	var pop := 0.0
	for i in frames:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low += 0.11 * (noise - low)
		var sample: float
		if fire:
			if rng.randf() < 0.0009:
				pop = rng.randf_range(0.14, 0.78)
			pop *= 0.965
			sample = low * (0.30 + 0.08 * sin(t * TAU)) + noise * pop
			sample *= minf(1.0, minf(t, float(frames - i) / RATE) * 50.0)
		else:
			var attack := minf(1.0, t * 180.0)
			var heel := sin(TAU * (86.0 * t - 65.0 * t * t)) * exp(-27.0 * t)
			var grit := low * exp(-18.0 * t) + noise * exp(-absf(t - 0.052) * 62.0) * 0.13
			sample = attack * (0.46 * heel + 0.7 * grit)
		pcm.encode_s16(i * 2, roundi(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	if fire:
		stream.loop_end = frames
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return stream
