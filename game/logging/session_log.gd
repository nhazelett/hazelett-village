extends Node

const SessionArgs = preload("res://logging/session_args.gd")
const InstanceLog = preload("res://logging/instance_log.gd")

var build_label := "v%s" % ProjectSettings.get_setting("application/config/version")
var arguments: SessionArgs
var sink := InstanceLog.new()
var _next_fps_ms: int


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var engine_args := OS.get_cmdline_args()
	var user_args := OS.get_cmdline_user_args()
	arguments = SessionArgs.new(engine_args + user_args)
	if arguments.session.is_empty():
		var now := Time.get_unix_time_from_system()
		var stamp := Time.get_datetime_string_from_unix_time(int(now)).replace(":", "-")
		arguments.session = "%s-%03dZ-%d" % [stamp, int(fmod(now, 1.0) * 1000), OS.get_process_id()]
	var primary := OS.get_executable_path().get_base_dir().path_join("logs")
	if not sink.open_session(primary, ProjectSettings.globalize_path("user://logs"), arguments.session, arguments.instance):
		push_error("Cannot open an instance log beside the executable or in user://logs.")
		return
	OS.add_logger(sink)
	sink.write_line("INFO", "Startup pid=%d game=%s godot=%s os=%s %s" % [
		OS.get_process_id(), build_label,
		Engine.get_version_info().string, OS.get_name(), OS.get_version()])
	var headless := DisplayServer.get_name() == "headless"
	var gpu := "headless" if headless else RenderingServer.get_video_adapter_name()
	sink.write_line("INFO", "GPU=%s" % gpu)
	sink.write_line("INFO", "Command line: engine=%s user=%s" % [JSON.stringify(engine_args), JSON.stringify(user_args)])
	if OS.has_environment("HAZELETT_LAUNCH_ARGS"):
		sink.write_line("INFO", "Launcher command line: %s" % OS.get_environment("HAZELETT_LAUNCH_ARGS"))
	sink.write_line("INFO", "Parsed instance=%d autojoin=%s session=%s" % [arguments.instance, arguments.autojoin, arguments.session])
	var window := get_window()
	window.title = "Hazelett Village - Player %d" % arguments.instance
	sink.write_line("INFO", "Window title: %s" % window.title)
	if arguments.autojoin and not headless:
		_tile_window.call_deferred(window)
	_next_fps_ms = Time.get_ticks_msec() + 10000


func _tile_window(window: Window) -> void:
	var desktop := DisplayServer.screen_get_usable_rect(DisplayServer.SCREEN_PRIMARY)
	# Extra local windows use the next page of the same family 2-by-2 layout.
	var grid := Vector2i(2, 2)
	@warning_ignore("integer_division")
	var half := desktop.size / grid
	var index := (arguments.instance - 1) % (grid.x * grid.y)
	@warning_ignore("integer_division")
	var cell := Vector2i(index % grid.x, index / grid.x)
	var frame := window.get_size_with_decorations() - window.size
	var inset := window.position - window.get_position_with_decorations()
	window.size = (half - frame).max(Vector2i.ONE)
	window.position = desktop.position + cell * half + inset
	sink.write_line("INFO", "Window bounds: position=%s size=%s work_area=%s" % [
		window.get_position_with_decorations(), window.get_size_with_decorations(), desktop])


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now >= _next_fps_ms and not sink.path.is_empty():
		sink.write_line("INFO", "FPS=%d" % Engine.get_frames_per_second())
		_next_fps_ms = now + 10000


func _exit_tree() -> void:
	if not sink.path.is_empty():
		sink.write_line("INFO", "Shutdown")
		OS.remove_logger(sink)
		sink.close()
