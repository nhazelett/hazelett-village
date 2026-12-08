extends GutTest

const Slots = preload("res://network/player_slots.gd")
const SessionArgs = preload("res://logging/session_args.gd")
const InstanceLog = preload("res://logging/instance_log.gd")
const SESSION := "2026-01-01T00-00-00-000Z-test"

var root: String
var sink: InstanceLog


func before_each() -> void:
	root = ProjectSettings.globalize_path("user://logger-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	sink = InstanceLog.new()


func after_each() -> void:
	sink.close()
	for folder in ["primary", "fallback"]:
		var base := root.path_join(folder)
		for path in [base.path_join(SESSION).path_join("instance-2.log"), base.path_join(SESSION), base]:
			if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
				DirAccess.remove_absolute(path)
	if DirAccess.dir_exists_absolute(root):
		DirAccess.remove_absolute(root)


func test_parses_instance_autojoin_and_session() -> void:
	var args := SessionArgs.new(["--autojoin", "--instance=3", "--session=" + SESSION])
	assert_eq(args.instance, 3)
	assert_true(args.autojoin)
	assert_eq(args.session, SESSION)


func test_every_player_slot_can_autojoin() -> void:
	for slot in range(1, Slots.count() + 1):
		var parsed := SessionArgs.new(["--instance=%d" % slot, "--autojoin"])
		assert_eq(parsed.instance, slot)
		assert_true(parsed.autojoin)


func test_defaults_and_invalid_arguments() -> void:
	for value in ["", "zero", "-1", "0", str(Slots.count() + 1)]:
		var args := SessionArgs.new(["--instance=" + value, "--session=2/../escape", "--other"])
		assert_eq(args.instance, 1)
		assert_false(args.autojoin)
		assert_eq(args.session, "")


func test_creates_file_formats_every_line_and_preserves_rejoins() -> void:
	var primary := root.path_join("primary")
	var fallback := root.path_join("fallback")
	assert_true(sink.open_session(primary, fallback, SESSION, 2))
	assert_file_exists(primary.path_join(SESSION).path_join("instance-2.log"))
	sink.write_line("INFO", "first\r\nsecond")
	sink.close()
	assert_true(sink.open_session(primary, fallback, SESSION, 2))
	sink.write_line("WARN", "third")
	var lines := FileAccess.get_file_as_string(sink.path).strip_edges().split("\n")
	assert_eq(lines.size(), 3)
	var format := RegEx.create_from_string(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z \[(INFO|WARN)\] \[instance=2\] ")
	for line in lines:
		assert_not_null(format.search(line))
	assert_true(lines[0].ends_with(" first"))
	assert_true(lines[1].ends_with(" second"))
	assert_true(lines[2].ends_with(" [WARN] [instance=2] third"))


func test_fallback_explains_where_the_log_went() -> void:
	DirAccess.make_dir_recursive_absolute(root)
	var primary := root.path_join("primary")
	FileAccess.open(primary, FileAccess.WRITE).close()
	assert_true(sink.open_session(primary, root.path_join("fallback"), SESSION, 2))
	assert_true(sink.used_fallback)
	assert_string_contains(FileAccess.get_file_as_string(sink.path), "Using user://logs")


func test_godot_warning_and_error_reach_the_file() -> void:
	assert_true(sink.open_session(root.path_join("primary"), root.path_join("fallback"), SESSION, 2))
	OS.add_logger(sink)
	push_warning("test warning from the engine stream")
	push_error("test error from the engine stream")
	OS.remove_logger(sink)
	assert_push_warning("test warning from the engine stream")
	assert_push_error("test error from the engine stream")
	var content := FileAccess.get_file_as_string(sink.path)
	assert_string_contains(content, "[WARN] [instance=2] test warning from the engine stream")
	assert_string_contains(content, "[ERROR] [instance=2] test error from the engine stream")
