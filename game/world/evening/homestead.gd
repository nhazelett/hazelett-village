extends RefCounted
## Inspect the same two-metre floor and wall sockets used by construction.
const Build = preload("res://world/build_rules.gd")
const SIDES := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD]

static func key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x), roundi(p.y * 100), roundi(p.z))

static func footprint(registry, ids: Dictionary) -> Dictionary:
	var floors := {}
	var roofs := {}
	var doors := {}
	var walls := {}
	for id: String in ids:
		var part: Dictionary = registry.objects.get(id, {})
		if part.is_empty() or part.get("level", 0) != 0:
			continue
		var p := Build.point(part)
		var block := key(p)
		match part.get("piece"):
			"floor": floors[block] = p
			"roof": roofs[key(p - Vector3.UP * Build.STORY)] = true
			"door": doors[block] = Build.direction(part.yaw).abs()
			"wall", "window", "doorway": walls[block] = part
	var best := {"amount":0, "goal":7, "spawn":[]}
	var seen := {}
	for start: Vector3i in floors:
		if seen.has(start):
			continue
		var todo := [start]
		seen[start] = true
		var covered := 0
		var perimeter := 0
		var closed := 0
		var cells := 0
		var entrance := false
		while not todo.is_empty():
			var tile: Vector3i = todo.pop_back()
			cells += 1
			covered += int(roofs.has(tile))
			for side: Vector3i in SIDES:
				var edge := tile + side
				var wall: Dictionary = walls.get(edge, {})
				var normal := Vector3(side).abs()
				if not wall.is_empty() and Build.direction(wall.yaw).abs().is_equal_approx(normal):
					perimeter += 1
					closed += 1
					if wall.piece == "doorway" and doors.get(edge, Vector3.ZERO) == normal:
						entrance = true
				elif floors.has(tile + side * 2):
					var other := tile + side * 2
					if not seen.has(other):
						seen[other] = true
						todo.append(other)
				else:
					perimeter += 1
		var goal := 1 + perimeter + cells + 1
		var amount := 1 + closed + covered + int(entrance)
		if amount == goal:
			var p: Vector3 = floors[start] + Vector3.UP * .94
			return {"amount":amount, "goal":goal, "spawn":[p.x,p.y,p.z]}
		if float(amount) / goal > float(best.amount) / best.goal:
			best = {"amount":amount, "goal":goal, "spawn":[]}
	return best

static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

static func point(pair: Array) -> Vector3:
	return Vector3(pair[0], Build.Ground.height_at(pair[0], pair[1]), pair[1])

static func patch_for(spawn: Array, offsets: Array, registry) -> Array:
	var origin := Vector2(spawn[0], spawn[2])
	for distance in range(1, 20):
		for offset: Array in offsets:
			var center := origin + Vector2(offset[0], offset[1]) * distance
			var at := point([center.x, center.y])
			if Build.zone(AABB(at - Vector3(1.6,0,1.6), Vector3(3.2,2,3.2))) != "":
				continue
			var clear := true
			for id: String in registry.nearby(at):
				var obj: Dictionary = registry.objects[id]
				if obj.kind in ["building","pine","boulder","campfire","crate"] and flat(Build.point(obj)).distance_to(center) < 3.1:
					clear = false
					break
			if clear:
				return [center.x, center.y]
	return []

# Each side of the marked 2 m bed needs a rail running along it. Endpoints
# must reach both corner pegs. One gate replaces any rail.
static func fence(registry, patch: Array) -> Dictionary:
	if patch.is_empty():
		return {"amount":0, "goal":5}
	var p := point(patch)
	var sides := {}
	var gate := false
	for id: String in registry.nearby(p):
		var obj: Dictionary = registry.objects[id]
		if obj.get("piece") not in ["fence","gate"] or absf(Build.point(obj).y - p.y) > 1.1:
			continue
		var center := flat(Build.point(obj))
		var axis := flat(Build.basis_for(obj).x).normalized()
		for d: Vector3i in SIDES:
			var normal := flat(Vector3(d))
			var ideal := flat(p) + normal
			var tangent := normal.orthogonal()
			var a := ideal + tangent
			var b := ideal - tangent
			if maxf(Geometry2D.get_closest_point_to_segment(a,center-axis,center+axis).distance_to(a),
					Geometry2D.get_closest_point_to_segment(b,center-axis,center+axis).distance_to(b)) <= .39:
				sides[d] = true
				gate = gate or obj.piece == "gate"
	return {"amount":sides.size() + int(gate), "goal":5}

static func marker_index(at: Vector3, road: Array, radius: float) -> int:
	for i in road.size():
		if point(road[i]).distance_to(at) <= radius:
			return i
	return -1

static func lit_markers(registry, road: Array, radius: float, eligible: Dictionary) -> Array:
	var lit := []
	for i in road.size():
		var p := point(road[i])
		for id: String in registry.nearby(p):
			var obj: Dictionary = registry.objects[id]
			if eligible.has(id) and obj.get("piece") == "lantern" and Build.point(obj).distance_to(p) <= radius:
				lit.append(i)
				break
	return lit
