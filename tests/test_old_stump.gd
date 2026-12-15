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
