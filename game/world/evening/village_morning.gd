extends RefCounted
const Ground = preload("res://world/ground.gd")
static var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/mayor_morning.json"))
static var _rings := {}
const Framing = preload("res://world/evening/scene_framing.gd")
static var _speech_facts := {}
static var _speech_times := PackedFloat32Array()

# Entry i is the start of line i. Missing facts take zero time.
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
const RESERVED := "That spot's reserved for the village"

static func fresh() -> Dictionary:
	return {"welcomed":false,"start":0.0,"facts":{},"claims":{},"stones":["clearing"],"hearth":{"points":0,"level":1},"dog":{}}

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
	return Rect2(edges[0],edges[1],edges[2]-edges[0],edges[3]-edges[1])

static func ground(p: Vector2) -> Vector3:
	return Vector3(p.x,Ground.height_at(p.x,p.y),p.y)

static func point(p: Array) -> Vector2:
	return Vector2(p[0],p[1])

static func plots(town: Dictionary) -> Dictionary:
	var claimed := []
	for claim: Dictionary in town.get("claims",{}).values():
		claimed.append(claim.id)
	claimed.sort()
	var key := ",".join(town.stones)+"|"+",".join(claimed)
	if _rings.has(key):
		return _rings[key]
	var result := {}
	# Nick 2026-12-10: the town center sits down the lantern road, away from
	# the bonfire. Homestead plots that would land in it are skipped, unless
	# an older save already claimed one (claimed plots never move).
	var town_area := rect(catalog.center).grow(2.0)
	for ring: Dictionary in catalog.bounds:
		if ring.stone not in town.stones:
			continue
		for i in int(ring.count):
			var center := (Vector2.RIGHT.rotated(TAU*i/float(ring.count))*float(ring.radius)).round()
			var h := float(ring.side)/2
			var id := "%s-%02d"%[ring.id,i+1]
			var edges := [center.x-h,center.y-h,center.x+h,center.y+h]
			if rect(edges).intersects(town_area) and not claimed.has(id):
				continue
			result[id] = edges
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

static func build_reason(town: Dictionary, boxes: Array, actor: String, removing := false) -> String:
	if town.is_empty():
		return ""
	if not town.welcomed:
		# Keep room for the future lots during the first evening. The existing
		# campfire green and town hall already have their own building checks.
		if not removing:
			for lot: Dictionary in catalog.lots:
				if lot.id != "hall" and intersects(boxes,rect(lot.rect)):
					return RESERVED
		return ""
	if not removing and intersects(boxes,rect(catalog.center)):
		return RESERVED
	for owner: String in town.claims:
		if owner != actor and intersects(boxes,rect(town.claims[owner].rect)):
			return "This is %s's homestead" % town.claims[owner].name
	return ""

static func free_plot(town: Dictionary, edges: Array, world) -> bool:
	var area := rect(edges)
	for c: Dictionary in town.claims.values():
		if rect(c.rect).intersects(area):
			return false
	for item: Dictionary in world.objects.values():
		if item.kind=="building" and intersects(world.Build.bounds(item),area):
			return false
	return true

static func claim(story, world, actor: String, name_tag: String, id: String, at: Vector3) -> bool:
	var town: Dictionary = story.data.town
	if not town.welcomed or town.claims.has(actor):
		return false
	var edges: Array = plots(town).get(id,[])
	if edges.is_empty() or at.distance_to(ground(marker(edges)))>3.0 or not free_plot(town,edges,world):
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
	var elapsed := maxf(0,now-town.start-speech_times(town.facts)[-1])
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
