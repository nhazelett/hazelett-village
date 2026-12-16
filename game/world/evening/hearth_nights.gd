extends RefCounted
## A16: Hearth nights. After the Mayor's welcome the village keeps a daily
## rhythm: by day Bramble tends the garden and Clem fusses over his wagon; in
## the last stretch of each day everyone walks to the fire, sits for the night
## while the band plays, and wanders back off at dawn.
## Everything is a pure function of the shared play clock and synced world
## state, so host and clients agree without any new network messages.
const Schedule = preload("res://world/evening/schedule.gd")
const Decor = preload("res://world/hearth_decor.gd")
const Ground = preload("res://world/ground.gd")
## Same values as village_morning.gd (tests/test_hearth_nights.gd checks).
const SCENE_SECONDS := 59.0
const DAY_SECONDS := 300.0
## Seconds of walking at dusk and at dawn.
const WALK := 24.0
const NIGHTLY := ["bramble", "clem", "mayor"]


## Story walks may take longer than the old fixed fade. Use the same
## performance cue for the live stems and the host's automatic memory.
static func performing(town: Dictionary, now: float) -> bool:
	if Schedule.enabled(town):
		for id: String in ["bramble","clem"]:
			var pose := Schedule.pose(id,town,now)
			if not pose.seated or pose.walking or pose.pos.length()>6.0:
				return false
		return true
	return gather(town,now)>=1.0


## 0 = everyone at their day spots, 1 = everyone seated at the fire.
static func gather(town: Dictionary, now: float) -> float:
	if not town.get("welcomed", false):
		return 1.0
	var days = preload("res://world/evening/story_days.gd")
	if days.active(town):
		if town.has("dusk_at"):
			return clampf((now-float(town.dusk_at))/WALK,0,1)
		var morning_data = load("res://world/evening/village_morning.gd")
		return 1.0-clampf((now-float(town.start)-morning_data.speech_times(town.facts)[-1]-6.0)/WALK,0,1)
	var t := maxf(0.0, now - float(town.start))
	var day := floori(t / DAY_SECONDS)
	if day % 2 == 1:
		return 1.0
	var into := t - day * DAY_SECONDS
	# Day one starts with the Mayor's speech at the fire.
	var leave := 0.0
	if day == 0:
		var morning = load("res://world/evening/village_morning.gd")
		leave = maxf(SCENE_SECONDS,morning.speech_times(town.get("facts",{}))[-1]) + 6.0
	if into < leave:
		return 1.0
	var out := 1.0 - clampf((into - leave) / WALK, 0.0, 1.0)
	var back := clampf((into - (DAY_SECONDS - WALK)) / WALK, 0.0, 1.0)
	return maxf(out, back)


## Where a nightly villager's seat is, facing the fire.
static func seat(id: String, sites: Dictionary) -> Vector2:
	match id:
		"mayor":
			for piece: Dictionary in Decor.data().get("pieces", []):
				if piece.id == "bench_e":
					return Vector2(piece.pos[0], piece.pos[1])
			return Vector2(-2.9, 3.2)
		_:
			return sites.get(id, Vector2.ZERO)


## Bramble's day spot: beside the garden bed nearest the fire (the family
## built it for him in mission 3), else by the request board.
static func garden_spot(registry, fallback: Vector2) -> Vector2:
	var best := Vector2.INF
	var best_id := ""
	var objects: Variant = registry.get("objects") if registry is Object else null
	if objects is Dictionary:
		for id: String in objects:
			var record: Variant = objects[id]
			if not record is Dictionary or record.get("kind") != "building" or record.get("piece") != "garden_bed":
				continue
			var p := Vector2(record.pos[0], record.pos[2])
			if best_id == "" or p.length() < best.length() - .01 or (absf(p.length() - best.length()) <= .01 and id < best_id):
				best = p
				best_id = id
	if best_id == "":
		return fallback
	# Stand on the fire side of the bed.
	return best + (-best).normalized() * 1.15


## Live spot for one nightly villager: pos, seated, walking, yaw.
## day = where they are by day; sites = their fire seats (fixture positions).
static func villager(id: String, town: Dictionary, now: float, day: Vector2, sites: Dictionary) -> Dictionary:
	var g := gather(town, now)
	var chair := seat(id, sites)
	var facing := atan2(-chair.x, -chair.y)
	if g >= 1.0:
		return {"pos": chair, "seated": true, "walking": false, "yaw": facing}
	if g <= 0.0:
		return {"pos": day, "seated": false, "walking": false, "yaw": facing}
	var path := route(day, chair)
	var p := along(path, g)
	var heading := along(path, minf(1.0, g + .01)) - along(path, maxf(0.0, g - .01))
	# Walking out at dawn runs the same path backwards.
	var t := maxf(0.0, now - float(town.start))
	var dawn := fmod(t, DAY_SECONDS) < DAY_SECONDS * .5
	if dawn:
		heading = -heading
	return {"pos": p, "seated": false, "walking": true, "yaw": atan2(heading.x, heading.y)}


## Day spots for Bramble and Clem; wagon = Clem's parked wagon ([x, z]).
static func day_spot(id: String, registry, park: Array) -> Vector2:
	if id == "clem":
		return Vector2(park[0], park[1]) + Vector2(.6, -1.8) if park.size() >= 2 else Vector2(6.6, 2.2)
	return garden_spot(registry, Vector2(-5.0, -2.0))


## Live talk/stand spot of Bramble or Clem for any evening model.
static func live(id: String, evening, registry, now: float) -> Dictionary:
	if Schedule.enabled(evening.data.town):
		return Schedule.pose(id,evening.data.town,now)
	var sites := {}
	for who: String in ["bramble", "clem"]:
		var p: Array = evening.position_of(who)
		if p.size() >= 2:
			sites[who] = Vector2(p[0], p[1])
	return villager(id, evening.data.town, now, day_spot(id, registry, evening.position_of("park")), sites)


const RING := 3.4

## Walking line from a day spot to a seat that never crosses the fire: in
## from just outside the seat, around the circle when the straight line
## would pass the pit.
static func route(day: Vector2, chair: Vector2) -> PackedVector2Array:
	var approach := chair + chair.normalized() * 1.4 if chair.length() > .1 else chair
	var path := PackedVector2Array([day])
	var near := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, day, approach)
	if near.length() < RING - .2:
		var a := atan2(day.y, day.x) if day.length() > .1 else 0.0
		var b := atan2(approach.y, approach.x)
		var turn := wrapf(b - a, -PI, PI)
		var steps := maxi(2, ceili(absf(turn) / .35))
		var r := maxf(RING, minf(day.length(), approach.length()))
		for i in range(1, steps):
			var ang := a + turn * i / steps
			path.append(Vector2(cos(ang), sin(ang)) * r)
	path.append(approach)
	path.append(chair)
	return path


## Point at fraction f of a polyline's length.
static func along(path: PackedVector2Array, f: float) -> Vector2:
	var total := 0.0
	for i in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
	var left := clampf(f, 0.0, 1.0) * total
	for i in path.size() - 1:
		var piece := path[i].distance_to(path[i + 1])
		if left <= piece or i == path.size() - 2:
			return path[i].lerp(path[i + 1], clampf(left / maxf(piece, .0001), 0.0, 1.0))
		left -= piece
	return path[path.size() - 1]
