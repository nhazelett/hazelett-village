extends RefCounted
## Host-owned carried items and satchels. The village stockpile is separate.
const Ground = preload("res://world/ground.gd")
const Feel = preload("res://world/feel.gd")
const DROPPABLE := ["material","food","fur","loose_pickup"]
const AREAS_PATH := "res://world/data/areas.json"
static var areas: Array = JSON.parse_string(FileAccess.get_file_as_string(AREAS_PATH)).get("areas",[])

var drop_collected := false
var players := {}
var carried := {}
var satchels := {}

func snapshot() -> Dictionary:
	return {"drop_collected":drop_collected,"players":players,"carried":carried,"satchels":satchels}

func restore(data: Dictionary) -> void:
	drop_collected = data.get("drop_collected",false)
	players = data.get("players",{}).duplicate(true)
	carried = data.get("carried",{}).duplicate(true)
	satchels = data.get("satchels",{}).duplicate(true)

static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= 0

static func _point_valid(value: Variant) -> bool:
	if not value is Array or value.size()!=3 or not value.all(func(n): return (n is int or n is float) and is_finite(n)):
		return false
	return maxf(absf(value[0]),absf(value[2])) <= Ground.HALF_SIZE

static func _items_valid(value: Variant) -> bool:
	return value is Array and value.all(_item_valid)

static func _item_valid(item: Variant) -> bool:
	if not item is Dictionary or not item.get("id") is String or not item.get("kind") is String:
		return false
	return _number(item.get("count")) and int(item.count)==item.count and item.count>0

static func valid(data: Variant) -> bool:
	if not data is Dictionary or not data.get("drop_collected") is bool:
		return false
	for section in ["players","carried","satchels"]:
		if not data.get(section) is Dictionary:
			return false
	for state: Variant in data.players.values():
		if not state is Dictionary or not _number(state.get("health")) or not _number(state.get("stamina")) or not _number(state.get("refill_wait")):
			return false
		if not state.get("fall") is String or not (_point_valid(state.get("respawn_at")) or state.get("respawn_at")==[]):
			return false
	for stack: Variant in data.carried.values():
		if not _items_valid(stack):
			return false
	for id: Variant in data.satchels:
		var bag: Variant = data.satchels[id]
		if not id is String or not id.is_valid_hex_number(false) or id.begins_with("-") or id.begins_with("+"):
			return false
		if not bag is Dictionary or not bag.get("owner") is String or not _point_valid(bag.get("at")) or not _items_valid(bag.get("items")):
			return false
	return true

static func droppable(item: Dictionary) -> bool:
	return item.get("kind") in DROPPABLE and not item.get("unique",false) and not item.get("maker_tagged",false) and not item.has("maker") and not item.has("maker_id")

func add(owner: String, item: Dictionary) -> bool:
	if owner.is_empty() or not _items_valid([item]):
		return false
	var items: Array = carried.get(owner,[])
	var fields := item.duplicate(true)
	fields.erase("count")
	for previous: Dictionary in items:
		var identity := previous.duplicate()
		identity.erase("count")
		if identity == fields:
			previous.count += item.count
			return true
	items.append(item.duplicate(true))
	carried[owner] = items
	return true

static func point(at: Array) -> Vector3:
	return Vector3(at[0],at[1],at[2])

static func drop_point(fell: Vector3) -> Vector3:
	var flat := Vector2(fell.x,fell.z)
	for area: Dictionary in areas:
		var b: Array = area.bounds
		if Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1]).has_point(flat):
			var e: Array = area.entrance
			return Vector3(e[0],Ground.height_at(e[0],e[1]),e[1])
	return fell

func drop(owner: String, at: Vector3) -> String:
	if not drop_collected:
		return ""
	var items: Array = carried.get(owner,[])
	var loot := items.filter(droppable)
	if loot.is_empty():
		return ""
	var place := drop_point(at)
	var bag_id := Crypto.new().generate_random_bytes(12).hex_encode()
	satchels[bag_id] = {"owner":owner,"at":[place.x,place.y,place.z],"items":loot}
	carried[owner] = items.filter(func(item): return not droppable(item))
	return bag_id

func take(id: String, owner: String, origin: Vector3) -> bool:
	var bag: Dictionary = satchels.get(id,{})
	if bag.get("owner") != owner or not origin.is_finite():
		return false
	if origin.distance_to(point(bag.at)) > float(Feel.get_value("health","pickup_reach")):
		return false
	for item: Dictionary in bag.items:
		add(owner,item)
	satchels.erase(id)
	return true

func visible_bags() -> Dictionary:
	var result := {}
	for id: String in satchels:
		var bag: Dictionary = satchels[id]
		result[id] = {"owner":bag.owner,"at":bag.at}
	return result
