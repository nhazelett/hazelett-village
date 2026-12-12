extends RefCounted
## Smithing (Nick, 2026-12-12): take a found sword apart at the Blacksmith and
## forge your own from any mix of blades, guards, grips and pommels.
##
## No extra art: a part is the source sword's own mesh, cut by triangle at the
## heights in world/data/swords.json ("cuts", mesh units along the blade, tip
## end first). Each part keeps its sword's real size (tier "length"), so a
## level 150 long blade on a level 1 grip stays long.
## Assembled swords point the tip down -Y with the pommel up +Y, the same
## layout as the Meshy files, so settler_visual.tool_mesh() can hold them.

const PARTS := ["blade", "guard", "grip", "pommel"]
const GRIP_INTO_GUARD := 0.35 # share of the guard's upper half the grip tucks into
const POMMEL_OVERLAP := 0.006 # metres the pommel overlaps the grip

static var _tiers := {}

static func tiers() -> Dictionary:
	if _tiers.is_empty():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/swords.json"))
		for row: Dictionary in data.tiers:
			_tiers[int(row.tier)] = row
	return _tiers

## The source sword's first mesh and its local transform inside the scene.
static func _source(tier: int) -> Dictionary:
	var row: Dictionary = tiers()[tier]
	var scene: Node3D = load(str(row.model)).instantiate()
	var mesh_node: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var out := {"mesh": mesh_node.mesh, "row": row}
	scene.free()
	return out

## One part of a tier's sword as a mesh, in the sword's own mesh units.
static func part_mesh(tier: int, part: String) -> ArrayMesh:
	var src := _source(tier)
	var cuts: Array = src.row.cuts
	var index := PARTS.find(part)
	var lo: float = cuts[index]
	var hi: float = cuts[index + 1]
	var out := ArrayMesh.new()
	var mesh: Mesh = src.mesh
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			indices = PackedInt32Array(range(points.size()))
		var kept := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			var y := (points[indices[t]].y + points[indices[t + 1]].y + points[indices[t + 2]].y) / 3.0
			var inside := y >= lo and y < hi
			if index == 0:
				inside = y < hi
			elif index == PARTS.size() - 1:
				inside = y >= lo
			if inside:
				kept.append(indices[t])
				kept.append(indices[t + 1])
				kept.append(indices[t + 2])
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(surface))
	return out

## Metres per mesh unit for a tier (its sword's real length over its mesh height).
static func unit(tier: int) -> float:
	var row: Dictionary = tiers()[tier]
	var cuts: Array = row.cuts
	return float(row.length) / (float(cuts[4]) - float(cuts[0]))

## Build a sword from parts, e.g. {"blade": 150, "guard": 45, "grip": 10, "pommel": 75}.
## Returns the sword (tip down -Y) with metadata "grip_y" (metres, hand spot)
## and "length" (metres, tip to pommel end).
static func forge(pick: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "ForgedSword"
	var placed := {}
	# Guard centred on y = 0.
	var g: int = int(pick.guard)
	var gk := unit(g)
	var gc: Array = tiers()[g].cuts
	var guard_mid := (float(gc[1]) + float(gc[2])) * 0.5
	var guard_top := (float(gc[2]) - guard_mid) * gk
	placed.guard = -guard_mid * gk
	# Blade: its top (blade|guard cut) at the guard's middle, hidden inside it.
	var b: int = int(pick.blade)
	var bk := unit(b)
	placed.blade = -float(tiers()[b].cuts[1]) * bk
	# Grip: its bottom tucked a little into the guard's top half.
	var r: int = int(pick.grip)
	var rk := unit(r)
	var rc: Array = tiers()[r].cuts
	var grip_base := guard_top * (1.0 - GRIP_INTO_GUARD)
	placed.grip = grip_base - float(rc[2]) * rk
	var grip_top := grip_base + (float(rc[3]) - float(rc[2])) * rk
	# Pommel: on top of the grip.
	var p: int = int(pick.pommel)
	var pk := unit(p)
	var pc: Array = tiers()[p].cuts
	placed.pommel = grip_top - POMMEL_OVERLAP - float(pc[3]) * pk
	var scale := {"blade": bk, "guard": gk, "grip": rk, "pommel": pk}
	for part: String in PARTS:
		var piece := MeshInstance3D.new()
		piece.name = part.capitalize()
		piece.mesh = part_mesh(int(pick[part]), part)
		piece.scale = Vector3.ONE * float(scale[part])
		piece.position.y = float(placed[part])
		root.add_child(piece)
	var tip := float(placed.blade) + float(tiers()[b].cuts[0]) * bk
	var end := float(placed.pommel) + float(pc[4]) * pk
	root.set_meta("grip_y", (grip_base + grip_top) * 0.5)
	root.set_meta("tip_y", tip)
	root.set_meta("end_y", end)
	root.set_meta("length", end - tip)
	return root

## A feel.json-style hold spec for a forged sword (for tool_mesh-like holding).
static func hold_spec(sword: Node3D) -> Dictionary:
	var length: float = sword.get_meta("length")
	var from_end: float = float(sword.get_meta("end_y")) - float(sword.get_meta("grip_y"))
	return {"axis": "y", "length": length, "head": -1, "grip": from_end / maxf(length, .001), "turn": [0, 0, 0]}
