extends RefCounted
## Map, compass and quest-pin goals. Every copy builds these from story state the
## host already shares, so wayfinding adds no network traffic and no save data.
## Coordinates are flat Vector2(x, z) metres from the Hearth. North is -Z.
const Areas = preload("res://world/world_areas.gd")
const Stones = preload("res://world/waystones.gd")
const Morning = preload("res://world/evening/village_morning.gd")

const HEARTH := Vector2.ZERO
const NAMES := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]

## Compass bearing in degrees: 0 north, 90 east, 180 south, 270 west.
static func bearing(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)

## "212 m west". Under 6 m reads "right here".
static func direction_words(from: Vector2, to: Vector2) -> String:
	var metres := from.distance_to(to)
	if metres < 6.0:
		return "right here"
	var index := int(round(bearing(from, to) / 45.0)) % 8
	return "%d m %s" % [int(round(metres / 5.0) * 5.0) if metres >= 20.0 else int(metres), NAMES[index]]

## Fixed places you can always follow from the map.
static func places(spots: Dictionary, stone_spots: Dictionary, lit: Dictionary, story_data: Dictionary, me: String) -> Array:
	var out := [{"id":"place:hearth", "title":"The Hearth", "where":"Heart of the village", "at":HEARTH, "kind":"hearth"}]
	if spots.has("board"):
		out.append({"id":"place:board", "title":"Request board", "where":"Beside the Hearth", "at":spots.board, "kind":"board"})
	out.append({"id":"place:whisperwood", "title":"Whisperwood gate", "where":"Follow the trail west", "at":Areas.threshold, "kind":"gate"})
	for row: Dictionary in Stones.rows:
		if stone_spots.has(row.id):
			var p: Vector3 = stone_spots[row.id]
			out.append({"id":"place:stone:" + str(row.id), "title":"%s waystone" % row.name,
				"where":"Lit. You can return here when downed" if lit.has(row.id) else "Not lit yet",
				"at":Vector2(p.x, p.z), "kind":"stone_lit" if lit.has(row.id) else "stone"})
	var claim: Dictionary = story_data.get("town", {}).get("claims", {}).get(me, {})
	if not claim.is_empty():
		var area := Morning.rect(claim.rect)
		out.append({"id":"place:home", "title":"Your homestead", "where":"Your own plot", "at":area.get_center(), "kind":"home"})
	return out

## Things someone is waiting on you for, most important first. `spots` holds the
## live flat positions of "bramble", "board" and "mayor" when they are present.
## `road` lists the lantern road posts as flat points, in chain order.
static func goals(story_data: Dictionary, mission: Dictionary, requests: Dictionary, road: Array, stone_spots: Dictionary, lit: Dictionary, me: String, spots: Dictionary, from := Vector2.ZERO) -> Array:
	var out := []
	var index := int(story_data.get("index", -1))
	var town: Dictionary = story_data.get("town", {})
	if index == -1 and spots.has("bramble"):
		out.append({"id":"goal:meet_bramble", "title":"Meet Old Bramble", "where":"Sitting by the Hearth fire. Press E to talk",
			"at":spots.bramble, "giver":"bramble", "kind":"quest"})
	elif not mission.is_empty():
		var goal := {"id":"goal:chain:" + str(mission.id), "title":str(mission.title), "where":str(mission.objective), "giver":"", "kind":"quest"}
		match str(mission.get("condition", "")):
			"gather":
				goal.where = "Chop pine trees anywhere. The wood goes to the fire"
			"enclosed_cabin":
				goal.where = "Build it near the Hearth"
				goal.at = HEARTH
			"lantern_road":
				var unlit: Array = story_data.get("lit", [])
				for i in road.size():
					if not unlit.has(i):
						goal.at = road[i]
						goal.where = "Next old road post, east of the Hearth"
						break
		out.append(goal)
	if town.get("welcomed", false) and not town.get("claims", {}).has(me):
		var goal := {"id":"goal:claim", "title":"A place to call your own", "where":"Walk to a gold flag on the homestead ring. Press E to claim it",
			"giver":"mayor", "kind":"quest"}
		var best := INF
		var taken := {}
		for c: Dictionary in town.get("claims", {}).values():
			taken[c.id] = true
		for id: String in Morning.plots(town):
			if taken.has(id):
				continue
			var flag := Morning.marker(Morning.plots(town)[id])
			if flag.distance_to(from) < best:
				best = flag.distance_to(from)
				goal.at = flag
		out.append(goal)
	var board: Dictionary = story_data.get("board", {})
	for id: String in requests:
		var q: Dictionary = requests[id]
		var receipt: Dictionary = board.get(id, {})
		if receipt.get("done", false):
			continue
		var goal := {"id":"goal:board:" + id, "title":str(q.title), "kind":"quest"}
		if receipt.is_empty():
			goal.where = "New on the request board. Press E there to read it"
			goal.giver = "board"
			if spots.has("board"):
				goal.at = spots.board
		else:
			goal.where = "%s  (%d / %d)" % [q.objective, int(receipt.get("amount", 0)), int(q.amount)]
			goal.giver = ""
		out.append(goal)
	for row: Dictionary in Stones.rows:
		if stone_spots.has(row.id) and not lit.has(row.id):
			var p: Vector3 = stone_spots[row.id]
			out.append({"id":"goal:stone:" + str(row.id), "title":"Light the %s waystone" % row.name,
				"where":"At the Whisperwood gate. Follow the trail west", "at":Vector2(p.x, p.z), "giver":"", "kind":"quest"})
	return out

## Who should wear a gold "!" right now: givers with something new for you.
static func givers(goals_list: Array) -> Dictionary:
	var out := {}
	for goal: Dictionary in goals_list:
		if str(goal.get("giver", "")) != "":
			out[goal.giver] = true
	return out

## The goal to follow when the player has not picked one: the first with a place.
static func pick(goals_list: Array, places_list: Array, chosen: String) -> Dictionary:
	for entry: Dictionary in goals_list + places_list:
		if entry.id == chosen and entry.has("at"):
			return entry
	for entry: Dictionary in goals_list:
		if entry.has("at"):
			return entry
	return {}
