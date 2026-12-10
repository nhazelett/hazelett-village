extends RefCounted
const Build = preload("res://world/build_rules.gd")
const Town = preload("res://world/evening/village_morning.gd")
const MAGNET := .75
const MAX_RUN := Build.REACH*2.0

static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

# Find the walking surface locally at each post. Ground-level decking is a
# valid footing even when a saved foundation bridges a hollow.
static func footing(p: Vector2, world, supports: Array) -> float:
	var point := Vector3(p.x,Build.Ground.height_at(p.x,p.y),p.y)
	var height := point.y
	for id: String in world.nearby(point):
		var part: Dictionary = world.objects[id]
		if part.get("piece")!="floor" or int(part.level)!=0:
			continue
		var rel := (point-Build.point(part)).rotated(Vector3.UP,-part.yaw)
		if maxf(absf(rel.x),absf(rel.z))<=1.002 and float(part.pos[1])>=height-.02:
			height = maxf(height,part.pos[1])
			if id not in supports:
				supports.append(id)
	return height

static func tips(part: Dictionary) -> Array:
	var p := flat(Build.point(part))
	if part.get("piece") in Build.RAILS+Build.WALLS:
		var axis := flat(Build.rail_axis(part))
		return [p-axis,p+axis]
	if part.get("piece")=="pillar":
		var axes := Build.basis_for(part)
		var x := flat(axes.x)*.12
		var z := flat(axes.z)*.12
		return [p,p-x-z,p+x-z,p+x+z,p-x+z]
	return []

static func guide(bed: Dictionary, world) -> Array:
	var center := flat(Build.point(bed))
	var sides := [2.5,2.5,2.5,2.5]
	# Leave clearance to the original town lots when the planter is near one.
	for i in 4:
		var dir := Vector2.RIGHT.rotated(i*PI/2-bed.yaw)
		while sides[i]>1.55:
			var p: Vector2 = center+dir*sides[i]
			var box := AABB(Vector3(p.x-.1,0,p.y-.1),Vector3(.2,1,.2))
			if Build.zone(box)=="" and Town.build_reason(world.town,[box],"")=="":
				break
			sides[i] -= .25
	var out := []
	for local: Vector2 in [Vector2(-sides[2],-sides[3]),Vector2(sides[0],-sides[3]),Vector2(sides[0],sides[1]),Vector2(-sides[2],sides[1])]:
		out.append(center+local.rotated(-bed.yaw))
	return out

static func snap(cursor: Vector2, world, garden: bool) -> Vector2:
	var best := cursor
	var nearest := MAGNET*MAGNET+.000001
	var beds := []
	var ids: Array = world.nearby(Vector3(cursor.x,0,cursor.y))
	ids.sort()
	for id: String in ids:
		var part: Dictionary = world.objects[id]
		if garden and part.get("piece")=="garden_bed":
			beds.append(part)
		for point: Vector2 in tips(part):
			var dist := point.distance_squared_to(cursor)
			if dist<nearest:
				best = point
				nearest = dist
	if nearest <= MAGNET*MAGNET:
		return best
	for bed: Dictionary in beds:
		var loop := guide(bed,world)
		for point: Vector2 in loop:
			if cursor.distance_to(point)<=MAGNET:
				return point
		for i in 4:
			var on_side := Geometry2D.get_closest_point_to_segment(cursor,loop[i],loop[(i+1)%4])
			var dist := on_side.distance_squared_to(cursor)
			if dist<nearest:
				best = on_side
				nearest = dist
	return best

static func plans(start: Vector2, finish: Vector2, world, garden: bool) -> Array:
	var a := snap(start,world,garden)
	var b := snap(finish,world,garden)
	var distance := a.distance_to(b)
	if not is_finite(distance) or distance<.3 or distance>MAX_RUN:
		return []
	var count := maxi(1,ceili(distance/2.0001))
	var axis := a.direction_to(b)
	var result := []
	for i in count:
		var left := a.lerp(b,float(i)/count)
		var right := a.lerp(b,float(i+1)/count)
		var center := (left+right)*.5
		var supports := []
		var low := footing(left,world,supports)
		var high := footing(right,world,supports)
		footing(center,world,supports)
		result.append({"piece":"fence","pos":[center.x,(low+high)*.5,center.y],"yaw":atan2(-axis.y,axis.x),
			"span":distance/count,"rise":high-low,"level":0,"supports":supports,"error":""})
	return result

static func upgrade(fence: Dictionary) -> Dictionary:
	var plan := fence.duplicate(true)
	plan.piece = "gate"
	# Point the open leaf down the bank when the two swing directions differ.
	var center := flat(Build.point(plan))
	var swing := Vector2(sin(plan.yaw),cos(plan.yaw))*float(plan.get("span",2.))*.7
	if Build.Ground.height_at(center.x+swing.x,center.y+swing.y)>Build.Ground.height_at(center.x-swing.x,center.y-swing.y)+.04:
		plan.yaw = wrapf(plan.yaw+PI,-PI,PI)
		if plan.has("rise"):
			plan.rise = -plan.rise
	plan.open = false
	plan.error = ""
	return plan

static func check(plans_to_build: Array, world, gather, origin: Vector3, players: Array, actor: String) -> String:
	if plans_to_build.is_empty():
		return "Choose two different posts within reach"
	for plan: Dictionary in plans_to_build:
		var reason := Build.validate(plan,world,gather,origin,players,false,actor)
		if reason!="":
			return reason
	for material: String in Build.catalog.pieces.fence.cost:
		if int(gather.stockpile[material]) < plans_to_build.size()*int(Build.catalog.pieces.fence.cost[material]):
			return "Need more "+material
	return ""
