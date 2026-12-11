extends GutTest
## Nick 2026-12-11: arms went through bodies (the Mayor's belly, the band's
## chests) and people sank into benches. These checks pose every shared-rig
## villager in every clip and measure it, so new characters and new clips are
## caught too.

const Human = preload("res://characters/meshy_humanoid.gd")
const Musician = preload("res://world/evening/musician.gd")
const Props = preload("res://world/evening/evening_props.gd")
const CAST := {"mayor": 1.8, "bramble": 1.65, "clem": 1.75}
const SAMPLES := 8
const TOLERANCE := 0.006 # metres in the model's own units (about 1 cm in game)


func test_no_villager_arm_passes_through_their_body_in_any_clip() -> void:
	for who: String in CAST:
		var body := Human.new()
		add_child_autofree(body)
		body.setup("res://art/meshy/characters/%s.glb" % who, CAST[who])
		assert_not_null(body.guard, who + " has a measured body")
		assert_true(body.guard.ready, who + " body measured from its mesh")
		var raw_worst := 0.0
		for clip in body.animation.get_animation_list():
			var length := body.animation.get_animation(clip).length
			var worst := 0.0
			for i in SAMPLES:
				body.animation.play(clip)
				body.animation.seek(length * i / SAMPLES, true)
				body.curl_hands()
				raw_worst = maxf(raw_worst, body.guard.worst())
				body.keep_arms_clear()
				worst = maxf(worst, body.guard.worst())
			assert_lt(worst, TOLERANCE, "%s %s keeps arms out of the body" % [who, clip])
		# The check must be able to see real overlaps, or it proves nothing.
		if who == "mayor":
			assert_gt(raw_worst, 0.02, "without the guard the Mayor's hands do sink into his belly")


func test_band_elbows_stay_out_while_playing() -> void:
	for id in ["bramble", "clem"]:
		var actor := Musician.new()
		add_child_autofree(actor)
		actor.bench = Props.kit(actor, "bench", Vector3.ZERO)
		actor.setup(id)
		actor.playing = true
		for t in [0.0, 0.1, 0.23, 0.4, 0.6]:
			actor.set_pose(t)
			var worst := 0.0
			for side in ["Left", "Right"]:
				var points: Array = actor.model.guard.arm_points(side)
				for i in 4:
					worst = maxf(worst, float(actor.model.guard.depth(points[i]).depth))
			assert_lt(worst, TOLERANCE, "%s at %.2f s: elbows and forearms outside the body" % [id, t])


func test_mayor_sits_on_the_bench_top() -> void:
	var holder := Node3D.new()
	add_child_autofree(holder)
	var bench: Node3D = Props.kit(holder, "bench", Vector3(0, 0.2, 0))
	var body := Human.new()
	add_child_autofree(body)
	body.setup("res://art/meshy/characters/mayor.glb", 1.8)
	body.position = Vector3(0, 0.2, 0)
	body.play(&"Sit")
	body.seat_y = Human.seat_top(bench)
	body.animation.advance(0)
	body.keep_arms_clear()
	var hips := body.skeleton.find_bone("Hips")
	var t := body.skeleton.get_bone_pose(hips)
	var parent := body.skeleton.get_bone_parent(hips)
	while parent >= 0:
		t = body.skeleton.get_bone_pose(parent) * t
		parent = body.skeleton.get_bone_parent(parent)
	var hips_y := (body.skeleton.global_transform * t.origin).y
	assert_almost_eq(hips_y, body.seat_y + Human.SEAT_GAP, 0.01, "hips rest on the seat, whatever the bench height")
