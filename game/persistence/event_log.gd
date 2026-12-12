extends RefCounted

signal written(event: Dictionary)

const VERSION := 1
var _file: FileAccess


static func utc() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"


func open(path: String) -> Error:
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE
	_file = FileAccess.open(path, mode)
	if not _file:
		return FileAccess.get_open_error()
	_file.seek_end()
	return OK


static func row(actor: String, verb: String, target: String, pos: Variant, details: Dictionary) -> Dictionary:
	var ms := floori(Time.get_unix_time_from_system() * 1000.0)
	var stamp := "%s.%03dZ" % [Time.get_datetime_string_from_unix_time(floori(ms / 1000.0)), ms % 1000]
	return {"v": VERSION, "ts": stamp, "game_day": 0, "actor": actor, "verb": verb,
		"target": target, "pos": pos, "details": details}
	
func append(actor: String, verb: String, target: String, pos: Variant, details: Dictionary) -> void:
	write(row(actor, verb, target, pos, details))


func write(event: Dictionary) -> bool:
	var stored := _file.store_line(JSON.stringify(event, "", false, true))
	_file.flush()
	if not stored or _file.get_error() != OK:
		SessionLog.sink.write_line("ERROR", "Could not append event %s to %s." % [event.verb, _file.get_path()])
		return false
	written.emit(event)
	return true


func close() -> void:
	if _file:
		_file.close()
		_file = null
