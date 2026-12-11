extends RefCounted
## Draw on the sender's timeline. The local monotonic clocks can have different origins.
const DELAY_MS := 100
const CAPACITY := 12
var delay_ms := DELAY_MS
var _times: Array[int] = []
var _poses: Array[Vector4] = []
var _offset := 0
var _cursor := -1


func push(stamp: int, arrival: int, point: Vector3, yaw: float) -> void:
	if not _times.is_empty() and stamp <= _times.back():
		return
	var offset := arrival - stamp
	if _times.is_empty():
		_offset = offset
	else:
		# Follow an earlier packet immediately; allow slow clock drift the other way.
		var drift := floori(stamp * 0.001) - floori(_times.back() * 0.001)
		_offset = mini(offset, _offset + drift)
	_times.append(stamp)
	_poses.append(Vector4(point.x, point.y, point.z, yaw))
	if _times.size() > CAPACITY:
		_times.pop_front()
		_poses.pop_front()


func has_pose() -> bool:
	return not _times.is_empty()


func sample(now: int) -> Vector4:
	_cursor = maxi(_cursor, now - _offset - delay_ms)
	while _times.size() > 1 and _times[1] <= _cursor:
		_times.pop_front()
		_poses.pop_front()
	if _times.size() == 1 or _cursor <= _times[0]:
		return _poses[0]
	var weight := float(_cursor - _times[0]) / (_times[1] - _times[0])
	var pose := _poses[0].lerp(_poses[1], weight)
	pose.w = lerp_angle(_poses[0].w, _poses[1].w, weight)
	return pose
