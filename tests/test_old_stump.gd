extends GutTest

const Oak = preload("res://world/old_stump.gd")
const Tokens = preload("res://world/critter_tokens.gd")
const Save = preload("res://world/critter_save.gd")

func test_only_late_story_or_explicit_testing_allows_the_stump() -> void:
	for day in range(1,8):
		assert_eq(Oak.mode({"chapter":day},true),"")
		assert_eq(Oak.mode({"chapter":day,"stump_preview":true},false),"")
		assert_eq(Oak.mode({"chapter":day,"stump_preview":true},true),"preview")
	assert_eq(Oak.mode({"chapter":8},false),"story")
	assert_eq(Oak.mode({"chapter":9,"stump_felled":true},true),"")

func test_bystanders_do_not_inflate_health_and_arrivals_cannot_heal() -> void:
	var oak := Oak.new(Oak.ID,Oak.KEY,"preview",Vector3.ZERO)
	var party := {1:Vector3.RIGHT,2:Vector3.LEFT,3:Vector3.BACK,4:Vector3.FORWARD,5:Vector3.RIGHT*41}
	oak.count_party(party)
	assert_eq(oak.party,4)
	oak.hurt(26.5,1,Vector3.RIGHT,true,1,Tokens.new())
	assert_almost_eq(oak.health,470.0,.001)
	oak.count_party({1:Vector3.ZERO})
	assert_eq(oak.party,4)
	assert_eq(oak.saved().party,4)
	assert_true(Save.valid({Oak.ID:oak.saved()}))
	var solo := Oak.new(Oak.ID,Oak.KEY,"story",Vector3.ZERO)
	solo.count_party({1:Vector3.RIGHT})
	solo.hurt(26.5,1,Vector3.RIGHT,true,1,Tokens.new())
	assert_eq(solo.health,453.5)

func test_rooted_sweep_break_and_quake() -> void:
	var tokens := Tokens.new()
	var oak := Oak.new(Oak.ID,Oak.KEY,"preview",Vector3.ZERO)
	var party := {1:Vector3.RIGHT*2,2:Vector3.LEFT*4,3:Vector3.BACK*6}
	var hits := []
	var tick := func(now: float):
		oak.tick(.03,now,party,tokens,func(at,delta):return at+delta,
			func(peer,damage,_id,_kind):hits.append([peer,damage]);return true)
	tick.call(1)
	assert_eq(oak.attack_id,"stump_sweep")
	assert_true(oak.attack.parry)
	oak.hurt(40,1,Vector3.RIGHT,true,1.1,tokens)
	assert_eq(oak.attack_phase,"windup")
	tick.call(oak.phase_until)
	assert_true(oak.parry_window(oak.phase_since+.01))
	tick.call(oak.strike_at)
	assert_eq(hits,[[1,10.0]])
	oak.hurt(210,1,Vector3.RIGHT,false,3,tokens)
	assert_eq(oak.state,"recover")
	assert_true(tokens.holders.is_empty())
	tick.call(5)
	assert_eq(oak.attack_phase,"")
	tick.call(6.2)
	assert_eq(oak.attack_id,"stump_quake")
	assert_false(oak.attack.parry)
	tick.call(oak.phase_until)
	tick.call(oak.strike_at)
	assert_eq(hits,[[1,10.0],[1,16.0],[2,16.0]])
	assert_eq(oak.position,Vector3.ZERO)
	tick.call(oak.phase_until)
	tick.call(oak.until+.01)
	assert_eq(oak.attack_id,"stump_sweep")
	oak.hurt(300,1,Vector3.RIGHT,true,12,tokens)
	assert_eq(oak.state,"dead")
	assert_true(tokens.holders.is_empty())

func test_disabling_preview_while_locked_releases_the_view() -> void:
	var lock := preload("res://world/lock_on.gd").new()
	var target := Node3D.new()
	add_child(target)
	lock.set_target(target)
	target.free()
	assert_false(lock.locked())

func test_pursuit_stops_for_the_tell_and_cannot_leave_the_clearing() -> void:
	var oak := Oak.new(Oak.ID,Oak.KEY,"preview",Vector3.ZERO)
	var tokens := Tokens.new()
	var party := {1:Vector3.BACK*6.0}
	var tick := func(now: float):
		oak.tick(.05,now,party,tokens,func(at,stride):return at+stride,func(_p,_d,_i,_k):return true)
	for i in 45:
		tick.call(i*.05)
		if oak.state=="attack":
			break
	assert_gt(oak.position.z,2.0)
	assert_eq(oak.attack_id,"stump_sweep")
	assert_lt(float(oak.attack.get("windup",10)),.9)
	var planted := oak.position
	var facing := oak.yaw
	party[1] = Vector3.RIGHT*2
	tick.call(oak.phase_since+.4)
	assert_eq(oak.position,planted)
	assert_eq(oak.yaw,facing)
	oak.suspend(tokens,3)
	party[1] = Vector3.BACK*9.0
	for i in 90:
		tick.call(4+i*.05)
	assert_lte(oak.position.length(),4.51)
	assert_eq(oak.health,480.0)
	oak.hurt(30,1,Vector3.ZERO,false,10,tokens)
	party.clear()
	for i in 85:
		tick.call(11+i*.05)
	assert_lt(oak.position.length(),.2)
	assert_eq(oak.health,450.0)
	assert_true(tokens.holders.is_empty())

func test_gold_rewards_each_parry_and_red_stays_planted_until_impact() -> void:
	var oak := Oak.new(Oak.ID,Oak.KEY,"preview",Vector3.ZERO)
	var tokens := Tokens.new()
	var tick := func(now: float):
		oak.tick(.05,now,{1:Vector3.BACK*2},tokens,func(at,stride):return at+stride,func(_p,_d,_i,_k):return true)
	for now: float in [1.0,4.0]:
		tick.call(now)
		tick.call(oak.phase_until)
		assert_true(oak.parry_window(oak.phase_since+.02))
		oak.stagger(1.4,now+1,tokens)
		assert_true(tokens.holders.is_empty())
		assert_gte(oak.stagger_until,now+2.4)
	tick.call(7)
	assert_eq(oak.attack_id,"stump_quake")
	assert_lt(float(oak.attack.windup),1.25)
	tick.call(oak.phase_until)
	tick.call(oak.strike_at)
	assert_eq(oak.position,Vector3.ZERO)
	tick.call(oak.phase_until)
	for i in 15:
		tick.call(oak.phase_since+.05*i)
	assert_lt(oak.position.z,-.6)

func test_half_health_interrupt_does_not_credit_a_parry() -> void:
	var oak := Oak.new(Oak.ID,Oak.KEY,"preview",Vector3.ZERO)
	var tokens := Tokens.new()
	var result := []
	oak.report_attack = func(_body,_hits,why): result.append(why)
	oak.tick(.03,1,{1:Vector3.RIGHT},tokens,func(at,stride):return at+stride,func(_p,_d,_i,_k):return true)
	oak.hurt(241,1,Vector3.RIGHT,false,1.4,tokens)
	assert_eq(result,["interrupted"])
	assert_true(tokens.holders.is_empty())

func test_trunk_stops_inward_travel_but_keeps_the_escape_direction() -> void:
	var lock = preload("res://world/lock_on.gd")
	var toward := Vector3(0,1,2)
	var step: Vector3 = lock.clear_trunk(Vector3(1,-2,10),toward,.1)
	assert_almost_eq(step,Vector3(1,-2,1.8),Vector3.ONE*.001)
	assert_eq(lock.clear_trunk(Vector3.FORWARD,toward,.1),Vector3.FORWARD)
	assert_eq(lock.clear_trunk(Vector3.RIGHT,toward,.1),Vector3.RIGHT)
