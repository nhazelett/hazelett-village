extends GutTest
const Surface = preload("res://world/foot_surface.gd")
const Ground = preload("res://world/ground.gd")
const Kit = preload("res://world/build_mesh.gd")
const Valley = Ground.Valley
var previous: PackedVector2Array

func before_each() -> void:
	previous = Ground.wagon_path.duplicate()
	Ground.set_paths(PackedVector2Array())

func after_each() -> void:
	Ground.set_paths(previous)

func test_footsteps_follow_the_live_wagon_route_and_western_trail() -> void:
	var floor_body := Ground.new()
	autofree(floor_body)
	floor_body.collision_layer = 5
	assert_eq(Surface.at(Vector3(3,0,-1),floor_body),"dirt")
	var patch := Vector3(17,0,3)
	assert_eq(Surface.at(patch,floor_body),"grass")
	Ground.set_paths(PackedVector2Array([Vector2(12,3),Vector2(24,3)]))
	assert_eq(Surface.at(patch,floor_body),"dirt")
	Ground.set_paths(PackedVector2Array([Vector2(12,7),Vector2(24,7)]))
	assert_eq(Surface.at(patch,floor_body),"grass")
	for p in Ground.Areas.trail():
		assert_eq(Surface.at(Vector3(p.x,0,p.y)),"dirt")
	assert_eq(Surface.at(Vector3(-293,0,-26)),"pine")

func test_river_contacts_use_the_height_of_the_sole() -> void:
	var boards := Kit.body({"piece":"floor"},false)
	autofree(boards)
	for z: float in Valley.FORDS + [25.0]:
		var x := Valley.channel(z)
		var bank := x+Valley.width(z)+1
		assert_eq(Surface.at(Vector3(x,Ground.height_at(x,z),z)),"water")
		assert_eq(Surface.at(Vector3(bank,Ground.height_at(bank,z),z)),"dirt")
		assert_eq(Surface.at(Vector3(x,Valley.WATER_Y+.25,z),boards),"wood")
	assert_eq(Surface.at(Vector3(85,Valley.WATER_Y-1,70)),"grass")

func test_rock_stockpile_and_standing_stone_share_a_layer() -> void:
	var prop := StaticBody3D.new()
	autofree(prop)
	prop.collision_layer = 5
	prop.name = "StandingStone0"
	assert_eq(Surface.at(Vector3.ZERO,prop),"stone")
	prop.name = "Prop"
	for id in ["stone-03","wild-boulder-01-00"]:
		prop.set_meta("world_id",id)
		assert_eq(Surface.at(Vector3.ZERO,prop),"stone")
	prop.set_meta("world_id","stockpile-01")
	assert_eq(Surface.at(Vector3.ZERO,prop),"wood")

func test_pine_litter_shares_ground_coordinates_and_yields_to_the_path() -> void:
	var mask := Image.create(64,64,false,Image.FORMAT_R8)
	mask.set_pixel(34,30,Color.WHITE)
	var p := Vector3(25,0,-15)
	assert_eq(Surface.at(p,null,Image.new()),"grass")
	assert_eq(Surface.at(p,null,mask),"pine")
	assert_eq(Surface.at(p+Vector3.RIGHT*10,null,mask),"grass")
	Ground.set_paths(PackedVector2Array([Vector2(20,-15),Vector2(30,-15)]))
	assert_eq(Surface.at(p,null,mask),"dirt")
	assert_eq(Surface.at(Vector3(Ground.HALF_SIZE,0,0),null,mask),"grass")
