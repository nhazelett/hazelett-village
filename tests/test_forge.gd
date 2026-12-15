extends GutTest
const Smith = preload("res://world/evening/smith.gd")
const Gather = preload("res://world/gathering.gd")

func test_forge_debits_once_and_ore_persists() -> void:
	var t := {"chapter":3,"step":0}
	var gather := Gather.new()
	gather.stockpile = {"wood":20,"stone":19}
	var p := Smith.Town.ground(Smith.site(t)+Smith.POINTS[0])
	assert_eq(Smith.near(t,p),"smith-build")
	assert_false(Smith.trade(t,gather.stockpile,"smith-build"))
	gather.stockpile.stone = 20
	assert_true(Smith.trade(t,gather.stockpile,"smith-build"))
	assert_eq(Smith.near(t,p),"")
	assert_eq(gather.stockpile.wood,0)
	for i in 10:
		assert_true(Smith.trade(t,gather.stockpile,"smith-mine"))
	assert_eq(t.step,2)
	var saved := gather.snapshot()
	gather.restore(saved)
	assert_eq(gather.stockpile.ore,10)
	for i in 20:
		assert_true(Smith.trade(t,gather.stockpile,"smith-pump"))
	assert_eq(t.step,3)
	assert_eq(Smith.near(t,p),"")
