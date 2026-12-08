extends RefCounted

# Credit accrues on the host clock, so sending extra packets cannot buy distance.
const HORIZONTAL_LIMIT := 6.0
const VERTICAL_LIMIT := 12.0
const JITTER_WINDOW := 0.22

var position: Vector3
var yaw := 0.0
var _horizontal_credit := HORIZONTAL_LIMIT * JITTER_WINDOW
var _vertical_credit := VERTICAL_LIMIT * JITTER_WINDOW
var _last_ms: int


func _init(start: Vector3, now_ms: int) -> void:
	position = start
	_last_ms = now_ms


func accept(next: Vector3, angle: float, now_ms: int) -> bool:
	var elapsed := maxf(0.0, (now_ms - _last_ms) / 1000.0)
	_last_ms = now_ms
	_horizontal_credit = minf(_horizontal_credit + elapsed * HORIZONTAL_LIMIT, HORIZONTAL_LIMIT * JITTER_WINDOW)
	_vertical_credit = minf(_vertical_credit + elapsed * VERTICAL_LIMIT, VERTICAL_LIMIT * JITTER_WINDOW)
	if not next.is_finite() or not is_finite(angle):
		return false
	var offset := next - position
	var horizontal := Vector2(offset.x, offset.z).length()
	var vertical := absf(offset.y)
	if horizontal > _horizontal_credit or vertical > _vertical_credit:
		return false
	if absf(next.x) > 11.1 or absf(next.z) > 11.1 or next.y < 0.85 or next.y > 3.1:
		return false
	_horizontal_credit -= horizontal
	_vertical_credit -= vertical
	position = next
	yaw = wrapf(angle, -PI, PI)
	return true
