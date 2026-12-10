extends GutTest
const Garden = preload("res://world/evening/garden_enclosure.gd")
const Registry = preload("res://world/world_registry.gd")
var registry: Registry
var serial := 0
var origin := Vector2(20,16)

func before_each() -> void:
	registry = Registry.new()
	assert_true(registry.load_layers())
	serial = 0

func put(piece: String, center: Vector2, yaw := 0., level_y := 0.) -> String:
	serial += 1
	var pos := center+origin
	var fields := {"kind":"building","piece":piece,"pos":[pos.x,level_y,pos.y],"yaw":yaw,"level":0,
		"paid":Registry.Build.catalog.pieces[piece].cost,"builder":"nick","open":false}
	if Registry.Build.is_item(piece):
		fields.supports = []
	var id := "garden-%d"%serial
	registry.apply_event(registry.event_for("nick",id,{"op":"add","fields":fields}))
	return id

func loop(corners: Array, gate := true, cabin := false) -> Array:
	var ids := []
	for i in corners.size():
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i+1)%corners.size()]
		var dir := a.direction_to(b)
		for n in roundi(a.distance_to(b)/2.):
			var piece := "gate" if gate and i==0 and n==0 else "fence"
			if cabin and i==2:
				piece = "window" if n==0 else "wall"
			ids.append(put(piece,a+dir*(1+2*n),atan2(-dir.y,dir.x)))
	return ids

func square() -> Array:
	return [Vector2(-2,-2),Vector2(2,-2),Vector2(2,2),Vector2(-2,2)]

func test_square_and_l_shaped_enclosures_and_cabin_side() -> void:
	for corners: Array in [square(),[Vector2(-2,-2),Vector2(4,-2),Vector2(4,0),Vector2(2,0),Vector2(2,4),Vector2(-2,4)]]:
		before_each()
		put("garden_bed",Vector2.ZERO)
		loop(corners,true,true)
		var result := Garden.check(registry)
		assert_true(result.closed and result.gate)
		assert_eq(result.reasons,[])

func test_one_metre_opening_reports_world_position_and_missing_gate_independently() -> void:
	put("garden_bed",Vector2.ZERO)
	var ids := loop(square(),false)
	var report := Garden.check(registry)
	assert_true(report.closed)
	assert_false(report.gate)
	# The end rail turns out of the enclosure one metre before the corner.
	var id: String = ids[1]
	registry.apply_event(registry.event_for("nick",id,{"op":"remove"}))
	put("gate",Vector2(0,-2))
	report = Garden.check(registry)
	assert_false(report.closed)
	assert_true(report.gate)
	assert_gt(report.spots.size(),0)
	var gap: Array = report.spots[0].pos
	assert_almost_eq(float(gap[0]),origin.x+1.5,.01)
	assert_almost_eq(float(gap[2]),origin.y-2,.01)
	assert_string_contains(report.reasons[0],"Fence gap at")

func test_outside_bed_straddling_bed_and_detached_gate_never_complete() -> void:
	var id := put("garden_bed",Vector2(5,0))
	loop(square(),false)
	put("gate",Vector2(6,5))
	var report := Garden.check(registry)
	assert_false(report.closed)
	registry.apply_event(registry.event_for("nick",id,{"op":"remove"}))
	id = put("garden_bed",Vector2(1.6,0))
	assert_false(Garden.check(registry).closed)
	registry.apply_event(registry.event_for("nick",id,{"op":"remove"}))
	put("garden_bed",Vector2.ZERO)
	report = Garden.check(registry)
	assert_true(report.closed)
	assert_false(report.gate)

func test_gate_on_a_separate_inner_pen_does_not_complete_the_outer_garden() -> void:
	put("garden_bed",Vector2(-2,0))
	loop([Vector2(-6,-4),Vector2(6,-4),Vector2(6,4),Vector2(-6,4)],false)
	loop([Vector2(2,-1),Vector2(4,-1),Vector2(4,1),Vector2(2,1)],true)
	var result := Garden.check(registry)
	assert_true(result.closed)
	assert_false(result.gate)

func test_small_gap_tolerance_rotation_multiple_beds_and_different_heights() -> void:
	put("garden_bed",Vector2(9,4))
	put("garden_bed",Vector2.ZERO)
	var ids := loop(square(),true)
	assert_true(Garden.check(registry).closed)
	registry.apply_event(registry.event_for("nick",ids[2],{"op":"remove"}))
	put("fence",Vector2(2,-1),PI/2,2.4)
	assert_false(Garden.check(registry).closed)
	var bed := {"pos":[0,0,0],"yaw":.31}
	for gap: float in [.30,.45,.74,.78,1.0]:
		var corners := square()
		var edges := []
		for i in 4:
			var a: Vector2 = corners[i].rotated(.31)
			var b: Vector2 = corners[(i+1)%4].rotated(.31)
			if i==1:
				var middle := (a+b)/2
				var half := a.direction_to(b)*gap/2
				edges.append(Garden.segment(a,middle-half))
				edges.append(Garden.segment(middle+half,b))
			else:
				edges.append(Garden.segment(a,b,i==0))
		assert_eq(Garden.inspect(bed,edges).closed,gap<=.75,"Rotated gap %.2f"%gap)

func test_fence_end_and_corner_sockets_free_away_from_joint() -> void:
	const Placement = preload("res://world/build_placement.gd")
	put("fence",Vector2.ZERO)
	for offset: Vector2 in [Vector2(2.16,.09),Vector2(1.18,1.12)]:
		var socket := Placement.rail_socket(Vector3(origin.x+offset.x,0,origin.y+offset.y),0,registry)
		assert_false(socket.is_empty())
		var expected := Vector2(2,0) if offset.x>2 else Vector2(1,1)
		assert_eq(socket.xz,origin+expected)
		assert_almost_eq(absf(cos(socket.yaw)),1.0 if offset.x>2 else 0.0,.001)
	assert_true(Placement.rail_socket(Vector3(30,0,30),.31,registry).is_empty())
