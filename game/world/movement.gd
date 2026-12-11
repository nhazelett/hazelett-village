extends RefCounted

const Slots = preload("res://network/player_slots.gd")
const Ground = preload("res://world/ground.gd")
const WALK := 3.8
const RUN := 6.6
const JUMP := 5.7
const GRAVITY := 16.0
const FALL_LIMIT := JUMP * 2.0
const HALF_HEIGHT := 0.9
const RADIUS := 0.4
const EDGE := Ground.HALF_SIZE - RADIUS
const JUMP_HEIGHT := JUMP * JUMP / (2.0 * GRAVITY)
const Feel = preload("res://world/feel.gd")


## Default pace and Shift pace. WALK/RUN are feel.json's shipped values; the
## feel lab (F7) can change these while Nick tunes.
static func jog_speed() -> float:
	return Feel.number("move", "jog_speed", WALK)

static func sprint_speed() -> float:
	return Feel.number("move", "sprint_speed", RUN)

static func top_speed() -> float:
	return maxf(jog_speed(), sprint_speed())


static func surface_speed(at: Vector3) -> float:
	if absf(at.x-Ground.Valley.channel(at.z)) > 12:
		return 1.0
	return Ground.Valley.water_scale(at,Ground.height_at(at.x,at.z))

static func spawn_position(slot: int) -> Vector3:
	var angle := deg_to_rad(24.0) + TAU * (slot - 1) / Slots.count()
	var x := 4.25 * sin(angle)
	var z := 4.25 * cos(angle)
	return Vector3(x, Ground.height_at(x, z) + HALF_HEIGHT + 0.03, z)
