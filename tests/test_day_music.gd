extends GutTest
## Daytime valley music (Nick, 2026-12-12): soft, day only, off in Whisperwood.
const Day = preload("res://world/sky/day_music.gd")

func test_tracks_ship_and_sit_under_the_band() -> void:
	# Every listed song must ship; the rotation grows as Nick picks songs (Open Country, Timber and Stone, 2026-12-20).
	assert_eq(Day.rotation().size(), Day.data.streams.size(), "every listed day song ships")
	assert_gte(Day.rotation().size(), 7)
	assert_lt(float(Day.data.volume_db), -6.0, "day music stays quieter than the band")

func test_plays_by_day_only_and_never_in_the_woods() -> void:
	assert_true(Day.allowed(40.0, 0.0, false))
	assert_false(Day.allowed(-1.0, 1.0, false), "night belongs to the band")
	assert_false(Day.allowed(40.0, 0.5, false), "dusk fades it out")
	assert_false(Day.allowed(40.0, 0.0, true), "Whisperwood has its own music")

func test_no_new_song_right_before_dusk() -> void:
	assert_true(Day.may_start(5.0, 150.0), "dawn song always starts")
	assert_false(Day.may_start(200.0, 150.0), "too late in the day to start a song")

func test_fades_and_ducks() -> void:
	var m: Node = Day.new()
	add_child_autofree(m)
	m.headless = false
	m.music.stream = load(Day.rotation()[0])
	m.music.play()
	for i in 240:
		m.update(60.0, 0.0, false, false, 1.0/60.0)
	var full: float = m.music.volume_db
	for i in 180:
		m.update(60.0, 0.0, false, true, 1.0/60.0)
	assert_lt(m.music.volume_db, full - 8.0, "dips while someone talks")
	for i in 600:
		m.update(-1.0, 1.0, false, false, 1.0/60.0)
	assert_false(m.music.playing, "stopped after the dusk fade")
