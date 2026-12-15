extends RefCounted

const Ground = preload("res://world/ground.gd")
const STORY := 2.4
# Intents 0..3 select rotated sockets. A full turn retains the pointed
# edge and requests its reverse face, without another network field.
const FLIP_WALL := 4
const REACH := 11.0
const ROAD_REACH := 3.0
const WALLS := ["wall", "doorway", "window"]
static var catalog: Dictionary = Ground.catalog

static func point(record: Dictionary) -> Vector3:
	var p: Array = record.pos
	return Vector3(p[0], p[1], p[2])

static func direction(angle: float) -> Vector3:
	return Vector3(roundf(sin(angle)), 0, roundf(cos(angle)))

static func is_item(piece: String) -> bool:
	return catalog.pieces.has(piece) and catalog.pieces[piece].get("placement", "grounded") != "structural"

static func basis_for(record: Dictionary) -> Basis:
	var spin := Basis(Vector3.UP, record.yaw)
	if not record.has("up"):
		return spin
	var up: Array = record.up
	return Basis(Quaternion(Vector3.UP, Vector3(up[0], up[1], up[2]).normalized())) * spin

# Drawn rails keep a horizontal length and a signed rise. Shear only the
# mesh along its length so both posts stay vertical on a bank.
static func rail_axis(record: Dictionary) -> Vector3:
	if not record.has("span"):
		return basis_for(record).x
	return Vector3(cos(record.yaw)*record.span, record.rise, -sin(record.yaw)*record.span)*.5

static func visual_basis(record: Dictionary) -> Basis:
	var basis := basis_for(record)
	if record.has("span"):
		basis.x = rail_axis(record)
		if record.piece=="gate" and record.get("open",false):
			basis.z *= record.span*.5
	return basis

static func record_boxes(record: Dictionary) -> Array:
	var parts := boxes(record.piece,record.get("open",false))
	if not record.has("span"):
		return parts
	var out := []
	for box in parts:
		var slices := 4 if absf(record.rise)>.04 and box[1].x>1 else 1
		for i in slices:
			var middle: Vector3 = box[0]
			var size: Vector3 = box[1]
			middle.x += ((i+.5)/slices-.5)*size.x
			middle.y += middle.x*record.rise*.5
			middle.x *= record.span*.5
			size.x *= record.span*.5/slices
			if record.piece=="gate" and record.get("open",false):
				middle.z *= record.span*.5
				size.z *= record.span*.5
			out.append([middle,size,box[2]])
	return out

# Look across the whole adjoining tile, including terrain hit just beyond a seam.
static func adjoining_floor(aim: Vector3, registry) -> Dictionary:
	var best := {}
	var best_distance := INF
	var best_id := ""
	for id: String in registry.nearby(aim):
		var tile: Dictionary = registry.objects[id]
		if tile.get("piece") != "floor":
			continue
		var center := point(tile)
		var dy := absf(center.y - aim.y)
		if int(tile.level) > 0 and dy > STORY * 0.58:
			continue
		for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var socket := center + side * 2.0
			var offset := aim - socket
			if maxf(absf(offset.x), absf(offset.z)) > 1.12:
				continue
			var distance := offset.length_squared()
			if distance < best_distance or (is_equal_approx(distance, best_distance) and id < best_id):
				best_distance = distance
				best_id = id
				best = {"point":socket, "level":int(tile.level)}
	return best

# Pick the tile on the aimed side of a socket. With a centered aim prefer an
# existing floor below, then the inward face. Turning changes only the planks.
static func roof_center(anchor: Dictionary, aim: Vector3, registry) -> Vector3:
	var origin := point(anchor)
	var normal := direction(anchor.yaw)
	var offsets := [-normal,normal]
	if anchor.piece == "pillar":
		offsets = [Vector3(-1,0,-1),Vector3(1,0,-1),Vector3(-1,0,1),Vector3(1,0,1)]
	var floors := {}
	if registry:
		for id: String in registry.nearby(origin):
			var part: Dictionary = registry.objects[id]
			if part.get("piece") == "floor" and absf(point(part).y-origin.y) < .4:
				floors[Vector2i(roundi(part.pos[0]),roundi(part.pos[2]))] = true
	var best: Vector3 = offsets[0]
	var score := -INF
	for offset: Vector3 in offsets:
		var center := origin+offset
		var priority := (aim-origin).dot(offset)
		if floors.has(Vector2i(roundi(center.x),roundi(center.z))):
			priority += 1.0
		if priority > score:
			score = priority
			best = offset
	return origin+best+Vector3.UP*STORY

static func snap(piece: String, aim: Vector3, turn: int, anchor: Dictionary, registry = null) -> Dictionary:
	var yaw := posmod(turn, 4) * PI / 2
	var p := Vector3(snappedf(aim.x, 2), 0, snappedf(aim.z, 2))
	p.y = Ground.height_at(p.x, p.z) + 0.18
	var level := 0
	var error := ""
	var parent: String = anchor.get("piece", "")
	var a := point(anchor) if parent != "" else p
	var outward := direction(anchor.get("yaw", 0.0))
	var delta := aim - a
	var edge := Vector3(signf(delta.x), 0, 0) if absf(delta.x) > absf(delta.z) else Vector3(0, 0, signf(delta.z))
	if edge == Vector3.ZERO:
		edge = Vector3.BACK
	if piece != "floor":
		edge = edge.rotated(Vector3.UP, yaw).round()
	if parent != "":
		level = int(anchor.level)
	if is_item(piece):
		error = "Aim at a supporting surface"
	elif piece == "floor":
		var wall_top := parent in WALLS and delta.y >= STORY - 0.35
		var landing := parent == "stairs" and delta.dot(outward) >= 1.45 and delta.y >= STORY - 0.4
		if parent == "floor":
			p = a + edge * 2.0
		elif wall_top:
			p = a + Vector3.UP * STORY - outward.rotated(Vector3.UP, yaw).round()
			level += 1
		elif landing:
			p = a + outward * 3 + Vector3.UP * STORY
			level += 1
		else:
			level = 0
			var neighbor := adjoining_floor(aim, registry) if registry else {}
			if not neighbor.is_empty():
				p = neighbor.point
				level = neighbor.level
			elif parent in WALLS:
				p = a + outward * (1 if delta.dot(outward) >= 0 else -1)
				level = int(anchor.level)
	elif piece in ["flat_roof","roof"] and parent in WALLS + ["pillar"]:
		p = roof_center(anchor,aim,registry)
	elif piece == "flat_roof" and parent == "flat_roof":
		var side := Vector3(signf(delta.x),0,0) if absf(delta.x)>absf(delta.z) else Vector3(0,0,signf(delta.z))
		p = a + (Vector3.BACK if side==Vector3.ZERO else side)*2
	elif piece == "flat_roof":
		error = "Aim at a wall top, pillar top or flat roof edge"
	elif anchor.is_empty() and piece in ["door","ridge","roof"]:
		error = "Aim at a doorway" if piece == "door" else "Aim at a wall top or roof edge"
	elif piece == "door":
		if parent == "doorway":
			p = a
			yaw = float(anchor.yaw) + (posmod(turn, 2) * PI)
		else:
			error = "Aim at a doorway"
	elif piece == "ridge" or (piece == "roof" and parent == "roof"):
		if parent == "roof":
			p = a + outward + Vector3.UP
			yaw = float(anchor.yaw)
			if piece == "roof":
				p += outward - Vector3.UP
				yaw += PI + posmod(turn,4)*PI/2
		else:
			error = "Aim at a sloped roof"
	elif parent == "floor":
		p = a
		if piece in WALLS or piece == "stairs":
			p += edge * (3 if piece == "stairs" else 1)
			yaw = atan2(edge.x, edge.z)
			if piece in WALLS and turn == FLIP_WALL:
				yaw += PI
		elif piece == "pillar":
			p += edge + edge.rotated(Vector3.UP, PI / 2).round()
		elif piece == "roof":
			error = "Aim at a wall top or roof edge"
	elif parent in WALLS or parent == "pillar":
		p = a + Vector3.UP * STORY
		level += 1
	elif parent != "":
		error = "Aim at the ground or a matching socket"
	if level > 1 or (piece == "stairs" and level >= 1):
		error = "Wood supports two floors"
	return {"piece":piece, "pos":[p.x, p.y, p.z], "yaw":wrapf(yaw, -PI, PI), "level":level, "error":error}


# Local collision boxes (center, size, pitch). The preview, solids and safety tests
# share these dimensions; the ramp collider gives stairs a continuous walking surface.
static func boxes(piece: String, opened := false) -> Array:
	match piece:
		"floor": return [[Vector3(0, -0.09, 0), Vector3(2, 0.18, 2), 0.0]]
		"wall": return [[Vector3(0, 1.2, 0), Vector3(2, 2.4, 0.14), 0.0]]
		"doorway": return [[Vector3(-0.82, 1.2, 0), Vector3(0.36, 2.4, 0.18), 0.0], [Vector3(0.82, 1.2, 0), Vector3(0.36, 2.4, 0.18), 0.0], [Vector3(0, 2.24, 0), Vector3(1.28, 0.32, 0.18), 0.0]]
		"door":
			return [[Vector3(-0.6, 1.01, 0.6), Vector3(0.1, 2.02, 1.2), 0.0]] if opened else [[Vector3(0, 1.01, 0), Vector3(1.2, 2.02, 0.1), 0.0]]
		"window": return [[Vector3(0, 0.43, 0), Vector3(2, 0.86, 0.16), 0.0], [Vector3(0, 2.14, 0), Vector3(2, 0.52, 0.16), 0.0], [Vector3(-0.81, 1.36, 0), Vector3(0.38, 1.0, 0.16), 0.0], [Vector3(0.81, 1.36, 0), Vector3(0.38, 1.0, 0.16), 0.0]]
		"fence": return [[Vector3(0, 0.48, 0), Vector3(2, 0.96, 0.12), 0.0]]
		"pillar": return [[Vector3(0, 1.2, 0), Vector3(0.24, 2.4, 0.24), 0.0]]
		"stairs": return [[Vector3(0, 1.10, 0), Vector3(1.92, 0.17, sqrt(16 + STORY * STORY)), -atan(STORY / 4)]]
		"roof": return [[Vector3(0, 0.5, 0), Vector3(2, 0.12, sqrt(5.0)), -atan(0.5)]]
		"flat_roof": return [[Vector3(0,.075,0),Vector3(2,.15,2),0.0]]
		"garden_bed": return [[Vector3(0,.14,0),Vector3(2,.28,2),0.0]]
		"ridge": return [[Vector3(0, 0.07, 0), Vector3(2, 0.18, 0.23), 0.0]]
		# The rustic post: only the upright is solid; the footing stones and side lantern are walk-through.
		"lantern": return [[Vector3(0, 1.15, 0), Vector3(0.24, 2.3, 0.24), 0.0]]
		"hanging_lantern":
			return [[Vector3(0, -0.035, 0.15), Vector3(0.07, 0.07, 0.3), 0.0],
				[Vector3(0, -0.45, 0.29), Vector3(0.36, 0.56, 0.36), 0.0]]
		"gate":
			var leaf := [Vector3(-0.74, 0.48, 0.74), Vector3(0.1, 0.78, 1.48), 0.0] if opened else [Vector3(0, 0.48, 0), Vector3(1.48, 0.78, 0.1), 0.0]
			return [[Vector3(-0.86, 0.5, 0), Vector3(0.16, 1, 0.16), 0.0],
				[Vector3(0.86, 0.5, 0), Vector3(0.16, 1, 0.16), 0.0], leaf]
		"bench":
			return [[Vector3(0, 0.46, 0), Vector3(1.64, 0.14, 0.48), 0.0],
				[Vector3(-0.6, 0.2, 0), Vector3(0.2, 0.4, 0.42), 0.0],
				[Vector3(0.6, 0.2, 0), Vector3(0.2, 0.4, 0.42), 0.0]]
		"wood_crate": return [[Vector3(0, 0.39, 0), Vector3(0.96, 0.78, 0.76), 0.0]]
	return []

static func bounds(record: Dictionary) -> Array[AABB]:
	var result: Array[AABB] = []
	var root := Transform3D(basis_for(record), point(record))
	for box: Array in record_boxes(record):
		var tf := root * Transform3D(Basis(Vector3.RIGHT, box[2]), box[0])
		result.append(tf * AABB(-box[1] / 2, box[1]))
	return result

static func zone(box: AABB) -> String:
	var data: Dictionary = catalog.village
	var center := Vector2(data.center[0], data.center[1])
	for x: float in [box.position.x, box.end.x]:
		for z: float in [box.position.z, box.end.z]:
			if center.distance_to(Vector2(x, z)) > data.radius:
				return "Build in the village"
	for lot: Dictionary in data.lots:
		var r: Array = lot.bounds
		if box.end.x > r[0] and box.position.x < r[2] and box.end.z > r[1] and box.position.z < r[3]:
			return "Reserved for the town"
	return ""

# The player is a vertical capsule. Its rounded ends and corners matter when
# restoring a character standing next to a floor tile on uneven ground.
static func touches_player(record: Dictionary, body: Vector3) -> bool:
	var inverse := basis_for(record).transposed()
	var local := inverse * (body - point(record))
	var vertical := inverse * Vector3.UP
	for box: Array in record_boxes(record):
		var half_size: Vector3 = box[1] / 2
		var middle: Vector3 = local - box[0]
		var pitch: float = box[2]
		if is_zero_approx(pitch) and vertical.is_equal_approx(Vector3.UP):
			var outside := (middle.abs() - half_size - Vector3.UP * 0.5).max(Vector3.ZERO)
			if outside.length_squared() < 0.375 * 0.375:
				return true
		else:
			# Distance from the capsule centerline to the pitched box is convex.
			var start := (middle - vertical * 0.5).rotated(Vector3.RIGHT, -pitch)
			var axis := vertical.rotated(Vector3.RIGHT, -pitch)
			var lo := 0.0
			var hi := 1.0
			for i in 14:
				var t := (lo + hi) / 2
				var sample := start + axis * t
				var nearest := sample.clamp(-half_size, half_size)
				if (sample - nearest).dot(axis) > 0:
					hi = t
				else:
					lo = t
			var close := start + axis * ((lo + hi) / 2)
			if close.distance_squared_to(close.clamp(-half_size, half_size)) < 0.375 * 0.375:
				return true
	return false

# Inset the joint ends, then use the separating axes of each oriented pair.
static func solids(record: Dictionary, tight := false) -> Array:
	var result := []
	var root := Transform3D(basis_for(record), point(record))
	for box: Array in record_boxes(record):
		var size: Vector3 = box[1]
		var trim := Vector3(minf(0.145, size.x * 0.12), minf(0.09, size.y * 0.12), minf(0.145, size.z * 0.12))
		if tight:
			trim = Vector3.ONE * 0.003
		var tf := root * Transform3D(Basis(Vector3.RIGHT, box[2]), box[0])
		result.append([tf, size / 2 - trim])
	return result

static func intersect_solids(a: Array, b: Array) -> bool:
	var ta: Transform3D = a[0]
	var tb: Transform3D = b[0]
	var axes := [ta.basis.x, ta.basis.y, ta.basis.z, tb.basis.x, tb.basis.y, tb.basis.z]
	for i in 3:
		for j in 3:
			axes.append(ta.basis[i].cross(tb.basis[j]))
	for axis: Vector3 in axes:
		if axis.length_squared() < 0.00001:
			continue
		var radius := 0.0
		for i in 3:
			radius += absf(axis.dot(ta.basis[i])) * a[1][i] + absf(axis.dot(tb.basis[i])) * b[1][i]
		if absf((tb.origin - ta.origin).dot(axis)) >= radius:
			return false
	return true

const RAILS := ["fence","gate"]

static func rail_joint(first: Dictionary, second: Dictionary) -> bool:
	if first.get("piece") in RAILS and second.get("piece")=="pillar":
		for sign_value: float in [-1,1]:
			var offset := point(first)+rail_axis(first)*sign_value-point(second)
			if Vector2(offset.x,offset.z).length() <= .2:
				return true
	if first.get("piece") not in RAILS or second.get("piece") not in RAILS + WALLS:
		return false
	if first.get("open",false) or second.get("open",false):
		return false
	var a := point(first)
	var b := point(second)
	for i: float in [-1,1]:
		var u := rail_axis(first)*i
		for j: float in [-1,1]:
			var v := rail_axis(second)*j
			var delta := a+u-b-v
			if Vector2(delta.x,delta.z).length() < .12 and Vector2(u.x,u.z).normalized().dot(Vector2(v.x,v.z).normalized()) < .94:
				return true
	return false

static func _wall_corner(a: Dictionary, b: Dictionary) -> bool:
	if a.piece not in WALLS or b.piece not in WALLS or absf(direction(a.yaw).dot(direction(b.yaw))) > 0.01:
		return false
	var delta := point(a) - point(b)
	return absf(absf(delta.x) - 1) < 0.01 and absf(absf(delta.z) - 1) < 0.01 and absf(delta.y) < 0.01

static func _post_joint(post: Dictionary, wall: Dictionary) -> bool:
	if post.piece != "pillar" or wall.piece not in WALLS:
		return false
	var offset := (point(post) - point(wall)).rotated(Vector3.UP, -float(wall.yaw))
	return absf(absf(offset.x) - 1) < 0.01 and absf(offset.y) < 0.01 and absf(offset.z) < 0.01

static func validate(plan: Dictionary, registry, gather, origin: Vector3, players: Array, road_lantern := false, actor := "", replacing := "") -> String:
	if plan.error != "":
		return plan.error
	var p := point(plan)
	if origin.distance_to(p) > REACH:
		return "Move closer"
	var volumes := bounds(plan)
	var town_reason := preload("res://world/evening/village_morning.gd").build_reason(registry.town,volumes,actor)
	# Road marker 1 sits inside the reserved shop lot (M4.6), which blocked
	# every lantern near it in Nick's playtest. Mission road lanterns win.
	var mission_lamp: bool = road_lantern and plan.piece in ["lantern","hanging_lantern"]
	if mission_lamp and Vector2(origin.x-p.x,origin.z-p.z).length() > ROAD_REACH:
		return "Move within 3 m of the lantern"
	if town_reason != "" and not mission_lamp:
		return town_reason
	var reserved: String = registry.Fixtures.build_reason(registry.fixture_positions,plan,volumes,registry.fixture_stage)
	if reserved != "":
		return reserved
	var proposed := solids(plan)
	var close_fit := solids(plan, true)
	for box in volumes:
		var error := zone(box)
		if error == "Build in the village" and registry.town.get("claims",{}).has(actor):
			var deed: Array = registry.town.claims[actor].rect
			if box.position.x>=deed[0] and box.position.z>=deed[1] and box.end.x<=deed[2] and box.end.z<=deed[3]:
				error = ""
		if error != "" and not (mission_lamp and error == "Build in the village"):
			return error
	for id: String in registry.nearby(p):
		if id == replacing:
			continue
		var other: Dictionary = registry.objects[id]
		if other.kind == "building":
			if point(other).distance_to(p) < 0.15 and (other.piece == plan.piece or (other.piece in WALLS and plan.piece in WALLS)):
				return "Space occupied"
			if other.piece in ["floor","stairs"] and plan.get("supports", []).has(id):
				continue
			if rail_joint(plan, other) or rail_joint(other, plan) or _wall_corner(plan, other) or _post_joint(plan, other) or _post_joint(other, plan):
				continue
			if p.distance_squared_to(point(other)) > 36:
				continue
			var tight := is_item(plan.piece) or is_item(other.piece)
			for b in solids(other, tight):
				for a in (close_fit if tight else proposed):
					if intersect_solids(a, b):
						return "Space occupied"
		elif other.kind in ["pine","boulder","crate","campfire"] and not gather.site_for(id, other).has("regrow_at") and not gather.blocked(other):
			if plan.get("supports", []).has(id):
				continue
			var span := Vector3(0.56, 5.0, 0.56) if other.kind == "pine" else Vector3(1.5, 1.4, 1.5)
			span *= float(other.scale)
			var obstacle := AABB(point(other) - Vector3(span.x, 0, span.z) / 2, span)
			for box in volumes:
				if obstacle.intersects(box):
					return "Space occupied"
	for body: Vector3 in players:
		if touches_player(plan, body):
			return "Player in the way"
	for key: String in catalog.pieces[plan.piece].cost:
		var refund: int = registry.objects.get(replacing,{}).get("paid",{}).get(key,0)
		if gather.stockpile[key]+refund < catalog.pieces[plan.piece].cost[key]:
			return "Need more " + key
	return ""

static func ceiling_at(registry, p: Vector3) -> float:
	var highest := Ground.height_at(p.x, p.z) + Ground.MAX_BOULDER_HEIGHT
	if registry:
		for id: String in registry.nearby(p):
			var r: Dictionary = registry.objects[id]
			if r.kind == "building":
				for b in bounds(r):
					if absf(b.get_center().x - p.x) < b.size.x / 2 + 1 and absf(b.get_center().z - p.z) < b.size.z / 2 + 1:
						highest = maxf(highest, b.end.y)
	return highest

static func balance(pile: Dictionary, paid: Dictionary, refund: bool) -> Dictionary:
	var next := pile.duplicate()
	for material: String in paid:
		next[material] += int(paid[material]) * (1 if refund else -1)
	return next
