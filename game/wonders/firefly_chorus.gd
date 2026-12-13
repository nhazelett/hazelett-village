extends AudioStreamPlayer3D
## A few answering glass tones over the existing night insects and band.
## One non-looping cue, timed to the lift rather than to frame count.
const RATE := 22050
const START := 34.0
const LENGTH := 23
static var _cue: AudioStreamWAV
var _worker: Thread


func _ready() -> void:
	position.y = 4.5
	bus = &"Effects"
	unit_size = 17.0
	max_distance = 75.0
	max_db = 0.0
	if DisplayServer.get_name() == "headless":
		return
	if not _cue:
		_worker = Thread.new()
		if _worker.start(_make) != OK:
			_worker = null
			_cue = _make()


func _exit_tree() -> void:
	if _worker:
		_cue = _worker.wait_to_finish()


func listen(t: float) -> void:
	var at := t - START
	if at < 0.0 or at >= LENGTH:
		if playing:
			stop()
		return
	if _worker:
		if _worker.is_alive():
			return
		_cue = _worker.wait_to_finish()
		_worker = null
	if not _cue:
		return
	if not stream:
		stream = _cue
	if not playing or absf(get_playback_position() - at) > 0.16:
		play(at)


static func _make() -> AudioStreamWAV:
	var mix := PackedFloat32Array()
	mix.resize(RATE * LENGTH)
	for note in [[0.35,392.0], [1.75,587.33], [3.8,783.99], [4.46,1174.66],
			[6.68,587.33], [7.92,783.99], [8.74,880.0], [9.35,1174.66],
			[10.07,1567.98], [12.28,783.99], [13.14,1174.66], [16.4,1567.98]]:
		var offset := roundi(note[0] * RATE)
		var hz := float(note[1])
		for i in range(5 * RATE):
			var s := float(i) / RATE
			var angle := TAU * hz * s
			var bell := sin(angle) + 0.50 * sin(angle * 1.002) + 0.15 * sin(angle * 2.012)
			var envelope := smoothstep(0.0, 0.16, s) * exp(-1.12 * s) * (1.0 - smoothstep(4.2, 5.0, s))
			mix[offset + i] += 0.069 * bell * envelope * sqrt(587.33 / hz)
	var data := PackedByteArray()
	data.resize(2 * mix.size())
	for i in mix.size():
		data.encode_s16(2 * i, roundi(mix[i] * 32767.0))
	var sound := AudioStreamWAV.new()
	sound.mix_rate = RATE
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.data = data
	return sound
