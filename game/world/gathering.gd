extends RefCounted
## Player-layer harvest state. Only the host decides hits and advances the play clock.
const Events = preload("res://persistence/event_log.gd")
const Registry = preload("res://world/world_registry.gd")
const REACH := 2.75
const SWING_MS := 650
const STARTER_TOOLS := {"pine":"stone_axe", "boulder":"stone_pick"}
const TOOL_DAMAGE := {"stone_axe":1, "stone_pick":1}
const MATERIAL := {"pine":"wood", "boulder":"stone"}

var sites := {} # Stable ID -> kind and damage, or kind and regrow_at (play seconds).
var stockpile := {"wood":0, "stone":0}
var play_seconds := 0.0
var regrow_seconds := 1200.0
var _ready_at := {} # One cooldown per actor across both tools and all targets.


static func strength(record: Dictionary) -> int:
	return clampi(roundi(float(record.scale) * 3.5), 3, 5) if record.kind == "pine" else 4


static func point(coords: Array) -> Vector3:
	return Vector3(coords[0], coords[1], coords[2])


func site_for(id: String, record: Dictionary) -> Dictionary:
	var site: Dictionary = sites.get(id, {})
	return site if site.get("kind") == record.kind else {}


func closest(objects: Dictionary, origin: Vector3) -> String:
	var selected := ""
	var best := REACH * REACH
	for id: String in objects:
		var record: Dictionary = objects[id]
		if not STARTER_TOOLS.has(record.kind) or site_for(id, record).has("regrow_at"):
			continue
		var distance := origin.distance_squared_to(point(record.pos))
		if distance <= best:
			best = distance
			selected = id
	return selected


func hit_event(actor: String, origin: Vector3, id: String, record: Dictionary, now_ms: int) -> Dictionary:
	if not STARTER_TOOLS.has(record.get("kind")) or now_ms < int(_ready_at.get(actor, 0)):
		return {}
	if not origin.is_finite() or origin.distance_squared_to(point(record.pos)) > REACH * REACH:
		return {}
	var site := site_for(id, record)
	if site.has("regrow_at"):
		return {}
	var tool: String = STARTER_TOOLS[record.kind]
	var damage := int(site.get("damage", 0)) + int(TOOL_DAMAGE[tool])
	var maximum := strength(record)
	var verb := "gather_hit"
	var next := {"kind":record.kind, "damage":damage}
	var details := {"sector":record.sector, "tool":tool, "strength":maximum,
		"actor_pos":[origin.x, origin.y, origin.z], "play_seconds":play_seconds}
	if damage >= maximum:
		verb = "tree_felled" if record.kind == "pine" else "rock_mined"
		next = {"kind":record.kind, "regrow_at":play_seconds + regrow_seconds}
		var material: String = MATERIAL[record.kind]
		details.merge({"material":material, "amount":maximum, "total":int(stockpile[material]) + maximum})
	details.site = next
	return Events.row(actor, verb, id, record.pos, details)


func regrow_event(id: String, record: Dictionary) -> Dictionary:
	if record.is_empty():
		return {}
	var site := site_for(id, record)
	if not site.has("regrow_at") or float(site.regrow_at) > play_seconds:
		return {}
	return Events.row("world", "resource_regrown", id, record.pos,
		{"sector":record.sector, "kind":record.kind, "site":{}, "play_seconds":play_seconds})


# Apply precisely the row that was logged and broadcast. Cooldown time is host-local.
func apply_event(event: Dictionary, now_ms := -1) -> void:
	var details: Dictionary = event.details
	play_seconds = details.play_seconds
	if details.site.is_empty():
		sites.erase(event.target)
	else:
		sites[event.target] = details.site
		if now_ms >= 0:
			_ready_at[event.actor] = now_ms + SWING_MS
	if details.has("material"):
		stockpile[details.material] = int(details.total)


func snapshot() -> Dictionary:
	return {"sites":sites.duplicate(true), "stockpile":stockpile.duplicate(), "play_seconds":play_seconds}


static func _count(value: Variant) -> bool:
	return Registry._integer(value) and value >= 0


static func valid(data: Variant) -> bool:
	if not data is Dictionary or not Registry._number(data.get("play_seconds")) or data.play_seconds < 0:
		return false
	var pile: Variant = data.get("stockpile")
	if not pile is Dictionary or not _count(pile.get("wood")) or not _count(pile.get("stone")):
		return false
	if not data.get("sites") is Dictionary:
		return false
	for id in data.sites:
		var site: Variant = data.sites[id]
		if not Registry._valid_id(id) or not site is Dictionary or not STARTER_TOOLS.has(site.get("kind")) or site.size() != 2:
			return false
		if site.has("damage"):
			if not _count(site.damage) or site.damage < 1:
				return false
		elif not Registry._number(site.get("regrow_at")) or site.regrow_at < 0:
			return false
	return true


func restore(data: Dictionary) -> void:
	sites = data.sites.duplicate(true)
	stockpile = {"wood":int(data.stockpile.wood), "stone":int(data.stockpile.stone)}
	play_seconds = data.play_seconds
