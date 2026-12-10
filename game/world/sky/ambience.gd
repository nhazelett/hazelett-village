extends Node
## Background nature sound for the valley: birds and breeze by day, crickets and
## night wind after dark. Original synthesized PCM (no samples). Crossfaded by night amount.

const RATE := 22050
const LOOP_SECONDS := 18.0
static var _day: AudioStreamWAV
static var _night: AudioStreamWAV
var day := AudioStreamPlayer.new()
var night := AudioStreamPlayer.new()
var level_db := -12.0

func _ready() -> void:
	day.bus = &"Effects"
	night.bus = &"Effects"
	for p: AudioStreamPlayer in [day,night]:
		add_child(p)
		p.volume_db = -80
	# Headless test copies have no audio. Otherwise render the loops off the main
	# thread so joining never stalls the network loop (ENet times out after ~4.5 s).
	if DisplayServer.get_name() == "headless":
		return
	WorkerThreadPool.add_task(_render_both)

func _render_both() -> void:
	var d := day_loop()
	var n := night_loop()
	_attach.call_deferred(d,n)

func _attach(d: AudioStreamWAV, n: AudioStreamWAV) -> void:
	if is_inside_tree():
		day.stream = d
		night.stream = n

func set_night(amount: float) -> void:
	_fade(day,1.0-amount)
	_fade(night,amount)

func _fade(p: AudioStreamPlayer, gain: float) -> void:
	if p.stream == null:
		return
	p.volume_db = level_db + linear_to_db(maxf(gain,.0001))
	if gain > .01 and not p.playing:
		p.play()
	elif gain <= .01 and p.playing:
		p.stop()

static func day_loop() -> AudioStreamWAV:
	if _day == null:
		_day = _render(false)
	return _day

static func night_loop() -> AudioStreamWAV:
	if _night == null:
		_night = _render(true)
	return _night

static func _render(is_night: bool) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9311 if is_night else 7703
	var frames := int(RATE*LOOP_SECONDS)
	var buf := PackedFloat32Array()
	buf.resize(frames)
	# Breeze: slow swelling filtered noise (loops cleanly: swell uses whole cycles).
	var low := 0.0
	var lower := 0.0
	for i in frames:
		var t := float(i)/RATE
		low += .02*(rng.randf_range(-1,1)-low)
		lower += .08*(low-lower)
		var swell := .55+.45*sin(TAU*t*2.0/LOOP_SECONDS)*sin(TAU*t*3.0/LOOP_SECONDS+1.0)
		buf[i] = lower*(1.6 if is_night else 1.2)*swell
	if is_night:
		# Crickets: a few chirpers at different pitches and rhythms.
		for c in 3:
			var pitch := rng.randf_range(4200,5200)
			var rate := rng.randf_range(2.2,3.4)
			var phase := rng.randf()
			var gain := rng.randf_range(.05,.09)
			for i in frames:
				var t := float(i)/RATE
				var beat := fmod(t*rate+phase,1.0)
				var env := 0.0
				if beat < .28:
					env = (.5+.5*sin(TAU*beat*30.0)) * sin(PI*beat/.28)
				buf[i] += sin(TAU*pitch*t)*env*gain
	else:
		# Little bird phrases scattered through the loop.
		for b in 9:
			var at := rng.randf_range(.5,LOOP_SECONDS-2.0)
			var base := rng.randf_range(2600,4200)
			var notes := rng.randi_range(2,5)
			for n in notes:
				var up := rng.randf() < .5
				_tone(buf,at+n*.13,.09,base*(1.0 if up else 1.25),base*(1.3 if up else .95),rng.randf_range(.05,.09))
	var data := PackedByteArray()
	data.resize(frames*2)
	for i in frames:
		data.encode_s16(i*2,roundi(clampf(buf[i],-1,1)*30000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = frames
	return stream

static func _tone(buf: PackedFloat32Array, start: float, length: float, f0: float, f1: float, gain: float) -> void:
	var a := int(start*RATE)
	var n := int(length*RATE)
	var phase := 0.0
	for k in n:
		var i := a+k
		if i >= buf.size():
			return
		var u := float(k)/n
		phase += TAU*lerpf(f0,f1,u)/RATE
		var env := sin(PI*u)*minf(1.0,u*20.0)
		buf[i] += (sin(phase)+.25*sin(phase*2.0))*env*gain
