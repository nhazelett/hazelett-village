extends GutTest
const Keys = preload("res://ui/bindings.gd")

func test_swap_and_reload_per_card() -> void:
	var before := Keys.snapshot()
	var table := before.duplicate(true)
	Keys.replace(table,"jump",0,before.run[0])
	assert_eq(table.run[0],before.jump[0])
	assert_eq(table.jump[0],before.run[0])
	Keys.replace(table,"jump",0,KEY_F8)
	assert_eq(table.jump[0],before.run[0])
	var cfg := ConfigFile.new()
	cfg.set_value("controls","a",table)
	var path := "user://controls-test-%d.cfg"%OS.get_process_id()
	assert_eq(cfg.save(path),OK)
	var reopened := ConfigFile.new()
	assert_eq(reopened.load(path),OK)
	Keys.load_for(reopened,"a")
	assert_eq(Keys.snapshot().jump,table.jump)
	Keys.load_for(reopened,"b")
	assert_eq(Keys.snapshot(),Keys.defaults)
	Keys.apply(before)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_all_controls_named_and_forge_reserved() -> void:
	var names: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://ui/control_names.json"))
	var table := Keys.snapshot()
	for action in table:
		assert_true(not str(names.get(action,"")).is_empty(),str(action))
	var original: int = table.jump[0]
	Keys.replace(table,"jump",0,KEY_F12)
	assert_eq(table.jump[0],original)
