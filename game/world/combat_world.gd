extends RefCounted
## Host-owned carried items and satchels. The village stockpile is separate.
const Ground = preload("res://world/ground.gd")
const Feel = preload("res://world/feel.gd")
const DROPPABLE := ["material","food","fur","loose_pickup"]
const Areas = preload("res://world/world_areas.gd")

var drop_collected := false
var players := {}
var carried := {}
var satchels := {}
var lit := {}
## Red boxes waiting on the ground. Anyone may take one: first to reach it keeps it.
var red_boxes := {}
const RED_BOX := {"id":"red_box","kind":"red_box","count":1,"unique":true}

func snapshot() -> Dictionary:
	return {"lit":lit.duplicate(),"drop_collected":drop_collected,"players":players,"carried":carried,"satchels":satchels,"red_boxes":red_boxes}


func restore(data: Dictionary) -> void:
	drop_collected = data.get("drop_collected",false)
	players = data.get("players",{}).duplicate(true)
	carried = data.get("carried",{}).duplicate(true)
	lit = data.get("lit",{}).duplicate()
	satchels = data.get("satchels",{}).duplicate(true)
	red_boxes = data.get("red_boxes",{}).duplicate(true)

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
	if not data.get("lit",{}) is Dictionary:
		return false
	for key in data.get("lit",{}):
		if typeof(key) not in [TYPE_STRING,TYPE_STRING_NAME] or not data.lit[key] is bool or not data.lit[key]:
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
	# Older saves have no red boxes; that's fine.
	var boxes: Variant = data.get("red_boxes",{})
	if not boxes is Dictionary:
		return false
	for id: Variant in boxes:
		if not id is String or not id.is_valid_hex_number(false) or not boxes[id] is Dictionary or not _point_valid(boxes[id].get("at")):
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
	var area := Areas.at(fell)
	if area.is_empty():
		return fell
	var e: Array = area.entrance
	return Vector3(e[0],Ground.height_at(e[0],e[1]),e[1])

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


## Host only. Puts a red box on the ground at the spot; returns its id.
func drop_red_box(at: Vector3) -> String:
	if not at.is_finite():
		return ""
	var id := Crypto.new().generate_random_bytes(12).hex_encode()
	red_boxes[id] = {"at":[at.x,at.y,at.z]}
	return id

## Host only. The first player in reach gets the whole box as one unopened red box.
func take_red_box(id: String, owner: String, origin: Vector3) -> bool:
	var box: Dictionary = red_boxes.get(id,{})
	if box.is_empty() or owner.is_empty() or not origin.is_finite():
		return false
	if origin.distance_to(point(box.at)) > float(Feel.get_value("health","pickup_reach")):
		return false
	red_boxes.erase(id)
	return add(owner,RED_BOX)

func visible_red_boxes() -> Dictionary:
	return red_boxes.duplicate(true)

func red_boxes_held(owner: String) -> int:
	for item: Dictionary in carried.get(owner,[]):
		if item.get("kind")=="red_box":
			return int(item.count)
	return 0
