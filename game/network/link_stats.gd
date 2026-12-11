extends RefCounted
## One link, both directions. Each 20 Hz update carries a sequence number, send time and
## an echo of the latest incoming timestamp with the receiver's time spent holding it.
const REPORT_INTERVAL_MS := 10000
var _next_report: int
var _sent := 0
var _last_sequence := 0
var _remote_stamp := -1
var _arrived := 0
var _last_echo := -1
var gap := 0
var received := 0
var missing := 0
var corrections := 0
var samples := 0
var rtt_sum_ms := 0


func _init(connected_ms := Time.get_ticks_msec()) -> void:
	_next_report = connected_ms + REPORT_INTERVAL_MS


func interval_report(id: int, now: int) -> String:
	if now < _next_report:
		return ""
	_next_report = now + REPORT_INTERVAL_MS
	return report(id)


func is_silent(now: int, joined_at: int, limit_ms: int) -> bool:
	return now - maxi(_arrived, joined_at) >= limit_ms


func header(now: int) -> PackedInt64Array:
	_sent += 1
	return PackedInt64Array([_sent, now, _remote_stamp, now - _arrived])


func observe(data: PackedInt64Array, now: int) -> bool:
	if data.size() != 4 or data[0] <= _last_sequence or data[1] < 0:
		return false
	gap = data[0] - _last_sequence - 1 if _last_sequence else 0
	missing += gap
	received += 1
	_last_sequence = data[0]
	_remote_stamp = data[1]
	_arrived = now
	if data[2] > _last_echo and data[2] <= now and data[3] >= 0:
		_last_echo = data[2]
		rtt_sum_ms += maxi(0, now - data[2] - data[3])
		samples += 1
	return true


func report(id: int) -> String:
	var ping := float(rtt_sum_ms) / samples if samples else -1.0
	var loss := 100.0 * missing / (received + missing) if received + missing else -1.0
	var message := "Network peer=%d ping_ms=%.1f loss_pct=%.2f corrections=%d received=%d missing=%d rtt_samples=%d rtt_sum_ms=%d" % [
		id, ping, loss, corrections, received, missing, samples, rtt_sum_ms]
	received = 0
	missing = 0
	corrections = 0
	samples = 0
	rtt_sum_ms = 0
	return message
