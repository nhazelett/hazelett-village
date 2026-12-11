extends RefCounted

const Feel = preload("res://world/feel.gd")
var holders := {}

func acquire(target: int, id: String) -> bool:
	var group: Dictionary = holders.get(target,{})
	if group.has(id):
		return true
	if group.size() >= int(Feel.get_value("critters","max_attackers")):
		return false
	group[id] = true
	holders[target] = group
	return true

func release(target: int, id: String) -> void:
	if holders.has(target):
		holders[target].erase(id)
		if holders[target].is_empty():
			holders.erase(target)
