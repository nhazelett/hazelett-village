extends GutTest
const Grass = preload("res://world/short_grass.gd")
const Ground = preload("res://world/ground.gd")
const Registry = preload("res://world/world_registry.gd")
var previous: PackedVector2Array

func before_each() -> void:
	previous = Ground.wagon_path.duplicate()

func after_each() -> void:
	Ground.set_paths(previous)

func test_grass_is_short_stable_and_follows_the_terrain() -> void:
	var grass := Grass.new()
	add_child_autofree(grass)
	var peak := grass.mesh.get_aabb().end.y
	var eye := Vector3(-183,12,47)
	grass.follow(eye,null)
	var cell := grass.center
	var poses: Array[Transform3D] = []
	var batch: MultiMesh = grass.batches[cell].multimesh
	assert_gt(batch.instance_count,100)
	var max_error := 0.0
	var tallest := 0.0
	for i in batch.instance_count:
		var t := batch.get_instance_transform(i)
		poses.append(t)
		tallest = maxf(tallest,t.basis.y.y*peak)
		max_error = maxf(max_error,absf(t.origin.y-Ground.height_at(t.origin.x,t.origin.z)))
	assert_lt(max_error,.001)
	assert_between(tallest,.10,.18)
	grass.follow(Vector3(319,0,-319),null)
	assert_false(grass.batches.has(cell))
	assert_eq(grass.batches.size(),9)
	grass.follow(eye,null)
	assert_eq(grass.batches.size(),25)
	var again: MultiMesh = grass.batches[cell].multimesh
	assert_eq(again.instance_count,poses.size())
	assert_eq(again.get_instance_transform(13),poses[13])

func test_road_edits_and_clearance_reach_the_blades() -> void:
	var grass := Grass.new()
	add_child_autofree(grass)
	var world := Registry.new()
	var eye := Vector3(19,1,3)
	Ground.set_paths(PackedVector2Array())
	grass.follow(eye,world)
	var old: MultiMesh = grass.batches[grass.center].multimesh
	Ground.set_paths(PackedVector2Array([Vector2(12,3),Vector2(40,3)]))
	grass.follow(eye,world)
	var after: MultiMesh = grass.batches[grass.center].multimesh
	assert_lt(after.instance_count,old.instance_count)
	var nearest := INF
	for i in after.instance_count:
		nearest = minf(nearest,absf(after.get_instance_transform(i).origin.z-3.0))
	assert_gte(nearest,1.25)
	world.fixture_positions = {"board":[19,6]}
	grass.invalidate(Vector3(19,0,6))
	grass.follow(eye,world)
	var blocked: MultiMesh = grass.batches[grass.center].multimesh
	assert_lt(blocked.instance_count,after.instance_count)
	world.fixture_positions.clear()
	grass.invalidate(Vector3(19,0,6))
	grass.follow(eye,world)
	assert_eq(grass.batches[grass.center].multimesh.instance_count,after.instance_count)

func test_no_blades_on_the_hearth_trail_or_channel() -> void:
	var grass := Grass.new()
	add_child_autofree(grass)
	assert_false(grass._keep(Vector2(6,0),null))
	for p in Ground.Areas.trail():
		assert_false(grass._keep(p,null))
	for z: float in Ground.Valley.FORDS:
		assert_false(grass._keep(Vector2(Ground.Valley.channel(z),z),null))
	assert_true(grass._keep(Vector2(112,10),null))
