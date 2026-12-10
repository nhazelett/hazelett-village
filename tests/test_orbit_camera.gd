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

func test_reclaim_center_ray_finds_roof_from_ground_and_inside() -> void:
	var scene = preload("res://main.tscn").instantiate()
	add_child_autofree(scene)
	var world := preload("res://world/world_registry.gd").new()
	assert_true(world.load_layers())
	var stock := preload("res://world/gathering.gd").new()
	var p := Vector3(-4,.3,-8)
	var roof := {"kind":"building","piece":"roof","pos":[p.x,p.y+2.4,p.z],"yaw":0,"level":0,"open":false,
		"paid":{"wood":2,"stone":0},"builder":"nick"}
	world.apply_event(world.event_for("nick","test-roof",{"op":"add","fields":roof}))
	NetTransport.registry = world
	NetTransport.gathering = stock
	var objects = scene.get_node("World/Objects")
	objects.display(world,stock)
	scene.get_node("World").show()
	scene.get_node("HUD").show()
	var body = preload("res://world/player.tscn").instantiate()
	body.peer_id = NetTransport._local_peer
	body.stable_id = "nick"
	scene.get_node("World/Players").add_child(body)
	body.set_physics_process(false)
	var controls = scene.construction
	var b := InputEventKey.new()
	b.pressed = true
	b.physical_keycode = KEY_B
	controls.handle(b)
	assert_true(controls.palette.visible)
	body.position = p+Vector3(0,1,-3)
	body.orbit.camera.global_position = body.position+Vector3.UP*.55
	body.orbit.camera.look_at(p+Vector3.UP*2.9)
	await get_tree().physics_frame
	await get_tree().physics_frame
	controls._physics_process(STEP)
	assert_eq(controls.target,"test-roof")
	assert_true(controls.reticle.visible and controls.outline.visible)
	assert_same(controls.outline.mesh,objects.aimed_mesh("test-roof"))
	assert_string_contains(controls.aim_label.text,"Refund 2 wood")
	controls.close()
	body.position = p+Vector3.UP
	body.orbit.pitch = 1.48
	body.orbit.follow(body,STEP)
	controls._physics_process(STEP)
	assert_eq(controls.target,"test-roof","Reclaim finds the overhead piece outside build mode")
	controls._update_reclaim("test-roof",true,.4)
	controls._update_reclaim("",true,.4)
	assert_eq(controls.held_time,0.0,"Losing the exact target cancels reclamation")
	NetTransport.registry = null
	NetTransport.gathering = null

func test_fresh_world_cancel_and_guest_cannot_start() -> void:
	var scene = preload("res://main.tscn").instantiate()
	add_child_autofree(scene)
	var dialog: ConfirmationDialog = scene.get_node("%ConfirmFresh")
	scene.get_node("%FreshWorld").pressed.emit()
	assert_true(dialog.visible)
	dialog.get_cancel_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(dialog.visible)
	assert_eq(NetTransport.state,NetTransport.State.IDLE)
	NetTransport.state = NetTransport.State.CLIENT
	scene.get_node("%FreshWorld").pressed.emit()
	assert_false(dialog.visible)
	scene._host(true)
	assert_eq(NetTransport.state,NetTransport.State.CLIENT)
	assert_false(NetTransport._fresh_requested)
	NetTransport.state = NetTransport.State.IDLE

func test_decorative_ground_scatter_clears_on_build_and_returns_on_reclaim() -> void:
	var scene = preload("res://main.tscn").instantiate()
	add_child_autofree(scene)
	var registry := preload("res://world/world_registry.gd").new()
	assert_true(registry.load_layers())
	var forest = scene.get_node("World/Forest")
	var item: Dictionary = forest.scatter_cells.values()[0][0]
	var pos: Vector3 = item.pose.origin
	var part := {"kind":"building","piece":"floor","pos":[pos.x,pos.y,pos.z],"yaw":0,"level":0,"open":false,
		"paid":{"wood":2,"stone":0},"builder":"nick"}
	var objects = scene.get_node("World/Objects")
	objects.display(registry)
	var row := registry.event_for("nick","test-scatter-floor",{"op":"add","fields":part})
	registry.apply_event(row)
	objects.on_event(row)
	assert_true(item.hidden)
	row = registry.event_for("nick","test-scatter-floor",{"op":"remove"})
	registry.apply_event(row)
	objects.on_event(row)
	assert_false(item.hidden)
	registry.fixture_positions = {"board":[pos.x,pos.z]}
	forest.refresh_scatter(registry)
	assert_true(item.hidden)
