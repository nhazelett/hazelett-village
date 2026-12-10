extends RefCounted
## A visual index of the two end sockets of each log wall. Millimetre keys
## absorb quarter-turn floating point noise, while keeping storeys separate.
const Rules = preload("res://world/build_rules.gd")
var wall_ends := {} # wall ID -> [left socket, right socket]
var sockets := {} # socket -> {wall ID: outward-facing transform}

func add_wall(id: String, record: Dictionary) -> void:
	if record.get("kind") != "building" or record.get("piece") not in Rules.WALLS:
		return
	var ends: Array[Vector4i] = []
	var scale_value: float = record.scale
	var basis := Rules.basis_for(record).scaled(Vector3.ONE * scale_value)
	for sign_x: float in [-1.0, 1.0]:
		var axis := basis.x * sign_x
		var p := Rules.point(record) + axis
		var key := Vector4i(roundi(p.x * 1000), roundi(p.y * 1000),
			roundi(p.z * 1000), roundi(scale_value * 1000))
		var frame := Basis(axis, basis.y, basis.z * sign_x)
		if not sockets.has(key):
			sockets[key] = {}
		sockets[key][id] = Transform3D(frame, p)
		ends.append(key)
	wall_ends[id] = ends

func remove_wall(id: String) -> void:
	for key: Vector4i in wall_ends.get(id, []):
		sockets[key].erase(id)
		if sockets[key].is_empty():
			sockets.erase(key)
	wall_ends.erase(id)

func is_corner(key: Vector4i) -> bool:
	var ends: Dictionary = sockets[key]
	if ends.size() != 2:
		return false
	var frames := ends.values()
	var a: Transform3D = frames[0]
	var b: Transform3D = frames[1]
	return absf(a.basis.x.normalized().dot(b.basis.x.normalized())) < 0.001

func body_mesh(id: String, piece: String) -> String:
	if not wall_ends.has(id):
		return piece
	var ends: Array = wall_ends[id]
	var left := is_corner(ends[0])
	var right := is_corner(ends[1])
	if left and right:
		return piece + "_both"
	if left:
		return piece + "_left"
	if right:
		return piece + "_right"
	return piece

func detail(key: Vector4i) -> Dictionary:
	var ends: Dictionary = sockets.get(key, {})
	if ends.size() == 1:
		return {"mesh": "log_free_end", "pose": ends.values()[0]}
	if ends.size() != 2 or not is_corner(key):
		return {}
	var frames := ends.values()
	var a: Transform3D = frames[0]
	var b: Transform3D = frames[1]
	# Preserve the authored right-handed X/Z pair regardless of insertion order.
	var pose := a if a.basis.z.dot(b.basis.x) > 0 else b
	return {"mesh": "log_corner", "pose": pose}
