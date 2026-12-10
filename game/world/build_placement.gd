extends RefCounted
## Resolve the cursor against the local physics world. The host repeats these
## queries independently when it receives an intent. Only resolved poses are saved.
const Rules = preload("res://world/build_rules.gd")
const HANG_FROM := ["wall", "doorway", "window", "pillar", "ridge", "roof","flat_roof"]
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

# Look for a continuation or a right-angle turn near the cursor. Away from a
# joint, fences and gates retain their normal free position and orientation.
static func rail_socket(aim: Vector3, yaw: float, registry) -> Dictionary:
	var cursor := Vector2(aim.x,aim.z)
	var chosen := Vector2(cos(yaw),-sin(yaw))
	var best := {}
	var best_score := INF
	var ids: Array = registry.nearby(aim)
	ids.sort()
	for id: String in ids:
		var part: Dictionary = registry.objects[id]
		if part.get("piece") not in Rules.RAILS + Rules.WALLS + ["pillar"]:
			continue
		var center := Vector2(part.pos[0],part.pos[2])
		var axis := Vector2(cos(part.yaw),-sin(part.yaw))
		for sign_value: float in [-1,1]:
			var along := axis*sign_value
			var end := center+along*(float(part.get("span",2))*.5 if part.piece!="pillar" else .12)
			for tangent: Vector2 in [along,along.orthogonal(),-along.orthogonal()]:
				var next := end+tangent
				var distance := cursor.distance_to(next)
				var at_tip := cursor.distance_to(end)<=.28 and tangent.dot(along)>=0
				if distance > .75 and not at_tip:
					continue
				var score := distance+.18*(1-absf(tangent.dot(chosen)))
				if at_tip:
					score -= .16*(cursor-end).dot(tangent)
				if score < best_score:
					best_score = score
					var forward := tangent if tangent.dot(chosen)>=0 else -tangent
					best = {"xz":next,"yaw":atan2(-forward.y,forward.x)}
	return best

# A rail often straddles two terrain triangles. Fit the two actual post feet
# instead of extending the normal of just the triangle under its midpoint.
static func rail_support(plan: Dictionary, p: Vector3, n: Vector3, registry, space: PhysicsDirectSpaceState3D, exclude: Array[RID]) -> Dictionary:
	var run := Vector2(cos(plan.yaw),-sin(plan.yaw))
	var radius := float(Rules.catalog.pieces[plan.piece].feet[0][0])
	var heights := []
	for sign_value: float in [-1,1]:
		var offset := run*(sign_value*radius)
		var sample := contact(space,p+Vector3(offset.x,0,offset.y),Vector3.UP,.7,registry,exclude)
		if sample.is_empty() or sample.normal.y < .5:
			return {}
		heights.append(sample.position.y)
	var grade := -Vector2(n.x,n.z)/n.y
	grade += run*((heights[1]-heights[0])/(2*radius)-grade.dot(run))
	var mid := float(heights[0]+heights[1])*.5
	if absf(mid-p.y)>.22 or grade.length()>1.2:
		return {}
	return {"height":mid,"up":Vector3(-grade.x,1,-grade.y).normalized()}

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
	if piece == "garden_bed":
		if target != "" and anchor.get("piece") != "floor":
			plan.error = "Place the garden bed on soil or a floor"
			return plan
		if target != "":
			aim = Rules.point(anchor)
			plan.yaw = snappedf(rotation_value,PI/2)
	elif piece in Rules.RAILS:
		var socket := rail_socket(aim,rotation_value,registry)
		if not socket.is_empty():
			var xz: Vector2 = socket.xz
			var center := Vector3(xz.x,aim.y,xz.y)
			var ground := contact(space,center,Vector3.UP,1.2,registry,exclude)
			if ground.is_empty():
				return plan
			aim = ground.position
			target = ground.id
			anchor = registry.objects.get(target,{})
			plan.yaw = socket.yaw
	if piece=="garden_bed" and target=="":
		var across := Vector2(cos(plan.yaw),-sin(plan.yaw))
		var along := across.orthogonal()
		var center := Vector2(aim.x,aim.z)
		var heights := []
		for offset in [-across-along,across-along,across+along,-across+along]:
			var corner: Vector2 = center+offset
			heights.append(Rules.Ground.height_at(corner.x,corner.y))
		var grade: Vector2 = across*((heights[1]+heights[2]-heights[0]-heights[3])*.25)+along*((heights[2]+heights[3]-heights[0]-heights[1])*.25)
		var up := Vector3(-grade.x,1,-grade.y).normalized()
		plan.pos[1] = (heights[0]+heights[1]+heights[2]+heights[3])*.25
		plan.up = [up.x,up.y,up.z]
		plan.error = physical_clearance(plan,space,registry,exclude)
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
		if piece in Rules.RAILS:
			var feet_plane := rail_support(plan,p,n,registry,space,exclude)
			if feet_plane.is_empty():
				plan.error = "Place both posts on a surface"
				return plan
			p.y = feet_plane.height
			n = feet_plane.up
			plan.pos = [p.x,p.y,p.z]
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
	for box: Array in Rules.record_boxes(plan):
		var size: Vector3 = box[1]
		if not shape_cache.has(size):
			var shape := BoxShape3D.new()
			shape.size = size - Vector3.ONE * 0.012
			shape_cache[size] = shape
		query.shape = shape_cache[size]
		query.transform = root * Transform3D(Basis(Vector3.RIGHT, box[2]), box[0])
		for hit: Dictionary in space.intersect_shape(query):
			if hit.collider.get_script() == Rules.Ground and (plan.has("up") or plan.has("span")):
				continue
			var id := surface_id(hit.collider)
			var other: Dictionary = registry.objects.get(id,{})
			if plan.piece=="gate" and plan.get("supports",[]).has(id) and other.get("piece")=="floor":
				continue
			if Rules.rail_joint(plan,other):
				continue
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
