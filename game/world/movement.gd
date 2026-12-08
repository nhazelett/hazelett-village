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


static func spawn_position(slot: int) -> Vector3:
	var angle := deg_to_rad(24.0) + TAU * (slot - 1) / Slots.count()
	var x := 4.25 * sin(angle)
	var z := 4.25 * cos(angle)
	return Vector3(x, Ground.height_at(x, z) + HALF_HEIGHT + 0.03, z)
