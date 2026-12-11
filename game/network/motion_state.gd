extends RefCounted

# Credit accrues on the host clock, so sending extra packets cannot buy distance.
const Movement = preload("res://world/movement.gd")
const Ground = preload("res://world/ground.gd")
const HORIZONTAL_LIMIT := maxf(Movement.WALK, Movement.RUN) * 1.18
const VERTICAL_LIMIT := maxf(Movement.JUMP, Movement.FALL_LIMIT) * 1.18
const SEND_INTERVAL := 1.0 / 20.0
const JITTER_WINDOW := 0.5
# A single position sample cannot describe a route through a long outage.
const MAX_SAMPLE_WINDOW := 1.25
const FLOOR_SKIN := 0.15

var position: Vector3
var yaw := 0.0
var pose_ms: int
var _horizontal_credit := HORIZONTAL_LIMIT * JITTER_WINDOW
var _vertical_credit := VERTICAL_LIMIT * JITTER_WINDOW
var _takeoff_ms: int
var _takeoff_y: float
var _last_ms: int
var _clock_offset := 0
var _clock_started := false


func _init(start: Vector3, now_ms: int) -> void:
	position = start
	_takeoff_y = start.y
	_takeoff_ms = now_ms
	pose_ms = now_ms
	_last_ms = now_ms


func accept(next: Vector3, angle: float, now_ms: int, missed := 0, sent_ms := -1, support_y := -INF) -> bool:
	# A delayed batch can reach the host in one frame. Space its samples on the sender's
	# clock, anchored to the earliest transit observed. It can never advance past host time.
	if sent_ms >= 0:
		var offset := now_ms - sent_ms
		_clock_offset = mini(_clock_offset, offset) if _clock_started else offset
		_clock_started = true
		now_ms = clampi(sent_ms + _clock_offset, _last_ms, now_ms)
	var elapsed := maxf(0.0, (now_ms - _last_ms) / 1000.0)
	_last_ms = now_ms
	# Credit longer silences only when the movement stream skipped updates and host time elapsed.
	var window := minf(MAX_SAMPLE_WINDOW, JITTER_WINDOW + minf(elapsed, missed * SEND_INTERVAL))
	var limit := maxf(HORIZONTAL_LIMIT, Movement.top_speed() * 1.18) * Movement.surface_speed(position)
	_horizontal_credit = minf(_horizontal_credit + elapsed * limit, limit * window)
	_vertical_credit = minf(_vertical_credit + elapsed * VERTICAL_LIMIT, VERTICAL_LIMIT * window)
	if not next.is_finite() or not is_finite(angle):
		return false
	var offset := next - position
	var horizontal := Vector2(offset.x, offset.z).length()
	var vertical := absf(offset.y)
	if horizontal > _horizontal_credit or vertical > _vertical_credit:
		return false
	if absf(next.x) > Movement.EDGE + 0.01 or absf(next.z) > Movement.EDGE + 0.01:
		return false
	var standing := Ground.height_at(next.x, next.z) + Movement.HALF_HEIGHT
	# Carry a bounded jump/fall envelope off an upstairs landing or roof edge.
	var support := maxf(standing + Ground.MAX_BOULDER_HEIGHT,support_y + Movement.HALF_HEIGHT)
	var age := maxf(0,(now_ms-_takeoff_ms)/1000.0)
	var free_fall := minf(age,(Movement.JUMP+Movement.FALL_LIMIT)/Movement.GRAVITY)
	var flight := _takeoff_y+Movement.JUMP*free_fall-0.5*Movement.GRAVITY*free_fall*free_fall-Movement.FALL_LIMIT*(age-free_fall)
	if next.y < standing - FLOOR_SKIN or next.y > maxf(support+Movement.JUMP_HEIGHT,flight) + FLOOR_SKIN:
		return false
	if next.y <= support + FLOOR_SKIN:
		_takeoff_y = next.y
		_takeoff_ms = now_ms
	_horizontal_credit -= horizontal
	_vertical_credit -= vertical
	position = next
	pose_ms = now_ms
	yaw = wrapf(angle, -PI, PI)
	return true
