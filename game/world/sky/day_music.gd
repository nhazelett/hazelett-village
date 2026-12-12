extends Node
## Daytime music for the home valley (Nick, 2026-12-12). Plays only in the
## day after the Mayor's morning, softly, in a shuffled rotation with long quiet
## gaps. Dusk: the song fades out before the band gathers at the Hearth. Dawn:
## the first song starts a few seconds after night ends. Dips while someone
## talks or a scene plays, and stays silent inside Whisperwood (its own music).
const DATA_PATH := "res://world/data/valley_music.json"
const DAY := 300.0 # first half of SkyDriver.CYCLE
static var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
var music := AudioStreamPlayer.new()
var _bag: Array[String] = []
var _last := ""
var _wait := 0.0
var _level := 0.0 # 0..1 fade
var _duck := 0.0
var _was_day := false
## Headless copies (tests, servers) have no audio: never load or hold streams there.
var headless := DisplayServer.get_name() == "headless"

func _ready() -> void:
	music.bus = &"Music"
	music.volume_db = -80.0
	add_child(music)
	music.finished.connect(func(): _wait = randf_range(float(data.gap[0]),float(data.gap[1])))

static func rotation() -> Array[String]:
	var list: Array[String] = []
	for path in data.streams:
		if ResourceLoader.exists(str(path),"AudioStream"):
			list.append(str(path))
	return list

func next_track() -> String:
	if _bag.is_empty():
		_bag = rotation()
		_bag.shuffle()
		if _bag.size() > 1 and _bag[0] == _last:
			_bag.append(_bag.pop_front())
	if _bag.is_empty():
		return ""
	_last = _bag.pop_front()
	return _last

## day_t: seconds since this day's sunrise (0..DAY), or -1 when it isn't day.
static func allowed(day_t: float, night: float, in_woods: bool) -> bool:
	return day_t >= 0.0 and night < float(data.night_off) and not in_woods

static func may_start(day_t: float, length: float) -> bool:
	return day_t + minf(length,DAY*0.5) <= DAY*float(data.latest_start) or day_t < DAY*0.1

func update(day_t: float, night: float, in_woods: bool, focused: bool, delta: float) -> void:
	if headless:
		return
	var on := allowed(day_t,night,in_woods)
	if on and not _was_day:
		_wait = float(data.first_delay)
	_was_day = on
	if on and not music.playing and _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			var path := next_track()
			if path != "":
				var stream: AudioStream = load(path)
				if may_start(day_t,stream.get_length()):
					music.stream = stream
					_level = 0.0
					music.play()
	var target := 1.0 if on else 0.0
	var rate := delta/float(data.fade_in if on else data.fade_out)
	_level = move_toward(_level,target,rate)
	_duck = move_toward(_duck,1.0 if focused else 0.0,delta/1.2)
	if music.playing:
		if _level <= 0.0 and not on:
			music.stop()
			return
		music.volume_db = float(data.volume_db) + float(data.duck_db)*_duck + linear_to_db(maxf(_level,.0001))
