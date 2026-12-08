extends RefCounted

# Original mono PCM, built once and shared by positional audio players.
static var _step: AudioStreamWAV
static var _fire: AudioStreamWAV
const RATE := 16000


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
