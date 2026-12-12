extends RefCounted
## The shared clock and a few decisions describe the entire encounter. There
## is no animation history to stream to arriving guests or to rewind in Smoke.
const Ground = preload("res://world/ground.gd")
const DURATION := 26.0
const APPROACH := 6.0
const CLOSE := 12.5
const LAST_BOW := 17.0
const TURN := 19.1
const FADE := 21.5
const FADING := 3.5
const EASE := 0.28


static func _numbers(a: Variant, n: int) -> bool:
	if not a is Array or a.size() != n:
		return false
	for v in a:
		if not (v is float or v is int) or not is_finite(v) or absf(v) > Ground.HALF_SIZE:
			return false
	return true


static func _valid_path(v: Dictionary) -> bool:
	if not _numbers(v.get("home"), 3) or not _numbers(v.get("axis"), 2) or not _numbers([v.get("bow")], 1):
		return false
	var length := Vector2(v.axis[0], v.axis[1]).length()
	return absf(length - 1.0) < 0.002 and (v.bow == -1.0 or (v.bow >= CLOSE and v.bow <= LAST_BOW))


static func valid_event(v: Dictionary) -> bool:
	if not _valid_path(v) or not _numbers([v.get("visit_time")], 1):
		return false
	return v.visit_time >= CLOSE and v.visit_time < TURN + 0.3 and (v.bow < 0 or v.visit_time >= v.bow)


static func valid_save(v: Variant) -> bool:
	if not v is Dictionary or not _valid_path(v):
		return false
	if v.has("startled") and (not _numbers([v.startled], 1) or v.startled < 0 or v.startled > TURN):
		return false
	if not v.get("visitor") is String or v.visitor.is_empty() or not v.get("approach") is bool:
		return false
	return (v.get("at") is float or v.get("at") is int) and is_finite(v.at) and v.at >= 0.0


static func _step(t: float, start: float, finish: float) -> float:
	# Integrate an eased take-off and landing, with a constant hoof speed in between.
	var length := finish - start
	var u := clampf(t - start, 0.0, length)
	var edge := minf(u, length - u)
	var s := edge * edge / (2.0 * EASE) if edge < EASE else edge - EASE * 0.5
	s /= length - EASE
	return s if u < length * 0.5 else 1.0 - s


static func _stride(t: float, start: float, finish: float) -> float:
	return smoothstep(start, start + EASE, t) * (1.0 - smoothstep(finish - EASE, finish, t))


static func walk(v: Dictionary, t: float) -> float:
	var approach := _stride(t, APPROACH, minf(12.25, v.get("startled", TURN) + EASE)) if v.get("approach", true) else 0.0
	return maxf(approach, maxf(_stride(t, 2.45, 4.5), _stride(t, TURN, 25.0)))


static func place(v: Dictionary, t: float) -> Vector3:
	var axis := Vector2(v.axis[0], v.axis[1])
	var approach := _step(minf(t, v.get("startled", TURN)), APPROACH, 12.25) if v.get("approach", true) else 0.0
	var turn := _step(t, TURN, 21.0) * PI
	var distance := 8.15 - 1.5 * _step(t, 2.45, 4.5) - 4.85 * approach
	# Follow a half-circle into the departing walk, leaving space for the muzzle.
	distance += minf(3.1, 1.4 + 4.85 * approach) * _step(t, 21.0, 25.0)
	distance -= 0.36 * sin(turn)
	var side := distance * 0.12 - 0.4 * (1.0 - cos(turn))
	var p := Vector2(v.home[0], v.home[2]) + axis * distance + Vector2(-axis.y, axis.x) * side
	return Vector3(p.x, Ground.height_at(p.x, p.y), p.y)


static func facing(v: Dictionary, t: float) -> float:
	return atan2(v.axis[0], v.axis[1]) - atan(0.12) - PI * _step(t, TURN, 21.0)


static func kneel(v: Dictionary, t: float) -> float:
	if v.bow < 0.0:
		return 0.0
	return smoothstep(v.bow, v.bow + 0.73, t) * (1.0 - smoothstep(19.2, 20.2, t))


static func bow(v: Dictionary, t: float) -> float:
	if v.bow < 0.0:
		return 0.0
	return smoothstep(v.bow + 0.37, v.bow + 1.68, t) * (1.0 - smoothstep(18.33, TURN + 0.16, t))
