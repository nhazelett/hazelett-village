extends GutTest
const Town = preload("res://world/evening/village_morning.gd")
const Zones = Town.Zones
const Registry = preload("res://world/world_registry.gd")
const Story = preload("res://world/evening/first_evening.gd")
const Save = preload("res://persistence/world_save.gd")

func test_same_shape_from_the_first_build_to_the_mayors_paint() -> void:
	var town := Town.fresh()
	var mask := Zones.mask({})
	for p: Vector2 in [Vector2(-25,-8),Vector2(9,51),Vector2(32,-10),Vector2(0,199),Vector2(-171,217),Vector2(174,104),Vector2(12,60),Vector2(-170,89),Vector2(170,232),Vector2(-50,30)]:
		var inside := mask.get_pixelv(Vector2i((p-Zones.ORIGIN)*Zones.PIXELS)).r>.5
		var box := AABB(Vector3(p.x-.05,4,p.y-.05),Vector3(.1,1,.1))
		assert_eq(Registry.Build.zone(box)!="",inside,str(p))
		for revealed in [false,true]:
			town.welcomed = revealed
			assert_eq(Town.build_reason(town,[box],"a")!="",inside,str(p))
	assert_true(Zones.overlaps(Rect2(-15,31.95,30,1)))
	assert_true(Zones.overlaps(Rect2(-16,51,32,.1)))
	assert_true(Zones.overlaps(Rect2(-40,71.9,80,.2)))
	assert_false(Zones.overlaps(Rect2(10,50,10,5)))
	assert_ne(Zones.land_reason(Rect2(319,-1,2,2)),"")
	assert_ne(Zones.land_reason(Rect2(175,-1,12,2)),"")

func test_old_deed_wins_and_is_never_offered_twice() -> void:
	var town := Town.fresh()
	town.claims["a"] = {"name":"A","rect":[-12,92,12,116],"id":"first-04"}
	var box := AABB(Vector3(-1,0,103),Vector3(2,2,2))
	assert_eq(Town.build_reason(town,[box],"a"),"")
	assert_ne(Town.build_reason(town,[box],"b",false,true),"")
	assert_eq(Town.build_reason(town,[box],"a",true),"")
	assert_eq(Town.plots(town)["first-04"],town.claims.a.rect)
	assert_eq(Zones.mask(town.claims).get_pixelv(Vector2i((Vector2(0,104)-Zones.ORIGIN)*Zones.PIXELS)).r,0.0)
	box.position.x = 11.5
	assert_eq(Town.build_reason(town,[box],"a"),Zones.RESERVED)
	var world := Registry.new()
	world.objects["old"] = {"kind":"building","piece":"floor","pos":[56,0,74],"yaw":0.0}
	assert_true(Town.occupied(Rect2(54,75-1.1,2,2),town,world))
	assert_true(world.objects.has("old"))

func test_free_choice_is_local_exclusive_and_persistent_without_grading() -> void:
	var world := Registry.new()
	assert_true(world.load_layers())
	var folder := "user://zone-test-%d"%Time.get_ticks_usec()
	var save := Save.new(folder)
	assert_true(save.open_world())
	var story = save.evening
	story.data.town.welcomed = true
	var at := Town.ground(Vector2(-171,-70))
	var id := Town.home_id(at)
	assert_false(Town.claim(story,world,"one","A",id,Vector3.ZERO))
	assert_false(Town.claim(story,world,"one","A","home-0_105",Town.ground(Vector2(0,105))))
	assert_false(Town.claim(story,world,"one","A","home-e_4",at))
	assert_true(Town.claim(story,world,"one","A",id,at))
	assert_false(Town.claim(story,world,"two","B",id,at))
	assert_false(Town.claim(story,world,"one","A","home--200_-70",Town.ground(Vector2(-200,-70))))
	var before: Dictionary = story.data.town.claims.duplicate(true)
	assert_true(save.save("zones"))
	save.events.close()
	save = Save.new(folder)
	assert_true(save.open_world())
	assert_eq(save.evening.data.town.claims,before)
	save.events.close()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)

func test_fireside_seat_needs_an_active_board_request_and_the_right_radius() -> void:
	var prior = NetTransport.evening
	var story := Story.new()
	NetTransport.evening = story
	var bench := {"piece":"bench","pos":[0,0,-7],"yaw":0.0,"level":0,"error":""}
	assert_false(NetTransport.mission_permit(bench))
	story.data.board.fireside_seat = {"done":false,"amount":0}
	assert_true(NetTransport.mission_permit(bench))
	bench.pos[2] = -8.1
	assert_false(NetTransport.mission_permit(bench))
	bench.pos[2] = -7
	story.data.board.fireside_seat.done = true
	assert_false(NetTransport.mission_permit(bench))
	NetTransport.evening = prior

func test_old_lane_clears_the_bed_and_returns_to_market() -> void:
	assert_true(Zones.approach({}).is_empty())
	var lane := Zones.approach({"owner":[[1,9,11,19],[-3,9,3,16]]})
	assert_eq(lane.size(),24)
	for i in range(1,lane.size()):
		var near := Geometry2D.get_closest_point_to_segment(Vector2(.1,12.6),lane[i-1],lane[i])
		assert_gt(near.distance_to(Vector2(.1,12.6)),7.0)
	assert_eq(lane[22],Vector2(0,44))
