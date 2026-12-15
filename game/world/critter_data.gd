extends RefCounted

const PATH := "res://world/data/critters.json"
const LOOT_PATH := "res://world/data/drops/010-critter-loot.json"
const VARIANTS_PATH := "res://art/meshy/creatures/variants.json"
static var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
static var loot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LOOT_PATH)).loot
static var variants: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VARIANTS_PATH))

static func model_path(species: String, id: String) -> String:
	if species=="old_stump":
		return "res://art/meshy/creatures/old_stump.glb"
	var looks: Array = variants.get(species, [])
	if looks.is_empty():
		return "res://art/meshy/animals/%s.glb" % rules.species[species].animal
	return looks[posmod(id.hash(), looks.size())]

static func valid_items(value: Variant) -> bool:
	return value is Array and not value.is_empty() and value.all(func(item):
		return (item is Dictionary and item.get("id") is String and item.get("kind") in ["fur","food","material"] and
			(item.get("count") is int or item.get("count") is float) and is_finite(item.count) and
			item.count == floorf(item.count) and item.count > 0))

static func point(value: Array) -> Vector3:
	return Vector3(value[0],value[1],value[2])

static func coords(value: Vector3) -> Array:
	return [value.x,value.y,value.z]
