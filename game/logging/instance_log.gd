extends Logger

var path: String
var used_fallback: bool = false
var _file: FileAccess
var _instance: int
var _mutex := Mutex.new()


func open_session(primary: String, fallback: String, session: String, instance: int) -> bool:
	_instance = instance
	for root in [primary, fallback]:
		if FileAccess.file_exists(str(root)):
			continue
		var directory := str(root).path_join(session)
		var candidate := directory.path_join("instance-%d.log" % instance)
		if DirAccess.make_dir_recursive_absolute(directory) != OK:
			continue
		var mode := FileAccess.READ_WRITE if FileAccess.file_exists(candidate) else FileAccess.WRITE
		_file = FileAccess.open(candidate, mode)
		if _file == null:
			continue
		_file.seek_end()
		path = candidate
		used_fallback = root == fallback and primary != fallback
		if used_fallback:
			write_line("WARN", "Log folder beside executable is not writable: %s. Using user://logs (%s)." % [primary, fallback])
		return true
	return false


func write_line(level: String, message: String) -> void:
	_mutex.lock()
	if _file != null:
		var now := Time.get_unix_time_from_system()
		var stamp := "%s.%03dZ" % [Time.get_datetime_string_from_unix_time(int(now)), int(fmod(now, 1.0) * 1000)]
		var prefix := "%s [%s] [instance=%d] " % [stamp, level, _instance]
		var lines := message.replace("\r\n", "\n").replace("\r", "\n").trim_suffix("\n")
		_file.seek_end()
		for line in lines.split("\n"):
			_file.store_line(prefix + line)
		_file.flush()
	_mutex.unlock()


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
	var level := "WARN" if error_type == Logger.ERROR_TYPE_WARNING else "ERROR"
	var detail := rationale if not rationale.is_empty() else code
	write_line(level, "%s (%s:%d %s)" % [detail, file, line, function])


func _log_message(message: String, error: bool) -> void:
	write_line("ERROR" if error else "INFO", message)


func close() -> void:
	_mutex.lock()
	_file = null
	_mutex.unlock()
