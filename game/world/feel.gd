extends RefCounted
## C1: reads game/world/data/feel.json once. Every movement timing lives there
## so tuning never needs a code change (see docs/milestones/C1-movement.md).
const PATH := "res://world/data/feel.json"
static var _data: Dictionary

static func get_value(group: String, key: String = "") -> Variant:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	var value: Variant = _data.get(group)
	return value.get(key) if key != "" and value is Dictionary else value
