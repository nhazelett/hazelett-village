extends RefCounted

const Data = preload("res://world/critter_data.gd")
const Ground = preload("res://world/ground.gd")

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)

static func _point(value: Variant) -> bool:
	return value is Array and value.size() == 3 and value.all(_number) and (
		maxf(absf(value[0]),absf(value[2])) <= Ground.HALF_SIZE)

static func valid(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for id: Variant in value:
		var row: Variant = value[id]
		if not id is String or not row is Dictionary or not Data.rules.species.has(row.get("species")):
			return false
		if not row.get("zone") is String or not _point(row.get("at")) or not _point(row.get("home")):
			return false
		if not _number(row.get("yaw")) or not _number(row.get("health")) or not _number(row.get("respawn_at")):
			return false
		if row.health < 0 or row.health > Data.rules.species[row.species].health or (row.health == 0 and row.respawn_at < 0):
			return false
	return true

# Earlier saves used higher health caps. Keep wounds and defeated slots,
# and leave corrupt or out-of-range rows for the normal validator.
static func fit_old_health(value: Variant) -> void:
	if not value is Dictionary:
		return
	const OLD := {"thornling":35, "whisperwood_boar":100, "mossback":140}
	for row in value.values():
		if row is Dictionary and row.get("species") is String and OLD.has(row.species) and _number(row.get("health")):
			if row.health > Data.rules.species[row.species].health and row.health <= OLD[row.species]:
				row.health = Data.rules.species[row.species].health
