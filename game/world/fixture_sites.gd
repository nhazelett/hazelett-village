extends RefCounted
## Horizontal footprints extend through both wood storeys. Authored markers may
## lie on the old road beyond the town; replacement sites are inside the village.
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

static func intended(id: String, part: Dictionary, stage: int) -> bool:
	if kind(id) == "marker":
		return (stage >= 3 and part.piece == "lantern") or (stage == 3 and part.piece == "hanging_lantern")
	return false

static func build_reason(sites: Dictionary, part: Dictionary, boxes: Array, stage := -1) -> String:
	for id: String in sites:
		if overlaps(boxes,rect(sites[id],HALF[kind(id)])) and not intended(id,part,stage):
			return "Reserved for the "+str(NAMES[kind(id)])
	return ""

static func resource_blocked(world, record: Dictionary) -> bool:
	if record.get("kind") not in NATURAL:
		return false
	var p: Vector3 = world.Build.point(record)
	var radius := .27
	if record.kind == "pine":
		radius = 1.18
	elif record.kind == "boulder":
		radius = .93
	var area := rect([p.x,p.z],Vector2.ONE*radius*float(record.scale))
	return ground_blocked(world,p,area)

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
		var box := AABB(Vector3(area.position.x,0,area.position.y),Vector3(area.size.x,1,area.size.y))
		if world.Build.zone(box) != "":
			return false
	for other: String in sites:
		if other != id and area.intersects(rect(sites[other],HALF[kind(other)])):
			return false
	for nearby_id: String in world.nearby(p):
		var other: Dictionary = world.objects[nearby_id]
		if other.kind == "building" and overlaps(world.Build.bounds(other),area) and not intended(id,other,world.fixture_stage):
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
