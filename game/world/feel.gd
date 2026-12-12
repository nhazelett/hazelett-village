extends RefCounted
## C1: reads game/world/data/feel.json once. Every movement timing lives there
## so tuning never needs a code change (see docs/milestones/C1-movement.md).
##
## Feel lab (F7, testing tools): Nick drags sliders in game. Changes live in
## an override layer on top of feel.json; "Save" writes only the changed
## numbers to user://feel_lab.json, which loads again next launch. Claude
## copies a saved file into feel.json to lock it in for everyone
## (docs/milestones/C1-feel-lab.md).
const PATH := "res://world/data/feel.json"
static var overrides_path := "user://feel_lab.json"
static var _data: Dictionary
static var _overrides: Dictionary
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_data = parsed if parsed is Dictionary else {}
	var moves: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/moveset.json"))
	if moves is Dictionary:
		_data["combat_flow"] = moves.get("combat_flow", {})
	_overrides = {}
	if FileAccess.file_exists(overrides_path):
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(overrides_path))
		if saved is Dictionary and saved.get("values") is Dictionary:
			_overrides = saved.values


static func get_value(group: String, key: String = "") -> Variant:
	_load()
	if key == "":
		if _overrides.has(group) and not (_overrides[group] is Dictionary):
			return _overrides[group]
		var whole: Variant = _data.get(group)
		if whole is Dictionary and _overrides.get(group) is Dictionary:
			whole = whole.duplicate()
			whole.merge(_overrides[group], true)
		return whole
	if _overrides.get(group) is Dictionary and _overrides[group].has(key):
		return _overrides[group][key]
	var value: Variant = _data.get(group)
	return value.get(key) if value is Dictionary else null


static func number(group: String, key: String = "", fallback := 0.0) -> float:
	var value: Variant = get_value(group, key)
	return float(value) if value is float or value is int else fallback


## The file's own value, ignoring the lab.
static func default_value(group: String, key: String = "") -> Variant:
	_load()
	var value: Variant = _data.get(group)
	if key == "":
		return value
	return value.get(key) if value is Dictionary else null


## The clip the game plays for a slot ("walk", "roll", "hit_light"...).
static func clip(slot: String) -> StringName:
	var name: Variant = get_value("clips", slot)
	return StringName(name) if name is String else &""


static func set_value(group: String, key: String, value: Variant) -> void:
	_load()
	if key == "":
		if value == _data.get(group):
			_overrides.erase(group)
		else:
			_overrides[group] = value
		return
	var defaults: Variant = _data.get(group)
	var same: bool = defaults is Dictionary and defaults.has(key) and _same(defaults[key], value)
	if same:
		if _overrides.get(group) is Dictionary:
			_overrides[group].erase(key)
			if _overrides[group].is_empty():
				_overrides.erase(group)
		return
	if not (_overrides.get(group) is Dictionary):
		_overrides[group] = {}
	_overrides[group][key] = value


static func _same(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	return a == b


static func is_changed(group: String, key: String = "") -> bool:
	_load()
	if key == "":
		return _overrides.has(group)
	return _overrides.get(group) is Dictionary and _overrides[group].has(key)


static func changes() -> Dictionary:
	_load()
	return _overrides.duplicate(true)


static func reset_all() -> void:
	_load()
	_overrides = {}


## Writes the lab's changes (and a dated copy in user://feel_lab/). Returns
## the dated copy's path, or "" when it could not be written.
static func save_overrides(version := "") -> String:
	_load()
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var document := {"version": version, "saved_utc": stamp, "values": _overrides}
	var text := JSON.stringify(document, "  ", true)
	var file := FileAccess.open(overrides_path, FileAccess.WRITE)
	if not file:
		return ""
	file.store_string(text)
	file.close()
	var folder := overrides_path.get_base_dir().path_join("feel_lab")
	DirAccess.make_dir_recursive_absolute(folder)
	var dated := folder.path_join("feel-%s.json" % stamp)
	var copy := FileAccess.open(dated, FileAccess.WRITE)
	if not copy:
		return ""
	copy.store_string(text)
	copy.close()
	return dated


## Tests: forget everything and read again (optionally from another file).
static func reload_from(path := "user://feel_lab.json") -> void:
	overrides_path = path
	_loaded = false
	_load()
