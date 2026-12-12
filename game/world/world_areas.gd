extends RefCounted
## Shared authored boundaries. Host gameplay and local presentation sample the
## same rectangles; the entrance remains on the safe side for dropped satchels.
const WHISPERWOOD := "whisperwood"
const AREAS_PATH := "res://world/data/areas.json"
const WOODS_PATH := "res://world/data/whisperwood.json"

static var areas: Array = JSON.parse_string(FileAccess.get_file_as_string(AREAS_PATH)).areas
static var woods: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WOODS_PATH))
static var whisperwood := find(WHISPERWOOD)
static var bounds := rect(whisperwood)
static var threshold := point(woods.threshold)
static var outward := (point(whisperwood.entrance)-threshold).normalized()

static func find(id: String) -> Dictionary:
	for area: Dictionary in areas:
		if area.id==id:
			return area
	return {}

static func point(row: Array) -> Vector2:
	return Vector2(row[0],row[1])

static func rect(area: Dictionary) -> Rect2:
	var row: Array = area.bounds
	var begin := Vector2(row[0],row[1])
	return Rect2(begin,Vector2(row[2],row[3])-begin)

static func at(world: Vector3) -> Dictionary:
	var flat := Vector2(world.x,world.z)
	for area: Dictionary in areas:
		if rect(area).has_point(flat):
			return area
	return {}

static func inside(world: Vector3) -> bool:
	return bounds.has_point(Vector2(world.x,world.z))

static func foe_range(world: Vector3, leash: float) -> bool:
	if inside(world):
		return true
	var offset := Vector2(world.x,world.z)-threshold
	var along := offset.dot(outward)
	return along >= 0.0 and along <= leash and absf(offset.cross(outward)) <= float(woods.entrance_half_width)

static func clear_of_stones(world: Vector3) -> bool:
	var flat := Vector2(world.x,world.z)
	if flat.distance_squared_to(threshold) > pow(float(woods.entrance_half_width),2):
		return true
	for row: Array in woods.gateway.stones:
		if flat.distance_to(point(row)) < float(woods.gateway.stone_clearance):
			return false
	return true

static func mood_at(world: Vector3) -> float:
	var p := Vector2(world.x,world.z)
	var edge := (p-bounds.get_center()).abs()-bounds.size*0.5
	return smoothstep(0.0,float(woods.forest.edge_blend),-maxf(edge.x,edge.y))

static func trail() -> PackedVector2Array:
	var out := PackedVector2Array()
	for row: Array in woods.path:
		out.append(point(row))
	return out

## The path doubles back across the ridge. Neither endpoint bounds the trail.
static func trail_bounds(points: PackedVector2Array) -> Rect2:
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box.grow(float(woods.path_width) + 1.0)
