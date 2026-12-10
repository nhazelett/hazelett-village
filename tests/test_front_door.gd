extends GutTest
const Slots = preload("res://network/player_slots.gd")
const LocalPrefs = preload("res://ui/preferences.gd")
const Hint = preload("res://ui/controls_hint.gd")
var old_config: ConfigFile
var old_path: String
var old_values: Dictionary
var temp := "user://a12-test.cfg"

func before_each() -> void:
	old_config = Preferences.config
	old_path = Preferences.path
	old_values = Preferences.values.duplicate()
	Preferences.config = ConfigFile.new()
	Preferences.path = temp
	Preferences.values = Preferences.DEFAULTS.duplicate()

func after_each() -> void:
	Preferences.config = old_config
	Preferences.path = old_path
	Preferences.values = old_values
	Preferences.apply()
	if FileAccess.file_exists(temp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))

func test_late_joiners_wrap_to_the_next_available_color() -> void:
	var occupied := []
	for i in Slots.count():
		var shade := Slots.available_color(7,occupied)
		assert_eq(shade,1+posmod(6+i,8))
		assert_false(occupied.has(shade))
		occupied.append(shade)
	assert_eq(Slots.available_color(7,occupied),0)
	occupied.erase(2)
	assert_eq(Slots.available_color(8,occupied),2)

func test_settings_and_player_card_reload_and_change_the_real_music_bus() -> void:
	Preferences.set_option("sensitivity",1.65)
	Preferences.set_option("invert_y",true)
	Preferences.set_option("music",.35)
	Preferences.set_option("effects",0.0)
	Preferences.set_option("master",.65)
	Preferences.set_option("fullscreen",true)
	Preferences.set_option("hint",false)
	var music := AudioServer.get_bus_index("Music")
	var effects := AudioServer.get_bus_index("Effects")
	assert_gt(music,0)
	assert_gt(effects,0)
	assert_almost_eq(db_to_linear(AudioServer.get_bus_volume_db(music)),.35,.001)
	assert_true(AudioServer.is_bus_mute(effects))
	assert_true(AudioServer.get_bus_send(music)==&"Master")
	var prefs := LocalPrefs.new()
	autofree(prefs)
	prefs.load_file(temp)
	prefs.load_card("family")
	prefs.save_card("Hazel",5)
	var restored := LocalPrefs.new()
	autofree(restored)
	restored.load_file(temp)
	assert_eq(restored.load_card("family"),{"name":"Hazel","color":5,"ready":true})
	assert_almost_eq(float(restored.values.sensitivity),1.65,.001)
	assert_true(restored.values.invert_y)
	assert_almost_eq(float(restored.values.music),.35,.001)
	assert_false(restored.load_card("someone-else").ready)
	assert_eq(restored.values, Preferences.values)

func test_hint_times_out_across_visits_or_finishes_all_actions_and_can_be_reenabled() -> void:
	var hint := Hint.new()
	add_child_autofree(hint)
	hint.start("village-a","p1")
	hint.record("walk")
	hint.advance(100)
	hint.persist()
	hint.start("village-a","p1")
	assert_true(hint.done.has("walk"))
	hint.advance(79.9)
	assert_false(hint.finished())
	hint.advance(.1)
	assert_true(hint.finished())
	assert_true(hint.fading)
	await get_tree().create_timer(.6).timeout
	assert_false(hint.visible)
	hint.start("village-a","p1")
	assert_false(hint.visible)
	hint.start("village-b","p1")
	assert_true(hint.visible)
	for action: String in Hint.ACTIONS:
		hint.record(action)
	assert_true(hint.finished())
	await get_tree().create_timer(.6).timeout
	assert_false(hint.visible)
	Preferences.set_option("hint",false)
	Preferences.set_option("hint",true)
	hint.start("village-b","p1")
	assert_true(hint.visible)
	assert_eq(hint.elapsed,0.0)
	assert_true(hint.done.is_empty())
