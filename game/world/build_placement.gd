extends RefCounted
## Resolve the cursor against the local physics world. The host repeats these
## queries independently when it receives an intent. Only resolved poses are saved.
const Rules = preload("res://world/build_rules.gd")
const HANG_FROM := ["wall", "doorway", "window", "pillar", "ridge", "roof"]
const BAD_SURFACE := "Aim at a supporting surface"
const BAD_MOUNT := "Aim at a wall or the underside of a beam"

static func surface_id(collider: Node) -> String:
	while collider:
		if collider.has_meta("world_id"):
			return collider.get_meta("world_id")
		collider = collider.get_parent()
	return ""

static func contact(space: PhysicsDirectSpaceState3D, aim: Vector3, axis: Vector3, reach: float, registry, exclude: Array[RID] = []) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(aim + axis * reach, aim - axis * reach, 1, exclude)
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return {}
	var id := surface_id(hit.collider)
	if id.is_empty() and hit.collider.get_script() != Rules.Ground:
		return {}
	if id != "" and not registry.objects.has(id):
		return {}
	hit.id = id
	var record: Dictionary = registry.objects.get(id, {})
	if record.get("piece") == "stairs" and hit.normal.y > 0.6:
		# Players walk on a ramp. Furniture rests on the visible tread.
		var local := (Vector3(hit.position) - Rules.point(record)).rotated(Vector3.UP, -float(record.yaw))
		var step := clampi(floori((local.z + 2.0) * 3.0), 0, 11)
		hit.position.y = Rules.point(record).y + step * 0.2 + 0.13
		hit.normal = Vector3.UP
	return hit

static func resolve(piece: String, aim: Vector3, rotation_value: float, target: String,
		normal: Vector3, registry, space: PhysicsDirectSpaceState3D, exclude: Array[RID] = []) -> Dictionary:
	var anchor: Dictionary = registry.objects.get(target, {})
	if not Rules.is_item(piece):
		return Rules.snap(piece, aim, int(rotation_value), anchor, registry)
	var entry: Dictionary = Rules.catalog.pieces[piece]
	var hanging: bool = entry.get("placement", "grounded") == "hanging"
	var plan := {"piece":piece, "pos":[aim.x, aim.y, aim.z], "yaw":wrapf(rotation_value, -PI, PI),
		"level":0, "supports":[], "error":BAD_MOUNT if hanging else BAD_SURFACE}
	if Rules.boxes(piece).is_empty() or not space or not normal.is_finite() or normal.length_squared() < 0.5:
		return plan
	var hit := contact(space, aim, normal.normalized() if hanging else Vector3.UP, 0.07, registry, exclude)
	if hit.is_empty() or hit.id != target:
		return plan
	var p: Vector3 = hit.position
	var n: Vector3 = hit.normal
	plan.pos = [p.x, p.y, p.z]
	plan.level = int(anchor.get("level", 0))
	if hanging:
		if anchor.get("piece") not in HANG_FROM or n.y > 0.2:
			return plan
		if Vector2(n.x, n.z).length() > 0.2:
			plan.yaw = wrapf(atan2(n.x, n.z) + rotation_value, -PI, PI)
		plan.supports.append(target)
	else:
		if n.y < 0.5:
			return plan
		plan.up = [n.x, n.y, n.z]
		var basis := Rules.basis_for(plan)
		var feet: Array = entry.get("feet", [])
		if feet.is_empty():
			plan.error = "This item needs a support footprint"
			return plan
		for foot: Array in feet:
			var sole := p + basis * Vector3(foot[0], 0, foot[1])
			var under := contact(space, sole, Vector3.UP, 0.16, registry, exclude)
			if under.is_empty() or absf(sole.y - float(under.position.y)) > 0.045 or under.normal.y < 0.5:
				plan.error = "Place all feet on a surface"
				return plan
			if under.id != "" and not plan.supports.has(under.id):
				plan.supports.append(under.id)
		if target != "" and not plan.supports.has(target):
			plan.supports.append(target)
	plan.error = physical_clearance(plan, space, registry, exclude)
	return plan

static var shape_cache := {}

static func physical_clearance(plan: Dictionary, space: PhysicsDirectSpaceState3D, registry, exclude: Array[RID]) -> String:
	var root := Transform3D(Rules.basis_for(plan), Rules.point(plan))
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1
	query.exclude = exclude
	for box: Array in Rules.boxes(plan.piece, plan.get("open", false)):
		var size: Vector3 = box[1]
		if not shape_cache.has(size):
			var shape := BoxShape3D.new()
			shape.size = size - Vector3.ONE * 0.012
			shape_cache[size] = shape
		query.shape = shape_cache[size]
		query.transform = root * Transform3D(Basis(Vector3.RIGHT, box[2]), box[0])
		for hit: Dictionary in space.intersect_shape(query):
			if hit.collider.get_script() == Rules.Ground and plan.has("up"):
				continue
			var id := surface_id(hit.collider)
			if registry.objects.get(id, {}).get("piece") == "stairs" and plan.supports.has(id):
				continue
			return "Space occupied"
	return ""

# v0.3.0 used a foundation offset on soil and a fixed standoff on walls.
# Rebind the old item in place with its original ID and paid receipt.
static func restore_item(record: Dictionary, body: CollisionObject3D, registry, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var p := Rules.point(record)
	var exclude: Array[RID] = [body.get_rid()]
	if record.piece == "lantern":
		for id: String in registry.nearby(p):
			var wall: Dictionary = registry.objects[id]
			if wall.get("piece") not in Rules.WALLS + ["pillar"]:
				continue
			var outward := Rules.direction(wall.yaw)
			var old_mount := Rules.point(wall) + Vector3.UP * (Rules.STORY - 0.7) + outward * 0.32
			if old_mount.distance_to(p) < 0.025:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p - outward * 0.5, 1, exclude))
				if not hit.is_empty() and surface_id(hit.collider) == id:
					var hanging := resolve("hanging_lantern", hit.position, 0.0, id, hit.normal, registry, space, exclude)
					if hanging.error == "":
						return hanging
	var end := Vector3(p.x, minf(p.y, Rules.Ground.height_at(p.x, p.z)) - 0.25, p.z)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.12, end, 1, exclude))
	if hit.is_empty():
		return {}
	var result := resolve(record.piece, hit.position, record.yaw, surface_id(hit.collider), hit.normal, registry, space, exclude)
	return result if result.error == "" else {}

