extends RefCounted
## Horizontal footprints extend through both wood storeys. Authored markers may
## lie on the old road beyond the town; replacement sites are inside the village.
const RoadPost = preload("res://world/evening/road_post.gd")
const HALF := {"board":Vector2(1.65,1.12),"bramble":Vector2(.96,.88),"clem":Vector2(.96,.88),
	"park":Vector2(2.78,1.52),"marker":Vector2(.53,.53)}
const NAMES := {"board":"request board","bramble":"Bramble's seat","clem":"Clem's seat",
	"park":"wagon parking","marker":"road lantern marker"}
const NATURAL := ["pine","boulder","fallen_stick","loose_stone"]

static func kind(id: String) -> String:
	return "marker" if id.begins_with("road-") else id

static func rect(center: Array, half: Vector2) -> Rect2:
	return Rect2(Vector2(center[0],center[1])-half,half*2)

static func overlaps(boxes: Array, area: Rect2) -> bool:
	for box: AABB in boxes:
		if area.intersects(Rect2(box.position.x,box.position.z,box.size.x,box.size.z)):
			return true
	return false

static func intended(id: String, marker: Array, part: Dictionary, stage: int) -> bool:
	if kind(id) != "marker":
		return false
	if stage >= 3 and part.piece == "hanging_lantern":
		return Vector3(part.pos[0],part.pos[1],part.pos[2]).is_equal_approx(RoadPost.mount(marker))
	return stage >= 3 and part.piece == "lantern"

static func build_reason(sites: Dictionary, part: Dictionary, boxes: Array, stage := -1) -> String:
	for id: String in sites:
		if overlaps(boxes,rect(sites[id],HALF[kind(id)])) and not intended(id,sites[id],part,stage):
			return "Reserved for the "+str(NAMES[kind(id)])
	return ""

# Snapshot the same footprints for a full scenery refresh. Network admission
# can refresh thousands of plants in one frame, while the deeds stay fixed.
class Clearance:
	const CELL := 16.0
	var cells := {}

	func index(area: Rect2, value: Variant) -> void:
		for x in range(floori(area.position.x/CELL),floori(area.end.x/CELL)+1):
			for z in range(floori(area.position.y/CELL),floori(area.end.y/CELL)+1):
				var cell := Vector2i(x,z)
				if not cells.has(cell):
					cells[cell] = []
				cells[cell].append(value)

	func blocks(area: Rect2) -> bool:
		for x in range(floori(area.position.x/CELL),floori(area.end.x/CELL)+1):
			for z in range(floori(area.position.y/CELL),floori(area.end.y/CELL)+1):
				for value in cells.get(Vector2i(x,z),[]):
					if value is Rect2 and area.intersects(value):
						return true
					if value is Vector2 and area.grow(1.3).has_point(value):
						return true
		return false

static func clearance(world) -> Clearance:
	var result := Clearance.new()
	if world.town.get("welcomed",false):
		var morning = preload("res://world/evening/village_morning.gd")
		var center: Rect2 = morning.rect(morning.catalog.center)
		result.index(center,center)
		for deed: Dictionary in world.town.claims.values():
			var area: Rect2 = morning.rect(deed.rect)
			result.index(area,area)
		for edges: Array in morning.plots(world.town).values():
			var flag: Vector2 = morning.marker(edges)
			result.index(Rect2(flag,Vector2.ZERO).grow(1.3),flag)
	for id: String in world.fixture_positions:
		var area := rect(world.fixture_positions[id],HALF[kind(id)])
		result.index(area,area)
	for item: Dictionary in world.objects.values():
		if item.kind=="building":
			for box: AABB in world.Build.bounds(item):
				var area := Rect2(box.position.x,box.position.z,box.size.x,box.size.z)
				result.index(area,area)
	return result

static func resource_blocked(world, record: Dictionary, snapshot: Clearance = null) -> bool:
	if record.get("kind") not in NATURAL:
		return false
	var p: Vector3 = world.Build.point(record)
	var radius := .27
	if record.kind == "pine":
		radius = 1.18
	elif record.kind == "boulder":
		radius = .93
	var area := rect([p.x,p.z],Vector2.ONE*radius*float(record.scale))
	return snapshot.blocks(area) if snapshot else ground_blocked(world,p,area)

static func ground_blocked(world, p: Vector3, area: Rect2) -> bool:
	if not world.town.is_empty() and world.town.welcomed:
		var morning = preload("res://world/evening/village_morning.gd")
		if area.intersects(morning.rect(morning.catalog.center)):
			return true
		for claim: Dictionary in world.town.claims.values():
			if area.intersects(morning.rect(claim.rect)):
				return true
		for edges: Array in morning.plots(world.town).values():
			if area.grow(1.3).has_point(morning.marker(edges)):
				return true
	for id: String in world.fixture_positions:
		if area.intersects(rect(world.fixture_positions[id],HALF[kind(id)])):
			return true
	for id: String in world.nearby(p):
		var part: Dictionary = world.objects[id]
		if part.kind == "building" and overlaps(world.Build.bounds(part),area):
			return true
	return false

static func clear(world, sites: Dictionary, id: String, pair: Array, moving: bool) -> bool:
	var area := rect(pair,HALF[kind(id)])
	var p := Vector3(pair[0],0,pair[1])
	if moving:
		# Story fixtures may be rerouted WITHIN public land. Never route
		# one onto a saved deed or move a build to make space for it.
		if world.Build.Zones.land_reason(area) != "":
			return false
		for claim: Dictionary in world.town.get("claims",{}).values():
			if area.intersects(world.Build.Zones.rect(claim.rect)):
				return false
		if area.intersects(Rect2(-3,-3,6,6)):
			return false
	for other: String in sites:
		if other != id and area.intersects(rect(sites[other],HALF[kind(other)])):
			return false
	for nearby_id: String in world.nearby(p):
		var other: Dictionary = world.objects[nearby_id]
		if other.kind == "building" and overlaps(world.Build.bounds(other),area) and not intended(id,pair,other,world.fixture_stage):
			return false
		if other.kind in ["campfire","crate"] and area.intersects(rect([other.pos[0],other.pos[2]],Vector2(.78,.78))):
			return false
	return true

static func nearest(world, sites: Dictionary, id: String, preferred: Array) -> Array:
	if clear(world,sites,id,preferred,false):
		return preferred.duplicate()
	var best := []
	var distance := INF
	# Search half-metre rings. Stop only once every closer lattice point has been tested.
	for ring in range(1,282):
		if ring*.5 > distance:
			break
		for along in range(-ring,ring+1):
			var offsets := [Vector2i(along,-ring),Vector2i(along,ring)]
			if absi(along) < ring:
				offsets.append_array([Vector2i(-ring,along),Vector2i(ring,along)])
			for delta: Vector2i in offsets:
				var d := Vector2(delta)*.5
				if d.length() >= distance:
					continue
				var pair := [preferred[0]+d.x,preferred[1]+d.y]
				if clear(world,sites,id,pair,true):
					best = pair
					distance = d.length()
	return best

static func resolve(world, authored: Dictionary, saved: Dictionary) -> Dictionary:
	var result := {}
	# Keep still-clear saved locations before choosing alternatives.
	for id: String in authored:
		var p: Array = saved.get(id,authored[id])
		if clear(world,result,id,p,false):
			result[id] = p.duplicate()
	for id: String in authored:
		if not result.has(id):
			var pos := nearest(world,result,id,saved.get(id,authored[id]))
			if not pos.is_empty():
				result[id] = pos
	return result
