extends RefCounted
## Inspect the same two-metre floor and wall sockets used by construction.
const Build = preload("res://world/build_rules.gd")
const SIDES := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD]

const EDGE_NAMES := ["east","west","south","north"]
const HEIGHT_SLOP := .36

static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x),roundi(p.z))

static func _at(index: Dictionary, cell: Vector2i, height: float, axis := Vector3.ZERO) -> Dictionary:
	for part: Dictionary in index.get(cell,[]):
		if absf(Build.point(part).y-height) <= HEIGHT_SLOP:
			if axis == Vector3.ZERO or Build.direction(part.yaw).abs().is_equal_approx(axis):
				return part
	return {}

static func _covered(roofs: Dictionary, cell: Vector2i, floor_y: float) -> bool:
	for roof: Dictionary in roofs.get(cell,[]):
		var rise := Build.point(roof).y-floor_y
		if rise >= Build.STORY-.4 and rise <= Build.STORY*2+1.4:
			return true
	return false

static func spot(kind: String, p: Vector3, side := "") -> Dictionary:
	return {"kind":kind,"pos":[p.x,p.y,p.z],"side":side}

static func footprint(registry) -> Dictionary:
	var floors := {}
	var walls := {}
	var doors := {}
	var roofs := {}
	var seeds := []
	for id: String in registry.objects:
		var part: Dictionary = registry.objects[id]
		var bucket: Dictionary
		match part.get("piece"):
			"floor":
				bucket = floors
				seeds.append(id)
			"roof": bucket = roofs
			"door": bucket = doors
			"wall","doorway","window": bucket = walls
			_: continue
		var cell := _cell(Build.point(part))
		if not bucket.has(cell):
			bucket[cell] = []
		bucket[cell].append(part)
	seeds.sort()
	var seen := {}
	var best := {"amount":0,"goal":7,"spawn":[],"floors":0,"walls":0,"perimeter":0,"door":false,
		"roof":0,"spots":[],"reasons":["Place a floor to start the cabin."]}
	for id: String in seeds:
		var start: Dictionary = registry.objects[id]
		var start_p := Build.point(start)
		if seen.has(start_p):
			continue
		var todo := [start_p]
		seen[start_p] = true
		var floor_count := 0
		var covered := 0
		var perimeter := 0
		var closed := 0
		var entrance := false
		var gaps := []
		var bare := []
		var jambs := []
		var wall_spots := []
		while not todo.is_empty():
			var p: Vector3 = todo.pop_back()
			var cell := _cell(p)
			floor_count += 1
			if _covered(roofs,cell,p.y):
				covered += 1
			else:
				bare.append(spot("roof",p))
			for i in SIDES.size():
				var normal := Vector3(SIDES[i])
				var edge := cell+_cell(normal)
				var wall := _at(walls,edge,p.y,normal.abs())
				if not wall.is_empty():
					perimeter += 1
					closed += 1
					wall_spots.append(spot("door",p+normal,EDGE_NAMES[i]))
					if wall.piece == "doorway":
						var door := _at(doors,edge,p.y,normal.abs())
						entrance = entrance or not door.is_empty()
						if door.is_empty():
							jambs.append(spot("door",p+normal,EDGE_NAMES[i]))
					continue
				var next := _at(floors,cell+_cell(normal)*2,p.y)
				if next.is_empty():
					perimeter += 1
					gaps.append(spot("wall",p+normal,EDGE_NAMES[i]))
				else:
					var other := Build.point(next)
					if not seen.has(other):
						seen[other] = true
						todo.append(other)
		var reasons := []
		var spots := gaps+bare
		if not gaps.is_empty():
			var directions := PackedStringArray()
			for gap: Dictionary in gaps:
				if not directions.has(gap.side):
					directions.append(gap.side)
			reasons.append("Wall gap on the %s side." % " / ".join(directions))
		if not entrance:
			reasons.append("Fit a door in the doorway." if not jambs.is_empty() else "Needs a doorway wall with a fitted door.")
			if not jambs.is_empty():
				spots.append_array(jambs)
			elif gaps.is_empty() and not wall_spots.is_empty():
				spots.append(wall_spots[0])
		if not bare.is_empty():
			reasons.append("%d roof tile%s missing." % [bare.size(),"" if bare.size()==1 else "s"])
		var goal := 2+perimeter+floor_count
		var amount := 1+closed+covered+int(entrance)
		var result := {"amount":amount,"goal":goal,"spawn":[],"floors":floor_count,"walls":closed,
			"perimeter":perimeter,"door":entrance,"roof":covered,"spots":spots,"reasons":reasons}
		if reasons.is_empty():
			result.spawn = [start_p.x,start_p.y+.94,start_p.z]
			return result
		if float(amount)/goal > float(best.amount)/best.goal or (amount*int(best.goal)==int(best.amount)*goal and floor_count>int(best.floors)):
			best = result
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
		return {"amount":0,"goal":5,"spots":[],"reasons":["Clear space near the cabin for the garden."]}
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
	var spots := []
	var reasons := []
	for i in SIDES.size():
		if not sides.has(SIDES[i]):
			spots.append(spot("fence",p+Vector3(SIDES[i]),EDGE_NAMES[i]))
			reasons.append("Fence gap on the %s side." % EDGE_NAMES[i])
	if not gate:
		reasons.append("Gate missing.")
		if spots.is_empty():
			spots.append(spot("fence",p+Vector3.BACK,"south"))
	return {"amount":sides.size()+int(gate),"goal":5,"spots":spots,"reasons":reasons}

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
