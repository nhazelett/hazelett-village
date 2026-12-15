extends RefCounted
## The host stamps each change of block in the existing story snapshot. Routes,
## planned waits and late joins all evaluate the same schedule at the same time.
const Days = preload("res://world/evening/story_days.gd")
const ORDER := ["bramble","clem","mayor"]
const NAMES := {"bramble":"Bramble","clem":"Clem","mayor":"Mayor"}
# Hello rule lines, newer villager first ("speaker>other"). Written by Claude, Dec 13.
const HELLOS := {
	"clem>bramble": "Morning, Bramble. Don't you dare tune without me.",
	"mayor>bramble": "Bramble! Splendid day for it, whatever it turns out to be!",
	"mayor>clem": "Clem! I was just telling Baxter how lucky we are to have you.",
}
const INTERVAL := .25
static var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/stations.json"))
static var _timed := {}

static func point(pair: Array) -> Vector2:
	return Vector2(pair[0],pair[1])

static func pair(p: Vector2) -> Array:
	return [p.x,p.y]

static func rows(day: int) -> Dictionary:
	var result := {}
	for chapter: String in table.chapters:
		if int(chapter)<=day:
			result.merge(table.chapters[chapter],true)
	return result

static func enabled(town: Dictionary) -> bool:
	return town.get("welcomed",false) and int(town.get("chapter",0))>=2

static func phase(town: Dictionary, now: float) -> String:
	if Days.active(town):
		return Days.block(town,now)
	var t := fposmod(now-float(town.start),600.0)
	if t>=300: return "night"
	if t>=240: return "dusk"
	if t>=180: return "afternoon"
	return "midday" if t>=90 else "morning"

static func _lane(start: Vector2, end: Vector2, id: String) -> Array:
	var way := [pair(start)]
	# Ordered toward the fire. Offset right relative to the direction of travel.
	var west := end.x < start.x
	var road: Array = table.road.duplicate()
	if not west:
		road.reverse()
	if start.x>40 and end.x<10:
		way.append([44, -1 if start.y<0 else 4.5])
	for mark: Array in road:
		if mark[0]>minf(start.x,end.x)+2 and mark[0]<maxf(start.x,end.x)-2:
			way.append([mark[0],mark[1]+(-.95 if west else .95)])
	if end.length()<5.5 and start.x>10:
		way.append_array(table.approach[id])
	elif start.length()<5.5 and end.x>10:
		var exit: Array = table.approach[id].duplicate()
		exit.reverse()
		way = [way[0]] + exit + way.slice(1)
	way.append(pair(end))
	return way

static func _distance(points: Array) -> float:
	var total := 0.0
	for i in range(1,points.size()):
		total += point(points[i-1]).distance_to(point(points[i]))
	return total

static func _sample(row: Dictionary, t: float) -> Dictionary:
	var path: Array = row.path
	var at := point(path[0])
	var wait := ""
	var face := Vector2.ZERO
	var elapsed := t-float(row.leave)
	for stop: Array in row.waits:
		if t < stop[0]:
			break
		elapsed -= minf(t,stop[1])-stop[0]
		if t < stop[1]:
			wait = stop[2]
			face = point(stop[3])
	var moving: bool = elapsed>=0 and elapsed<row.duration and wait.is_empty()
	var seated: bool = row.sit if elapsed>=row.duration else (elapsed<0 and row.was_seated)
	var left := maxf(0,elapsed)*float(row.speed)
	var forward := -at
	for i in range(1,path.size()):
		var to := point(path[i])
		var length := at.distance_to(to)
		if length<.001:
			continue
		forward = at.direction_to(to)
		if left < length:
			at += forward*left
			break
		left -= length
		at = to
	if seated:
		forward = -at
	if wait!="":
		forward = face-at
	return {"pos":at,"walking":moving,"seated":seated,"yaw":atan2(forward.x,forward.y),"hello":wait}

static func yield_to_elders(row: Dictionary, earlier: Dictionary) -> void:
	# Compute waits once per route, never on individual clients' frame clocks.
	if earlier.is_empty():
		return
	var t := float(row.leave)
	var until := t+float(row.duration)
	var greeted := {}
	while t<until:
		var p: Vector2 = _sample(row,t).pos
		for id: String in earlier:
			if greeted.has(id):
				continue
			var other := _sample(earlier[id],t)
			if not other.walking or p.distance_to(other.pos)>=2.0:
				continue
			var end := t+INTERVAL
			while end<t+5.0 and p.distance_to(_sample(earlier[id],end).pos)<2.0:
				end += INTERVAL
			row.waits.append([t,end,id,pair(other.pos)])
			greeted[id] = true
			until += end-t
			t = end
			break
		t += INTERVAL

static func plan(block: String, starts: Dictionary, roster: Dictionary) -> Dictionary:
	var result := {}
	for id: String in ORDER:
		var booking: Dictionary = roster[id]
		var from: Dictionary = starts[id]
		var dest := point(booking[block])
		var path := _lane(from.pos,dest,id)
		var distance := _distance(path)
		var duration := distance/1.6
		var leave := float(booking.delay)
		if block=="dusk":
			duration = minf(distance/1.35,29.0)
			leave = float(booking.arrive)-duration
		var row := {"path":path,"leave":leave,"speed":distance/maxf(duration,.001),"duration":duration,
			"was_seated":from.seated,"sit":block=="dusk" or (id=="mayor" and block=="midday"),"waits":[]}
		yield_to_elders(row,result)
		result[id] = row
	return result

static func _from(roster: Dictionary, block: String) -> Dictionary:
	var start := {}
	for who: String in ORDER:
		start[who] = {"pos":point(roster[who][block]),"seated":block=="night" or (who=="mayor" and block=="midday")}
	return start

static func sync(town: Dictionary, now: float, welcome_length: float, sites: Dictionary) -> void:
	if not enabled(town) or not Days.active(town):
		town.erase("walks")
		return
	var block := phase(town,now)
	if block=="night":
		block = "dusk"
	# The music house delivery calls Hale across the road during lunch.
	# Route him from his current position just like a change of station.
	var building: bool = int(town.chapter)==2 and town.get("band_frame",false) and int(town.step)==2 and block=="midday"
	var key := "wall" if building else block
	if town.get("station_block","")==key and town.has("walks"):
		return
	var roster := rows(int(town.chapter)).duplicate(true)
	for id in ["bramble","clem"]:
		if sites.has(id):
			roster[id].dusk = sites[id]
			roster[id].night = sites[id]
	var starts := _from(roster,"night")
	starts.mayor = {"pos":Vector2(1.8,-1.65),"seated":false}
	if town.has("walks"):
		for id: String in ORDER:
			starts[id] = pose(id,town,now)
	if block=="dusk" and int(town.chapter)==4:
		for id in ["bramble","clem"]:
			starts[id] = {"pos":Vector2(52.5,-8.25),"seated":false}
	if building:
		roster.mayor.midday = [46,10.95]
		roster.mayor.delay = 0
	town.station_block = key
	town.station_time = maxf(now,float(town.start)+welcome_length) if block=="morning" else now
	town.walks = plan(block,starts,roster)
	if building:
		town.walks.mayor.sit = false

static func pose(id: String, town: Dictionary, now: float) -> Dictionary:
	if town.has("walks") and Days.active(town):
		var here := _sample(town.walks[id],now-float(town.station_time))
		if id=="mayor" and town.station_block=="wall" and not here.walking:
			here.yaw = PI
		return here
	var block := phase(town,now)
	if block=="night": block = "dusk"
	var key := str(town.chapter)+block
	if not _timed.has(key):
		var roster := rows(int(town.chapter))
		var previous: String = {"morning":"night","midday":"morning","afternoon":"midday","dusk":"afternoon"}[block]
		_timed[key] = plan(block,_from(roster,previous),roster)
	var elapsed := fposmod(now-float(town.start),600.0)
	return _sample(_timed[key][id],elapsed-float(table.times[block]))

# Presentation avoids the current players and local build preview. These move
# independently of the schedule. A blocked lane gets a wider detour after 5s.
static func avoid(spot: Dictionary, obstacles: Array, blocked: float) -> Vector2:
	var p: Vector2 = spot.pos
	if not spot.walking:
		return p
	var heading := Vector2(sin(spot.yaw),cos(spot.yaw))
	var right := Vector2(-heading.y,heading.x)
	for obstacle: Vector2 in obstacles:
		var delta := obstacle-p
		var forward := absf(delta.dot(heading))
		var side := delta.dot(right)
		if forward>=2.5 or absf(side)>=1.35:
			continue
		var amount := (1.0-smoothstep(.75,2.5,forward))*(1.35-absf(side))
		p += right * (-1 if side>0 else 1) * (amount+smoothstep(4.5,5.5,blocked)*.65)
	return p
