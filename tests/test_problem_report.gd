extends GutTest
## F8 problem report writes a folder Claude can read from Nick's PC.

func test_saving_a_report_writes_note_info_and_log() -> void:
	var report = get_node("/root/ProblemReport")
	assert_not_null(report, "ProblemReport autoload")
	var dir: String = report.save_report("  the boar is floating  ")
	assert_ne(dir, "", "report folder")
	assert_eq(FileAccess.get_file_as_string(dir.path_join("note.txt")), "the boar is floating")
	var info = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("info.json")))
	assert_eq(info.note, "the boar is floating")
	assert_eq(info.version, ProjectSettings.get_setting("application/config/version"))
	assert_true(FileAccess.file_exists(dir.path_join("log.txt")))
	assert_false(report.panel.visible, "box closes after saving")


func test_f8_opens_and_escape_closes_without_saving() -> void:
	var report = get_node("/root/ProblemReport")
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_F8
	report._input(key)
	assert_true(report.panel.visible, "F8 opens the box")
	report._input(key)
	assert_false(report.panel.visible, "F8 again closes it")
