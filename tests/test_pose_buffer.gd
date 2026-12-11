extends GutTest

const Buffer = preload("res://network/pose_buffer.gd")
const Stats = preload("res://network/link_stats.gd")


func test_jittered_arrivals_interpolate_on_sender_time_across_a_lost_update() -> void:
	var poses := Buffer.new()
	assert_false(poses.has_pose())
	poses.push(1000, 5000, Vector3.ZERO, deg_to_rad(170.0))
	poses.push(1050, 5075, Vector3.RIGHT, deg_to_rad(-170.0))
	poses.push(1150, 5155, Vector3.RIGHT * 3, deg_to_rad(-150.0))
	assert_eq(poses.sample(5010).x, 0.0)
	var half := poses.sample(5125)
	assert_almost_eq(half.x, 0.5, 0.001)
	assert_almost_eq(absf(half.w), PI, 0.001)
	poses.push(1050, 5160, Vector3.RIGHT * 99, 0.0)
	assert_almost_eq(poses.sample(5200).x, 2.0, 0.001)
	assert_eq(poses.sample(6000).x, 3.0)


func test_history_stays_bounded_and_a_late_frame_never_rewinds() -> void:
	var poses := Buffer.new()
	for n in 50:
		poses.push(1000 + n * 50, 5000 + n * 50, Vector3.RIGHT * n, 0)
	assert_lte(poses._times.size(), Buffer.CAPACITY)
	assert_eq(poses.sample(7500).x, 48.0)
	assert_eq(poses.sample(7490).x, 48.0)
	assert_eq(poses.sample(7600).x, 49.0)


func test_rtt_subtracts_remote_hold_time_and_loss_counts_missing_numbers_once() -> void:
	var a := Stats.new()
	var b := Stats.new()
	assert_true(b.observe(a.header(100), 9080))
	assert_true(a.observe(b.header(9100), 300))
	assert_eq(a.rtt_sum_ms, 180)
	a.header(310)
	var third := a.header(360)
	assert_true(b.observe(third, 9340))
	assert_false(b.observe(third, 9341))
	assert_eq(b.missing, 1)
	assert_eq(b.received, 2)
	b.corrections = 1
	assert_string_contains(b.report(1), "loss_pct=33.33 corrections=1")
	assert_true(b.observe(a.header(410), 9390))
	assert_eq(b.missing, 0)
	assert_eq(b.corrections, 0)


func test_late_join_reports_full_intervals_including_silent_connections() -> void:
	var guest := Stats.new(9900)
	assert_eq(guest.interval_report(4, 10000), "")
	assert_true(guest.observe(PackedInt64Array([1, 10200, 10100, 0]), 10300))
	assert_eq(guest.interval_report(4, 19899), "")
	assert_string_contains(guest.interval_report(4, 19900), "rtt_samples=1 rtt_sum_ms=200")
	assert_eq(guest.interval_report(4, 20000), "")
	assert_string_contains(guest.interval_report(4, 29900), "received=0 missing=0 rtt_samples=0")


func test_only_fresh_world_packets_extend_host_liveness() -> void:
	var link := Stats.new(100)
	var joined_at := 1000
	var limit := 15000
	assert_false(link.is_silent(15999, joined_at, limit))
	assert_true(link.is_silent(16000, joined_at, limit))
	var update := PackedInt64Array([1, 900, -1, 0])
	assert_true(link.observe(update, 1200))
	assert_false(link.observe(update, 15000))
	assert_false(link.is_silent(16199, joined_at, limit))
	assert_true(link.is_silent(16200, joined_at, limit))
