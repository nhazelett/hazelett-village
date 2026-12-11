extends Node
## v0.5.6 lantern posts, sacks and enemy variants:
## HV_EVENING_CAPTURES=<dir> xvfb-run godot --path game res://tests/network/lantern_capture.tscn
const SkyCycle = preload("res://world/sky/sky_driver.gd")
const Kit = preload("res://world/build_mesh.gd")
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Crate = preload("res://world/stockpile_crate.tscn")
var out := OS.get_environment("HV_EVENING_CAPTURES")
var lens := Camera3D.new()
var driver := SkyCycle.new()
var clock := 0.0

func _ready() -> void:
	run.call_deferred()

func shot(id: String, look: Dictionary, eye: Vector3, target: Vector3, fov := 60.0) -> void:
	lens.position = eye
	lens.look_at(target)
	lens.fov = fov
	lens.make_current()
	driver.current = {}
	for i in 6:
		clock += .3
		driver.apply(look,-1,clock)
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(id+".png"))

func run() -> void:
	get_window().size = Vector2i(1600,900)
	var village: Node = load("res://main.tscn").instantiate()
	village.get_node("Menu").hide()
	add_child(village)
	var world: Node3D = village.get_node("World")
	world.show()
	world.add_child(lens)
	add_child(driver)
	driver.setup(world.get_node("Lighting/Environment").environment,world.get_node("Lighting/LastLight"))
	var fire: Node3D = load("res://world/campfire.tscn").instantiate()
	fire.name = "hearth-01"
	world.add_child(fire)
	fire.add_to_group("hearth_director")
	world.add_to_group("hearth_director")
	# A player-built lantern and the stockpile with its sacks, off to one side.
	var spot := Vector3(16, 0, 6)
	spot.y = preload("res://world/ground.gd").height_at(spot.x, spot.z)
	var pile: Node3D = Crate.instantiate()
	pile.position = spot
	world.add_child(pile)
	pile.display({"wood": 6, "stone": 4})
	var post := Kit.body({"piece": "lantern", "open": false, "pos": [0, 0, 0], "yaw": 0.0})
	post.position = spot + Vector3(1.6, 0, -.4)
	post.rotation.y = PI
	world.add_child(post)
	# Enemy looks: the original and its variant, side by side.
	var row := [["mossback", 1.3], ["mossback_bare", 1.3], ["thornling", .6], ["thornling_dry", .6]]
	for i in row.size():
		var critter := Meshy.fit(load("res://art/meshy/creatures/%s.glb" % row[i][0]), row[i][1])
		critter.position = Vector3(-20 + i * 1.7, 0, -14)
		critter.position.y = preload("res://world/ground.gd").height_at(critter.position.x, critter.position.z)
		critter.rotation.y = .5
		world.add_child(critter)
	await get_tree().create_timer(2.0).timeout
	for level in [7, 11]:
		fire.set_hearth_level(level)
		await get_tree().create_timer(2.0).timeout
		await shot("posts-%02d-dusk" % level,SkyCycle.dusk_look(),Vector3(-6.5,4.2,8.5),Vector3(0,.4,-.5),60)
		await shot("posts-%02d-night" % level,SkyCycle.night_look(0),Vector3(6.8,4.6,-1.2),Vector3(0,.5,.4),62)
	await shot("built-lantern-day",SkyCycle.dusk_look(),spot + Vector3(-1.5,1.7,4.2),spot + Vector3(.6,1.0,0),55)
	await shot("built-lantern-night",SkyCycle.night_look(0),spot + Vector3(-1.5,1.7,4.2),spot + Vector3(.6,1.0,0),55)
	await shot("variants",SkyCycle.dusk_look(),Vector3(-17.5,1.6,-10.5),Vector3(-17.5,.5,-14),55)
	print("LANTERN_CAPTURE done")
	get_tree().quit()
