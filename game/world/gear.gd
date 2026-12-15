extends RefCounted

const Forge = preload("res://world/sword_forge.gd")
## Just outside town where the wagon road leaves (Nick: not at the Hearth).
const RACK := Vector3(74.0, 0, 10.5)
const REACH := 2.4
static var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/gear.json")).levels


static func rack(town: Dictionary) -> Vector3:
	if town.get("story_gates",false):
		var smith = preload("res://world/evening/smith.gd")
		return smith.Town.ground(smith.site(town)+Vector2(3.85,-1.5))
	return RACK

static func near_rack(at: Vector3, town := {}) -> bool:
	return at.distance_to(rack(town) + Vector3.UP * 0.95) <= REACH


static func starter() -> Dictionary:
	return {"kind":"sword", "pick":{"whole":1}, "hits":{"sword":0, "hammer":0}}


static func valid_pick(pick: Dictionary) -> bool:
	var keys := ["whole"] if pick.has("whole") else Forge.PARTS
	if pick.size() != keys.size():
		return false
	for key in keys:
		var tier: Variant = pick.get(key)
		if not (tier is int or tier is float) or not is_finite(float(tier)) or not Forge.tiers().has(int(tier)) or int(tier) != tier:
			return false
	return true


# JSON numbers arrive as floats. Dictionary equality in the tier picker
# needs the same integer keys and values as the forge catalog.
static func normalize(pick: Dictionary) -> Dictionary:
	var out := {}
	for key in pick:
		out[key] = int(pick[key])
	return out


static func choose(gear: Dictionary, at: Vector3, kind: String, pick: Dictionary, town := {}) -> bool:
	if not near_rack(at,town) or kind not in ["hammer", "sword"]:
		return false
	if kind == "sword":
		if not valid_pick(pick):
			return false
		gear.pick = normalize(pick)
	gear.kind = kind
	return true


static func level(hits: int) -> int:
	for row: Dictionary in levels:
		if hits < int(row.hits):
			return int(row.level) - 1
	return levels.size()


static func landed(gear: Dictionary, kind: String) -> String:
	var hits := int(gear.hits[kind]) + 1
	gear.hits[kind] = hits
	if level(hits) > level(hits - 1):
		return "%s mastery %d" % [kind.capitalize(), level(hits)]
	return ""
