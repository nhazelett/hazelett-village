extends RefCounted

const Feel = preload("res://world/feel.gd")
var holders := {}

func available(target: int, id: String) -> bool:
	var group: Dictionary = holders.get(target,{})
	return group.has(id) or group.size() < int(Feel.get_value("critters","max_attackers"))

func acquire(target: int, id: String) -> bool:
	if not available(target,id):
		return false
	var group: Dictionary = holders.get(target,{})
	group[id] = true
	holders[target] = group
	return true

func release(target: int, id: String) -> void:
	if holders.has(target):
		holders[target].erase(id)
		if holders[target].is_empty():
			holders.erase(target)
