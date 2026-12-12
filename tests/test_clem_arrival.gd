extends GutTest

const Wagon = preload("res://world/evening/evening_wagon.gd")
const Musician = preload("res://world/evening/musician.gd")
const Story = preload("res://world/evening/first_evening.gd")
const Movement = preload("res://world/movement.gd")
const Slots = preload("res://network/player_slots.gd")

func test_last_stretch_is_a_walk_on_the_original_clock() -> void:
	var drive := float(Story.chain.scene.drive_seconds)
	var start := Wagon.road_distance(66,0,drive)
	assert_almost_eq(66-start,10.168,.001)
	var previous := start
	var peak := 0.0
	var slowest := INF
	for i in range(1,541):
		var next := Wagon.road_distance(66,drive*i/540.0,drive)
		var speed := (next-previous)*540.0/drive
		peak = maxf(peak,speed)
		slowest = minf(slowest,speed)
		previous = next
	assert_true(peak <= 1.241 and slowest >= 0.0)
	assert_almost_eq(Wagon.road_distance(66,drive-.1,drive),66.0,.005)
	assert_eq(Wagon.road_distance(66,drive+20,drive),66.0)
	assert_eq(Wagon.road_distance(5,0,drive),0.0)

func test_sleeping_passenger_rides_and_is_released_only_once() -> void:
	var wagon := Wagon.new()
	add_child_autofree(wagon)
	wagon.board_mayor()
	var mayor := wagon.sleeper
	wagon.board_mayor()
	assert_same(wagon.sleeper,mayor)
	assert_true(mayor.face.asleep)
	var local := mayor.transform
	wagon.position = Vector3(8,.25,4)
	wagon.rotation.y = -1.1
	wagon.place_on_road(54,true)
	assert_eq(mayor.transform,local)
	assert_lt(wagon.to_local(mayor.global_position).z,0.0)
	var old := mayor.global_position
	var passenger := wagon.disembark()
	add_child_autofree(passenger)
	assert_same(mayor,passenger)
	assert_almost_eq(passenger.global_position,old,Vector3.ONE*.001)
	assert_false(passenger.face.asleep)
	assert_null(wagon.disembark())

func test_fiddle_only_comes_up_for_the_seated_duet() -> void:
	var clem := Musician.new()
	add_child_autofree(clem)
	clem.setup("clem")
	for riding: bool in [true,false]:
		clem.riding = riding
		clem.set_pose(.2)
		var rest := clem.to_local(clem.instrument.global_transform*clem._body())
		assert_gt(clem._joint("Neck").y-rest.y,.17)
	clem.playing = true
	clem._process(.24)
	assert_almost_eq(clem._lift,.5,.001)
	clem._process(.26)
	clem.set_pose(1)
	var held := clem.to_local(clem.instrument.global_transform*clem._body())
	assert_almost_eq(held.y,clem._joint("Neck").y-.085,.01)
	clem.playing = false
	clem._process(.5)
	clem.set_pose(2)
	assert_eq(clem._lift,0.0)
	clem.playing = true
	clem.riding = true
	clem._process(.6)
	assert_eq(clem._lift,0.0)

func test_hearth_returns_have_distinct_clear_positions() -> void:
	var world = preload("res://world/world_registry.gd").new()
	var saved = NetTransport.registry
	NetTransport.registry = world
	var reserved: Array[Vector3] = []
	var space := get_viewport().world_3d.direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = CapsuleShape3D.new()
	query.collision_mask = 1
	for slot in range(1,Slots.count()+1):
		var p := NetTransport._hearth_spot(slot,reserved,space,query)
		assert_eq(p,Movement.spawn_position(slot))
		reserved.append(p)
	var other := NetTransport._hearth_spot(1,reserved,space,query)
	assert_true(other.is_finite() and not reserved.has(other))
	NetTransport.registry = saved
