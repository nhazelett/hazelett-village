extends GutTest

const Human = preload("res://characters/meshy_humanoid.gd")

func test_hale_relaxes_only_between_activities() -> void:
	var hale := Human.new()
	add_child_autofree(hale)
	hale.setup("res://art/meshy/characters/mayor.glb", 1.8)
	hale.set_process(false)
	for clip in [&"Idle", &"Sit"]:
		hale.play(clip)
		hale.unfocused = true
		for i in 32:
			hale._process(1.0 / 30.0)
		assert_eq(hale._idle_mix, 1.0, "settles into " + str(clip))
		hale.unfocused = false
		for i in 10:
			hale._process(1.0 / 30.0)
		assert_eq(hale._idle_mix, 0.0, "focuses when the player talks")
	hale.unfocused = true
	hale.play(&"Walk")
	for i in 10:
		hale._process(1.0 / 30.0)
	assert_eq(hale._idle_mix, 0.0, "walking takes priority")
	hale.play(&"Idle")
	hale.arms_busy = true
	hale._process(.1)
	assert_eq(hale._idle_mix, 0.0, "instrument pose takes priority")
	hale.arms_busy = false
	hale.dancing = true
	hale.beat_time = 0.0
	hale._process(.1)
	assert_eq(hale._idle_mix, 0.0, "dance takes priority")
	hale.dancing = false
	hale.gesture(&"Nod")
	hale._process(.05)
	assert_eq(hale._idle_mix, 0.0, "gestures take priority")
