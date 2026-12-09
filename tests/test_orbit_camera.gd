extends GutTest

const Orbit = preload("res://world/orbit_camera.gd")
const STEP := 1.0 / 60.0


func test_camera_follows_through_trunks_and_eases_at_solids() -> void:
	var body := CharacterBody3D.new()
	add_child_autofree(body)
	var orbit := Orbit.new()
	body.add_child(orbit)
	orbit.setup(body)
	orbit.yaw = 0.0
	orbit.pitch = 0.0

	# The same wall can represent a trunk (body collision only) or a solid.
	var wall := StaticBody3D.new()
	wall.position = Vector3(0, 1, 0)
	wall.collision_layer = 1
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 7, 0.5)
	collider.shape = box
	wall.add_child(collider)
	add_child_autofree(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	body.position = Vector3(0, 1, -2)
	orbit.follow(body, STEP)
	assert_almost_eq(orbit.camera.position.length(), Orbit.LENGTH, 0.001, "Trunks leave the full orbit available")

	wall.collision_layer |= Orbit.CAMERA_BLOCKERS
	await get_tree().physics_frame
	await get_tree().physics_frame
	var shortest := Orbit.LENGTH
	var largest_step := 0.0
	var last_distance := Orbit.LENGTH
	var closest_z := -INF
	# Back toward the solid at running speed, including the minimum-distance arc.
	for tick in 68:
		body.position.z = -8.0 + tick * 6.6 * STEP
		orbit.follow(body, STEP)
		var distance := orbit.camera.position.length()
		shortest = minf(shortest, distance)
		largest_step = maxf(largest_step, absf(distance - last_distance))
		closest_z = maxf(closest_z, orbit.camera.global_position.z)
		last_distance = distance
	assert_almost_eq(shortest, Orbit.MIN_DISTANCE, 0.01, "Close cover preserves the minimum distance")
	assert_lt(largest_step, 0.18, "The camera retracts by small steps during a run")
	assert_lt(closest_z, -0.25, "The camera stays on the player's side of the wall")

	body.position.z = -12
	orbit.follow(body, STEP)
	var first_clear := orbit.camera.position.length()
	assert_lt(first_clear, Orbit.LENGTH - 0.1, "Clearing the wall does not jump to full extension")
	for tick in 120:
		orbit.follow(body, STEP)
	assert_almost_eq(orbit.camera.position.length(), Orbit.LENGTH, 0.01)


func test_actual_clearing_uses_the_camera_blocker_layer_selectively() -> void:
	var village = load("res://main.tscn").instantiate()
	add_child_autofree(village)
	var floor_body: StaticBody3D = village.get_node("World/Floor")
	var view = village.get_node("World/Objects")
	var registry = preload("res://world/world_registry.gd").new()
	assert_true(registry.load_layers())
	view.display(registry)
	var trunk: StaticBody3D = view.get_node("pine-001")
	var rock: StaticBody3D = view.get_node("stone-01")
	var fire: StaticBody3D = view.get_node("hearth-01/Logs")
	assert_ne(floor_body.collision_layer & Orbit.CAMERA_BLOCKERS, 0)
	assert_ne(rock.collision_layer & Orbit.CAMERA_BLOCKERS, 0)
	assert_eq(trunk.collision_layer & Orbit.CAMERA_BLOCKERS, 0)
	assert_ne(trunk.collision_layer & 1, 0, "Player bodies still collide with trunks")
	assert_eq(fire.collision_layer & Orbit.CAMERA_BLOCKERS, 0)
