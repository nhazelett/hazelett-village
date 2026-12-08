extends RefCounted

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


func append(actor: String, verb: String, target: String, pos: Variant, details: Dictionary) -> void:
	var row := {"v": VERSION, "ts": utc(), "game_day": 0, "actor": actor, "verb": verb,
		"target": target, "pos": pos, "details": details}
	var written := _file.store_line(JSON.stringify(row, "", false, true))
	_file.flush()
	if not written or _file.get_error() != OK:
		SessionLog.sink.write_line("ERROR", "Could not append event %s to %s." % [verb, _file.get_path()])


func close() -> void:
	if _file:
		_file.close()
		_file = null
