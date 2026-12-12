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

func test_wild_sites_stay_clear_of_village_water_and_lots() -> void:
	var sites := Farm.bushes()
	assert_eq(sites.size(),24)
	assert_eq(sites,Farm.bushes())
	for p: Vector3 in sites.values():
		var at := Vector2(p.x,p.z)
		assert_lt(p.z,-34.)
		assert_gt(p.y,Farm.Ground.Valley.WATER_Y)
		assert_false(Farm.Ground.on_path(p.x,p.z,Farm.Ground.Areas.trail(),4.))
		for ring: Dictionary in Farm.Ground.plot_catalog.bounds:
			assert_lt(at.length()+2.,float(ring.radius)-float(ring.side)*.708)
