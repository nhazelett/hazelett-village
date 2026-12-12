extends GutTest
const Steps = preload("res://world/footfalls.gd")

func test_player_scene_carries_all_contacts() -> void:
	var body := preload("res://world/player.tscn").instantiate()
	var bank := body.get_node("Footstep").stream as AudioStreamWAV
	body.free()
	assert_not_null(bank)
	Steps.prepare(bank)
	assert_eq(bank.format,AudioStreamWAV.FORMAT_16_BITS)
	assert_false(bank.stereo)
	assert_eq(bank.mix_rate,24000)
	assert_eq(Steps._clips.size(),36)
	var seen := {}
	var pcm := bank.data
	var offset := 0
	for cut in Steps._clips:
		var data := cut.data
		assert_eq(data.size(),19200)
		assert_true(data == pcm.slice(offset,offset+Steps.BYTES))
		offset += Steps.BYTES
		assert_eq(data.decode_s16(0),0)
		assert_eq(data.decode_s16(data.size()-2),0)
		seen[hash(data)] = true
	assert_eq(seen.size(),36)

func test_new_mix_has_a_prompt_attack_and_a_quiet_release_per_step() -> void:
	var body := preload("res://world/player.tscn").instantiate()
	Steps.prepare(body.get_node("Footstep").stream as AudioStreamWAV)
	body.free()
	for cut in Steps._clips.slice(0,3*Steps.TAKES):
		var data: PackedByteArray = cut.data
		var attack := 0
		var peak := 0
		var tail := 0
		for i in data.size()/2:
			var value := absi(data.decode_s16(i*2))
			if i < 720: # first 30 ms
				attack = maxi(attack,value)
			if i >= 6000: # after 250 ms
				tail = maxi(tail,value)
			peak = maxi(peak,value)
		assert_gt(attack,1000)
		assert_between(peak,5000,26550)
		assert_lt(tail,peak/5)


func test_no_immediate_repeats_and_no_starved_takes() -> void:
	var steps := Steps.new()
	for surface in Steps.SURFACES:
		var previous := -1
		for round_index in 5:
			var seen := {}
			for i in Steps.TAKES:
				var pick := steps.next_take(surface)
				assert_ne(pick,previous)
				seen[pick] = true
				previous = pick
			assert_eq(seen.size(),Steps.TAKES)

func test_two_alternating_plants_per_stride_at_different_render_rates() -> void:
	for clip: StringName in Steps.PLANTS:
		for frames: int in [9,24,60]:
			var steps := Steps.new()
			var strikes := []
			for i in frames*4:
				var phase := (i%frames)/float(frames)
				var side := steps.contact(clip,phase,true,.45/frames)
				if side>=0:
					strikes.append(side)
			assert_eq(strikes.size(),8,str(clip))
			for i in range(1,strikes.size()):
				assert_ne(strikes[i],strikes[i-1])

func test_liftoff_pausing_and_gait_changes_cannot_double_tap() -> void:
	var steps := Steps.new()
	assert_eq(steps.contact(&"move/Jog",.0,true,.016),0)
	assert_eq(steps.contact(&"move/Walk",.0,true,.016),-1)
	assert_eq(steps.contact(&"move/Walk",.50,false,.5),-1)
	assert_eq(steps.contact(&"move/Walk",.68,true,.2),-1)
	assert_eq(steps.contact(&"move/Walk",.68,true,.2),-1)
	assert_eq(steps.contact(&"move/Walk",.02,true,.2),1)
	assert_eq(steps.contact(&"",0,false,.2),-1)

func test_boot_ray_hits_real_floor_and_jumps_make_no_extra_sound() -> void:
	var deck := preload("res://world/build_mesh.gd").body({"piece":"floor"},false)
	add_child_autofree(deck)
	var body := preload("res://world/player.tscn").instantiate()
	body.peer_id = 144
	body.position = Vector3(0,.9,0)
	add_child_autofree(body)
	body.set_process(false)
	body.set_physics_process(false)
	var steps = body._steps
	if not steps:
		steps = Steps.new()
		steps.setup(body,1)
	await get_tree().physics_frame
	var anim: AnimationPlayer = body.get_node("Settler").animation
	anim.play(&"move/Jog",0)
	anim.seek(.0,true)
	var motion := Vector3.FORWARD*3.8
	steps.tick(body,motion,false,.2)
	assert_null(steps._players[0].stream)
	steps.tick(body,motion,true,.2)
	var pick := Steps._clips.find(steps._players[0].stream)
	assert_between(pick,18,23,"the left boot sampled the floor under it")
	anim.seek(.38,true)
	steps.tick(body,motion,true,.2)
	assert_between(Steps._clips.find(steps._players[1].stream),18,23)
	assert_ne(steps._players[0].stream,steps._players[1].stream)
	var old: AudioStream = steps._players[0].stream
	anim.seek(0,true)
	steps.tick(body,Vector3.ZERO,true,.2)
	assert_eq(steps._players[0].stream,old)
	steps._players[0].stop()
	steps._players[1].stop()
