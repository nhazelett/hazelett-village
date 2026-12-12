extends GutTest
const Ground = preload("res://world/ground.gd")
const Motion = preload("res://network/motion_state.gd")
const Movement = preload("res://world/movement.gd")
const Town = preload("res://world/evening/village_morning.gd")
const Save = preload("res://persistence/world_save.gd")
const Registry = preload("res://world/world_registry.gd")
const FIXTURE := "res://tests/fixtures/v0.5.1/"

func test_clear_suggestions_and_legacy_growth() -> void:
	var town := Town.fresh()
	var plots := Town.plots(town)
	assert_eq(plots.size(),9)
	for id in ["first-03","first-04","first-05"]:
		assert_false(plots.has(id))
	var occupied: Array[Rect2] = []
	for edges: Array in plots.values():
		var area := Town.rect(edges)
		assert_eq(area.size,Vector2(24,24))
		assert_false(Town._reserved(area))
		for other in occupied:
			assert_false(area.intersects(other,true))
		for point in [area.position,area.end,area.get_center()]:
			assert_almost_eq(Ground.height_at(point.x,point.y),Ground.height_at(area.get_center().x,area.get_center().y),.001)
		occupied.append(area)
	town.stones.append("outer-boundary")
	assert_eq(Town.plots(town).size(),20)
	for id in ["outer-03","outer-04","outer-05","outer-06","outer-07"]:
		assert_false(Town.plots(town).has(id))
	for id: String in Town.plots(town):
		if not id.begins_with("outer-"):
			continue
		var area := Town.rect(Town.plots(town)[id])
		assert_false(Town._reserved(area))
		for other in occupied:
			assert_false(area.intersects(other,true))
		occupied.append(area)
	town.claims = {"a":{"id":"first-04","name":"A","rect":[-6,34,6,46]},
		"b":{"id":"first-05","name":"B","rect":[-26,29,-14,41]}}
	Town.grow_claims(town)
	assert_eq(Town.rect(town.claims.a.rect).get_center(),Vector2(0,40))
	assert_eq(Town.rect(town.claims.b.rect).get_center(),Vector2(-20,35))
	assert_eq(Town.rect(town.claims.a.rect).size,Vector2(24,24))
	assert_almost_eq(Town.rect(town.claims.b.rect).size.x,16.0,.003)
	assert_false(Town.rect(town.claims.a.rect).intersects(Town.rect(town.claims.b.rect)))
	assert_eq(Town.plots(town)["first-05"],town.claims.b.rect)

func test_existing_claim_growth_stops_at_road_and_town() -> void:
	var town := Town.fresh()
	town.claims = {"road":{"id":"first-02","name":"A","rect":[7,-9,13,-3]},
		"town":{"id":"outer-02","name":"B","rect":[46,22,54,30]}}
	Town.grow_claims(town)
	for owner: String in town.claims:
		var area := Town.rect(town.claims[owner].rect)
		assert_false(Town._reserved(area))
		assert_lt(area.size.x,24.0)
		assert_true(Town._reserved(area.grow(.01)))
	assert_eq(Town.rect(town.claims.road.rect).get_center(),Vector2(10,-6))
	assert_eq(Town.rect(town.claims.town.rect).get_center(),Vector2(50,26))

func test_forested_edge_and_invisible_barrier() -> void:
	for side in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var end: Vector2 = side*319
		var approach: Vector2 = side*280
		assert_gt(Ground.height_at(end.x,end.y),Ground.height_at(approach.x,approach.y)+2)
		var y := Ground.height_at(end.x,end.y)+Movement.HALF_HEIGHT
		var motion := Motion.new(Vector3(end.x,y,end.y),0)
		assert_false(motion.accept(Vector3(side.x*320.1,y,side.y*320.1),0,60))
	assert_almost_eq(Movement.EDGE,319.6,.001)

func test_fords_are_shallow_and_water_halves_the_horizontal_budget() -> void:
	for z: float in Ground.Valley.FORDS:
		var x := Ground.Valley.channel(z)
		var y := Ground.height_at(x,z)
		var wet := Vector3(x,y+Movement.HALF_HEIGHT,z)
		assert_between(Ground.Valley.WATER_Y-y,.1,.35)
		assert_eq(Movement.surface_speed(wet),.5)
		assert_eq(Movement.surface_speed(wet+Vector3.RIGHT*20),1.0)
		var motion := Motion.new(wet,0)
		assert_false(motion.accept(wet+Vector3.FORWARD*3,0,500))
	var mid := Ground.Valley.channel(25)
	assert_gt(Ground.Valley.WATER_Y-Ground.height_at(mid,25),.6)

func test_shipped_wilds_resolve_to_stable_distinct_ids() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/wilds.json"))
	var one := Registry.new()
	var two := Registry.new()
	assert_true(one.load_layers())
	assert_true(two.load_layers(Registry.ROOT,one.drop_ops))
	var ids := {}
	for row: Dictionary in raw.objects:
		assert_false(ids.has(row.id))
		ids[row.id] = true
		assert_eq(one.objects[row.id],two.objects[row.id])
	assert_gt(ids.size(),3000)
	assert_eq(one.changes,{})

func test_real_v051_save_recovers_and_keeps_event_history() -> void:
	var dir := "user://a18-fixture-%d"%Time.get_ticks_usec()
	assert_eq(DirAccess.make_dir_recursive_absolute(dir),OK)
	for file in ["world.json","events.jsonl"]:
		assert_eq(DirAccess.copy_absolute(FIXTURE+file,dir.path_join(file)),OK)
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE+"world.json"))
	var log := FileAccess.get_file_as_string(FIXTURE+"events.jsonl")
	assert_eq(int(old.schema_version),12)
	var world := Save.new(dir)
	assert_true(world.open_world())
	assert_eq(world.object_changes,old.object_changes)
	assert_eq(world.players,old.players)
	assert_eq(world.gathering.sites,old.gathering.sites)
	for material: String in old.gathering.stockpile:
		assert_eq(int(world.gathering.stockpile[material]),int(old.gathering.stockpile[material]))
	assert_eq(world.evening.data.town.hearth,old.missions.town.hearth)
	for actor: String in old.missions.town.claims:
		var before := Town.rect(old.missions.town.claims[actor].rect)
		var after := Town.rect(world.evening.data.town.claims[actor].rect)
		assert_eq(before.get_center(),after.get_center())
		assert_true(after.encloses(before))
	assert_true(world.save("valley_upgrade"))
	world.events.close()
	var next := Save.new(dir)
	assert_true(next.open_world())
	assert_eq(next.evening.data.town.claims,world.evening.data.town.claims)
	assert_true(FileAccess.get_file_as_string(dir.path_join("events.jsonl")).begins_with(log))
	next.events.close()


func test_scenery_refresh_and_live_gathering_agree_on_clear_ground() -> void:
	var world := Registry.new()
	assert_true(world.load_layers())
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE+"world.json"))
	assert_true(world.restore(saved.object_changes))
	world.town = saved.missions.town
	Town.grow_claims(world.town)
	world.fixture_positions = {"park":[3,8],"marker":[-16,-16]}
	var clearance := world.Fixtures.clearance(world)
	var queries: Array[Vector2] = [Vector2(3,8),Vector2(-16,-16),Vector2(175,20),Vector2(33,-6)]
	for deed: Dictionary in world.town.claims.values():
		var area := Town.rect(deed.rect)
		queries.append_array([area.position,area.get_center(),area.end+Vector2.ONE*.6])
	for edges: Array in Town.plots(world.town).values():
		var flag := Town.marker(edges)
		queries.append_array([flag,flag-Vector2.ONE*1.4,flag+Vector2.ONE*2.5])
	for point in queries:
		var area := Rect2(point-Vector2.ONE*.4,Vector2.ONE*.8)
		var live := world.Fixtures.ground_blocked(world,Vector3(point.x,0,point.y),area)
		assert_eq(clearance.blocks(area),live,str(point))
