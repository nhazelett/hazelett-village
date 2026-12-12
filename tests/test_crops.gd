extends GutTest
const Farm = preload("res://world/farm.gd")
const Gather = preload("res://world/gathering.gd")

func test_one_day_including_reload_and_a_different_harvester() -> void:
	var host := Gather.new()
	var seeds := [{"kind":"seed","id":"carrots","count":1}]
	var plant := host.farm.action("bed","carrots",seeds,100)
	host.farm.apply("bed",plant,seeds,host.stockpile,100)
	assert_true(seeds.is_empty())
	var snapshot := host.snapshot()
	assert_true(Gather.valid(snapshot))
	var other := Gather.new()
	other.restore(snapshot)
	assert_false(other.farm.ready("bed",699.999))
	assert_true(other.farm.action("bed","",[],699.99).is_empty())
	assert_true(other.farm.ready("bed",700))
	var harvest := other.farm.action("bed","",[],700)
	other.farm.apply("bed",harvest,[],other.stockpile,700)
	assert_eq(other.stockpile.food,3)
	assert_false(other.farm.ready("bed",701))
	assert_true(other.farm.action("bed","",[],701).is_empty())
