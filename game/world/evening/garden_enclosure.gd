extends RefCounted
## The host flood-fills the walkable space around each actual planter. Rails
## separate adjacent half-metre samples; only a gate on that boundary counts.
const Home = preload("res://world/evening/homestead.gd")
const Build = Home.Build
const STEP := .5
const Fence = preload("res://world/fence_line.gd")
const JOIN := Fence.MAGNET
const CARDINAL := [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]

static func segment(a: Vector2, b: Vector2, gate := false) -> Dictionary:
	return {"a":a,"b":b,"gate":gate}

static func barriers(part: Dictionary, registry) -> Array:
	var p := Home.flat(Build.point(part))
	var axis := Vector2(cos(part.yaw),-sin(part.yaw))
	match part.piece:
		"fence","wall","window","gate":
			var ends := Fence.tips(part)
			return [segment(ends[0],ends[1],part.piece=="gate")]
		"doorway":
			for id: String in registry.nearby(Build.point(part)):
				var door: Dictionary = registry.objects[id]
				if door.get("piece") == "door" and Build.point(door).distance_to(Build.point(part)) < .12 and absf(cos(door.yaw-part.yaw)) > .98:
					return [segment(p-axis,p+axis)]
			return [segment(p-axis,p-axis*.64),segment(p+axis*.64,p+axis)]
		"pillar","wood_crate":
			var box: Array = Build.boxes(part.piece)[0]
			var a := axis*float(box[1].x)*.5
			var b := axis.orthogonal()*float(box[1].z)*.5
			var corners := [p-a-b,p+a-b,p+a+b,p-a+b]
			var sides := []
			for i in 4:
				sides.append(segment(corners[i],corners[(i+1)%4]))
			return sides
	return []

static func check(registry) -> Dictionary:
	var beds := []
	var parts := []
	for id: String in registry.objects:
		var part: Dictionary = registry.objects[id]
		if part.get("piece") == "garden_bed":
			beds.append(id)
		elif part.get("piece") in ["fence","gate","wall","doorway","window","pillar","wood_crate"]:
			parts.append(id)
	var best := {"bed":false,"gate":false,"closed":false,"spots":[],"reasons":["Build a garden bed inside the village."]}
	beds.sort()
	parts.sort()
	var best_score := -1
	for id: String in beds:
		var bed: Dictionary = registry.objects[id]
		var p := Build.point(bed)
		var edges := []
		for key: String in parts:
			var part: Dictionary = registry.objects[key]
			var foot := Build.point(part)
			var soil := Build.Ground.height_at(foot.x,foot.z)
			var deck := Fence.footing(Fence.flat(foot),registry,[])
			if int(part.get("level",0)) == 0 and (absf(foot.y-soil)<=1.1 or absf(foot.y-deck)<=1.1):
				edges.append_array(barriers(part,registry))
		var report := inspect(bed,edges)
		var score := 2*int(report.closed)+int(report.gate)
		if score > best_score:
			best_score = score
			best = report
		if score == 3:
			break
	return best

# Sew short endpoint gaps, including a fence that butts into a cabin wall.
# Keep the unmatched ends as real world-space hints for open boundaries.
static func stitch(edges: Array) -> Array:
	var tips := []
	var joins := []
	for i in edges.size():
		var edge: Dictionary = edges[i]
		for end: Vector2 in [edge.a,edge.b]:
			var nearest := INF
			var joint := end
			for j in edges.size():
				if j == i:
					continue
				var other: Dictionary = edges[j]
				var q := Geometry2D.get_closest_point_to_segment(end,other.a,other.b)
				var d := end.distance_to(q)
				if d < nearest:
					nearest = d
					joint = q
			if nearest > JOIN:
				tips.append(end)
			elif nearest > .0001:
				joins.append(segment(end,joint))
	edges.append_array(joins)
	return tips

static func rail_under(midpoint: Vector2, edges: Array) -> bool:
	for edge: Dictionary in edges:
		if Geometry2D.get_closest_point_to_segment(midpoint,edge.a,edge.b).distance_squared_to(midpoint) < .035*.035:
			return true
	return false

static func gaps(tips: Array, edges: Array) -> Array:
	var spots := []
	var remaining := tips.duplicate()
	while not remaining.is_empty():
		var p: Vector2 = remaining.pop_front()
		var nearest := -1
		var distance := 4.1
		for i in remaining.size():
			var d := p.distance_to(remaining[i])
			if d < distance and not rail_under(p.lerp(remaining[i],.5),edges):
				nearest = i
				distance = d
		if nearest >= 0:
			spots.append(p.lerp(remaining[nearest],.5))
			remaining.remove_at(nearest)
		else:
			spots.append(p)
	return spots

# One canonical key for each crossing between adjacent grid samples.
static func crossing(a: Vector2i, b: Vector2i) -> Vector3i:
	return Vector3i(mini(a.x,b.x),mini(a.y,b.y),0 if a.x!=b.x else 1)

static func cut_edges(edges: Array, origin: Vector2) -> Dictionary:
	var blocked := {}
	for edge: Dictionary in edges:
		var a: Vector2 = (edge.a-origin)/STEP
		var b: Vector2 = (edge.b-origin)/STEP
		var low := Vector2i(a.min(b).floor())-Vector2i.ONE
		var high := Vector2i(a.max(b).ceil())+Vector2i.ONE
		for x in range(low.x,high.x+1):
			for y in range(low.y,high.y+1):
				var cell := Vector2i(x,y)
				for dir: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
					if Geometry2D.segment_intersects_segment(Vector2(cell),Vector2(cell+dir),a,b) != null:
						var key := crossing(cell,cell+dir)
						blocked[key] = edge.gate or blocked.get(key,false)
	return blocked

static func flood(edges: Array, bed: Vector2, origin: Vector2) -> Dictionary:
	var walls := cut_edges(edges,origin)
	var extent := Rect2(bed,Vector2.ZERO)
	for edge: Dictionary in edges:
		extent = extent.expand(edge.a).expand(edge.b)
	extent = extent.grow(STEP)
	var first := Vector2i(((bed-origin)/STEP).round())
	var queue := [first]
	var visited := {first:true}
	var bounds := Rect2i(first,Vector2i.ONE)
	var gate_sides := []
	var index := 0
	while index < queue.size():
		var cell: Vector2i = queue[index]
		index += 1
		for dir: Vector2i in CARDINAL:
			var next := cell+dir
			if visited.has(next):
				continue
			var key := crossing(cell,next)
			if walls.has(key):
				if walls[key]:
					gate_sides.append(next)
				continue
			if not extent.has_point(origin+Vector2(next)*STEP):
				return {"closed":false,"gate":false}
			visited[next] = true
			bounds = bounds.expand(next).expand(next+Vector2i.ONE)
			queue.append(next)
	return {"closed":true,"gate":gate_on_perimeter(gate_sides,visited,bounds)}

# Trace the far side of the gate without stepping into the bed's region.
# A gate into a separate little pen inside this yard is on an interior island.
static func gate_on_perimeter(gate_sides: Array, interior: Dictionary, bounds: Rect2i) -> bool:
	var seen := interior.duplicate()
	var queue: Array[Vector2i] = []
	for cell: Vector2i in gate_sides:
		if not seen.has(cell):
			seen[cell] = true
			queue.append(cell)
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		if not bounds.has_point(cell):
			return true
		for dir: Vector2i in CARDINAL:
			var next := cell+dir
			if not seen.has(next):
				seen[next] = true
				queue.append(next)
	return false

static func inspect(bed: Dictionary, edges: Array) -> Dictionary:
	var p := Build.point(bed)
	var center := Home.flat(p)
	var marks := []
	var reasons := []
	var tips := stitch(edges)
	var holes := gaps(tips,edges)
	var result := {"closed":false,"gate":false}
	if not edges.is_empty():
		result = flood(edges,center,center+Vector2(.239,.257))
		# A gap just over the tolerance can fall between two grid samples.
		# Check that opening with a half-metre grid passing through it.
		for hole: Vector2 in holes:
			if not result.closed:
				break
			result = flood(edges,center,hole+Vector2(.0007,.0009))
	# A boundary crossing the soil cannot enclose the entire planter.
	var inner := Rect2(-.94,-.94,1.88,1.88)
	var corners := [inner.position,Vector2(inner.end.x,inner.position.y),inner.end,Vector2(inner.position.x,inner.end.y)]
	for edge: Dictionary in edges:
		var a: Vector2 = (edge.a-center).rotated(bed.yaw)
		var b: Vector2 = (edge.b-center).rotated(bed.yaw)
		var crosses := inner.has_point(a) or inner.has_point(b)
		for i in 4:
			crosses = crosses or Geometry2D.segment_intersects_segment(a,b,corners[i],corners[(i+1)%4]) != null
		if crosses:
			result.closed = false
			reasons.append("Move the fence clear of the garden bed.")
			break
	if not result.closed:
		result.gate = edges.any(func(e): return e.gate)
		if not holes.is_empty():
			var locations := PackedStringArray()
			for hole: Vector2 in holes:
				var height := Build.Ground.height_at(hole.x,hole.y)
				marks.append(Home.spot("gap",Vector3(hole.x,height+.15,hole.y)))
				locations.append("(%.1f, %.1f)" % [hole.x,hole.y])
			reasons.append("Fence gap at "+" / ".join(locations)+".")
		elif edges.is_empty():
			reasons.append("Place a fence around the garden bed.")
		elif reasons.is_empty():
			reasons.append("The bed is outside the enclosure.")
		if marks.is_empty():
			if not edges.is_empty():
				marks.append(Home.spot("gap",p+Vector3.UP*.32))
	if not result.gate:
		reasons.append("Gate missing from the enclosure.")
	result.merge({"bed":true,"spots":marks,"reasons":reasons})
	return result
