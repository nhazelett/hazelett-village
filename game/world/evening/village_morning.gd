extends RefCounted
const Ground = preload("res://world/ground.gd")
const Nights = preload("res://world/evening/hearth_nights.gd")
static var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/mayor_morning.json"))
static var _rings := {}
const SCENE_SECONDS := 59.0
const Framing = preload("res://world/evening/scene_framing.gd")
static var _speech_facts := {}
static var _speech_times := PackedFloat32Array()

# The last entry is the end of the scene. Empty fact lines take no time.
static func speech_times(facts: Dictionary) -> PackedFloat32Array:
	if _speech_times.is_empty() or facts != _speech_facts:
		_speech_facts = facts.duplicate()
		_speech_times.clear()
		var elapsed := 0.0
		for i in catalog.speech.size():
			_speech_times.append(elapsed)
			var words := line_at(i,facts)
			if not words.is_empty():
				elapsed += Framing.read_seconds(words)
		_speech_times.append(elapsed)
	return _speech_times
const DAY_SECONDS := 300.0
const HEARTH := Vector2.ZERO
const MAYOR := Vector2(1.8,-1.65)
const Zones = preload("res://world/public_zones.gd")
const RESERVED := Zones.RESERVED

static func fresh() -> Dictionary:
	return {"welcomed":false,"start":0.0,"facts":{},"claims":{},"legacy_yards":{},"stones":["clearing"],"hearth":{"points":0,"level":1},"dog":{}}

static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value))

static func _coordinates(value: Variant, size: int) -> bool:
	if not value is Array or value.size() != size:
		return false
	for coordinate in value:
		if not _number(coordinate):
			return false
	return true

static func valid(town: Variant) -> bool:
	if not town is Dictionary or not town.get("welcomed") is bool or not town.get("start") is float and not town.get("start") is int:
		return false
	if not town.get("claims") is Dictionary or not town.get("facts") is Dictionary or not town.get("dog") is Dictionary or not town.get("stones") is Array or not town.get("hearth") is Dictionary:
		return false
	if not _number(town.start) or town.start < 0 or not _number(town.hearth.get("level")) or not _number(town.hearth.get("points")):
		return false
	if town.hearth.level < 1 or town.hearth.points < 0:
		return false
	for stone in town.stones:
		if not stone is String:
			return false
	for fact in town.facts.values():
		if not fact is String:
			return false
	var dog: Dictionary = town.dog
	if not dog.is_empty():
		if not _coordinates(dog.get("from"),2) or not _coordinates(dog.get("to"),2):
			return false
		for key in ["start","end","yaw","pet_end"]:
			if not _number(dog.get(key)):
				return false
		if dog.end < dog.start or not dog.get("resting") is bool or not dog.get("who") is String or dog.get("pet_pose") not in ["","PettedSitting","PettedStanding"]:
			return false
	var yards = town.get("legacy_yards",{})
	if not yards is Dictionary:
		return false
	for owner in yards:
		if not owner is String or owner.is_empty() or not yards[owner] is Array:
			return false
		for edges in yards[owner]:
			if not _coordinates(edges,4) or not rect(edges).has_area():
				return false
	var occupied: Array[Rect2] = []
	for person in town.claims:
		var claim = town.claims[person]
		if not claim is Dictionary or not claim.get("id") is String or not claim.get("name") is String or not claim.get("rect") is Array or claim.rect.size()!=4:
			return false
		for n in claim.rect:
			if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(n):
				return false
		var area := rect(claim.rect)
		if not area.has_area():
			return false
		for other in occupied:
			if other.intersects(area):
				return false
		occupied.append(area)
	return true

static func rect(edges: Array) -> Rect2:
	return Zones.rect(edges)

static func ground(p: Vector2) -> Vector3:
	return Vector3(p.x,Ground.height_at(p.x,p.y),p.y)

static func point(p: Array) -> Vector2:
	return Vector2(p[0],p[1])

static var _road: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/chains/bramble.json")).track

static func _reserved(area: Rect2) -> bool:
	if area.intersects(rect(catalog.center)):
		return true
	var verge := area.grow(1.5)
	for i in _road.size()-1:
		var box := AABB(Vector3(verge.position.x,-1,verge.position.y),Vector3(verge.size.x,2,verge.size.y))
		var a := point(_road[i])
		var b := point(_road[i+1])
		if box.intersects_segment(Vector3(a.x,0,a.y),Vector3(b.x,0,b.y)) != null:
			return true
	return false

static func _edges(area: Rect2) -> Array:
	return [area.position.x,area.position.y,area.end.x,area.end.y]

## Saved rectangles, rather than current ring coordinates, are the deeds. Fit
## older plots in stable owner order, always reserving everyone else's footprint.
static func grow_claims(town: Dictionary) -> void:
	var claims: Dictionary = town.claims
	var owners := claims.keys()
	owners.sort()
	for owner: String in owners:
		var claim: Dictionary = claims[owner]
		var old := rect(claim.rect)
		var room := (24.0 - maxf(old.size.x,old.size.y))*.5
		if room <= .001:
			continue
		var lo := 0.0
		var hi := room
		for step in 18:
			var grow_by := hi if step==0 else (lo+hi)*.5
			var next := old.grow(grow_by)
			var blocked := _reserved(next)
			for other: String in owners:
				if other!=owner and next.intersects(rect(claims[other].rect)):
					blocked = true
					break
			if blocked:
				hi = grow_by
			else:
				lo = grow_by
				if step==0:
					break
		if lo >= .001:
			claim.rect = _edges(old.grow(floorf(lo*1024.0)/1024.0))

static func plots(town: Dictionary) -> Dictionary:
	var key := JSON.stringify([town.stones,town.get("claims",{})])
	if _rings.has(key):
		return _rings[key]
	var result := {}
	var occupied: Array[Rect2] = []
	for claim: Dictionary in town.get("claims",{}).values():
		result[claim.id] = claim.rect
		occupied.append(rect(claim.rect))
	for ring: Dictionary in catalog.bounds:
		if ring.stone not in town.stones:
			continue
		for i in int(ring.count):
			var id := "%s-%02d"%[ring.id,i+1]
			if result.has(id):
				continue
			var center := (Vector2.RIGHT.rotated(TAU*i/float(ring.count))*float(ring.radius)).round()
			var area := Rect2(center-Vector2.ONE*float(ring.side)/2.0,Vector2.ONE*float(ring.side))
			if not Zones.overlaps(area) and Zones.land_reason(area)=="" and not _reserved(area) and not occupied.any(func(other: Rect2): return other.intersects(area)):
				result[id] = _edges(area)
	if _rings.size()>=32:
		_rings.clear()
	_rings[key] = result
	return result

static func marker(edges: Array) -> Vector2:
	var area := rect(edges)
	return area.get_center()+area.get_center().direction_to(HEARTH)*(area.size.x*.5-.7)

static func intersects(boxes: Array, area: Rect2) -> bool:
	for b: AABB in boxes:
		if area.intersects(Rect2(b.position.x,b.position.z,b.size.x,b.size.z)):
			return true
	return false

## Capture the original homes once, on loading a pre-reserve world. Keeping
## a union of rectangles avoids taking the empty ground between buildings.
## A new wall, mission lantern or bench can never expand the saved boundary.
static func remember_yards(town: Dictionary, changes: Dictionary) -> void:
	if town.has("legacy_yards"):
		return
	town.legacy_yards = {}
	var rules = preload("res://world/build_rules.gd")
	for edit: Dictionary in changes.values():
		var item: Dictionary = edit.get("fields",{})
		if edit.op!="add" or item.get("kind")!="building" or item.get("builder","")=="":
			continue
		if item.piece in ["lantern","hanging_lantern","bench","wood_crate"]:
			continue
		for box: AABB in rules.bounds(item):
			var pad := Zones.footprint(box).grow(2.0)
			if not Zones.overlaps(pad):
				continue
			if not town.legacy_yards.has(item.builder):
				town.legacy_yards[item.builder] = []
			var edges := _edges(pad)
			if not town.legacy_yards[item.builder].has(edges):
				town.legacy_yards[item.builder].append(edges)

static func yard_touches(town: Dictionary, actor: String, area: Rect2) -> bool:
	for edges: Array in town.get("legacy_yards",{}).get(actor,[]):
		if rect(edges).intersects(area,true):
			return true
	return false

static func build_reason(town: Dictionary, boxes: Array, actor: String, removing := false, public_task := false) -> String:
	var claims: Dictionary = town.get("claims",{})
	for owner: String in claims:
		if owner != actor and intersects(boxes,rect(claims[owner].rect)):
			return "This is %s's homestead" % claims[owner].name
	if removing:
		return ""
	for box: AABB in boxes:
		var area := Zones.footprint(box)
		# Previously deeded land wins only for the owner and only inside it.
		if claims.has(actor) and rect(claims[actor].rect).encloses(area):
			continue
		var why := Zones.land_reason(area)
		if why != "":
			return why
		if not public_task and Zones.overlaps(area) and not yard_touches(town,actor,area):
			return RESERVED
	return ""

static func occupied(area: Rect2, town: Dictionary, world) -> bool:
	for builder: String in town.get("legacy_yards",{}):
		if yard_touches(town,builder,area):
			return true
	for c: Dictionary in town.claims.values():
		if rect(c.rect).intersects(area):
			return true
	for item: Dictionary in world.objects.values():
		if item.kind=="building" and intersects(world.Build.bounds(item),area):
			return true
	return false

static func free_plot(town: Dictionary, edges: Array, world) -> bool:
	var area := rect(edges)
	if Zones.overlaps(area) or _reserved(area) or Zones.land_reason(area)!="":
		return false
	for id: String in world.fixture_positions:
		if area.intersects(world.Fixtures.rect(world.fixture_positions[id],world.Fixtures.HALF[world.Fixtures.kind(id)])):
			return false
	return not occupied(area,town,world)

## The visitor picks the center by standing there. Only the grid coordinates
## travel over the wire. The host reconstructs the full deed and checks reach.
static func home_id(at: Vector3) -> String:
	return "home-%d_%d" % [roundi(at.x),roundi(at.z)]

static func home_edges(id: String) -> Array:
	var parts := id.trim_prefix("home-").split("_")
	if parts.size()!=2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return []
	var p := Vector2(parts[0].to_int(),parts[1].to_int())
	if absf(p.x)>Ground.HALF_SIZE or absf(p.y)>Ground.HALF_SIZE or home_id(Vector3(p.x,0,p.y))!=id:
		return []
	var side := float(catalog.bounds[0].side)
	return _edges(Rect2(p-Vector2.ONE*side*.5,Vector2.ONE*side))

static func claim(story, world, actor: String, name_tag: String, id: String, at: Vector3) -> bool:
	var town: Dictionary = story.data.town
	if not town.welcomed or town.claims.has(actor):
		return false
	var custom := id.begins_with("home-")
	var edges: Array = home_edges(id) if custom else plots(town).get(id,[])
	if edges.is_empty() or not at.is_finite():
		return false
	var target := rect(edges).get_center() if custom else marker(edges)
	if at.distance_to(ground(target))>3.0 or not free_plot(town,edges,world):
		return false
	town.claims[actor] = {"id":id,"rect":edges.duplicate(),"name":name_tag}
	var p := ground(marker(edges))
	story._log(actor,"homestead_claimed",id,[p.x,p.y,p.z],world.sector_at(p).get("number",1),{"name":name_tag})
	story._say("mayor",[catalog.complete],{"name":name_tag})
	return true

static func welcome(story, names: Dictionary, now: float, resumed_after_duet: bool, world = null) -> bool:
	var town: Dictionary = story.data.town
	if town.welcomed or not story.data.flags.has("duet_at"):
		return false
	var since := now - float(story.data.flags.duet_at)
	if since < 0 or (not resumed_after_duet and since < DAY_SECONDS):
		return false
	town.welcomed = true
	town.start = now
	for fact in ["first_wood","lamplighter"]:
		var label: String = names.get(story.data[fact],{}).get("name","")
		if label != "":
			town.facts[fact] = label
	town.hearth.points += int(catalog.hearth.sources.mayor_welcome)
	for level: Dictionary in catalog.hearth.levels:
		if town.hearth.points >= level.points:
			town.hearth.level = maxi(town.hearth.level,level.level)
	var p := ground(MAYOR)
	var sector := int(world.sector_at(p).get("number",1)) if world else 1
	story._log("world","scene_played","mayor_welcome",[p.x,p.y,p.z],sector,{"hearth_level":town.hearth.level})
	return true

static func line_at(index: int, facts: Dictionary) -> String:
	var line: String = catalog.speech[index][1]
	if "{first_wood}" in line:
		var parts := PackedStringArray()
		for sentence in line.split(". ",false):
			if ("{first_wood}" in sentence and not facts.has("first_wood")) or ("{lamplighter}" in sentence and not facts.has("lamplighter")):
				continue
			parts.append(sentence)
		if facts.is_empty():
			return ""
		line = ". ".join(parts)
	return line.format(facts)

static func night(town: Dictionary, now: float) -> bool:
	return floori(maxf(0,now-town.start)/DAY_SECONDS)%2 == 1

static func mayor_at(town: Dictionary, now: float) -> Vector2:
	return mayor_state(town, now).pos

## A16: by day the Mayor makes his rounds; at night he sits by the fire.
static func mayor_state(town: Dictionary, now: float) -> Dictionary:
	var route := mayor_route(town, now)
	if now - float(town.get("start", 0.0)) < maxf(SCENE_SECONDS,speech_times(town.get("facts",{}))[-1]) + 6.0:
		return {"pos": route, "seated": false, "walking": false, "yaw": -.7}
	return Nights.villager("mayor", town, now, route, {})

static func mayor_route(town: Dictionary, now: float) -> Vector2:
	var elapsed := maxf(0,now-town.start-maxf(SCENE_SECONDS,speech_times(town.get("facts",{}))[-1]))
	var spots := [MAYOR,Vector2(4.5,1.4),Vector2(1.3,4.6)]
	var step := floori(elapsed/30.0)
	var start: Vector2 = spots[step%spots.size()]
	return start.lerp(spots[(step+1)%spots.size()],clampf((fmod(elapsed,30)-26)/4,0,1))

static func dog_at(dog: Dictionary, now: float) -> Vector2:
	if dog.is_empty():
		return MAYOR+Vector2(1,0)
	var f := clampf((now-dog.start)/maxf(.001,dog.end-dog.start),0,1)
	return point(dog.from).lerp(point(dog.to),f)

static func update_dog(town: Dictionary, now: float, players: Dictionary, landing := MAYOR+Vector2.RIGHT) -> bool:
	if not town.welcomed or now-town.start < 5:
		return false
	var dog: Dictionary = town.dog
	if now < float(dog.get("pet_end",0)):
		return false
	var target := Vector2.ZERO
	var resting := night(town,now)
	var who := ""
	if resting:
		var closest := INF
		for id: String in players:
			var p: Vector2 = players[id]
			var distance := dog_at(dog,now).distance_to(p)
			if p.length() <= 8 and distance < closest:
				closest = distance
				target = p
				who = id
		if who != "":
			target += (target.normalized() if target.length()>.01 else Vector2.RIGHT)*.84
		else:
			target = Vector2(-1.8,2.6)
	else:
		var slot: int = floori(maxf(0,now-town.start)/40)%catalog.spots.size()
		target = point(catalog.spots[slot])
	if not dog.is_empty() and bool(dog.resting)==resting and dog.get("who","")==who and point(dog.to).distance_to(target)<.42:
		return false
	var here := landing if dog.is_empty() else dog_at(dog,now)
	var yaw := here.angle_to_point(target)
	town.dog = {"from":[here.x,here.y],"to":[target.x,target.y],"start":now,"end":now+here.distance_to(target)/1.45,
		"resting":resting,"who":who,"yaw":PI*.5-yaw,"pet_end":0.0,"pet_pose":""}
	return true
