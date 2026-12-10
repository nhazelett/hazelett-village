extends Node3D
## A separate display scene. The exhibits never enter the village registry.
const Kit = preload("res://world/build_mesh.gd")
const Ground = preload("res://world/ground.gd")
const Fire = preload("res://world/campfire.tscn")
const Stock = preload("res://world/stockpile_crate.tscn")
const ROWS := [
	[["Request board","request_board"],["Log wall","wall"],["Doorway","doorway"],["Shuttered window","window"],["Stairs","stairs"]],
	[["Shingles","roof"],["Ridge cap","ridge"],["Corner pillar","pillar"],["Plank floor","floor"],["Strapped door","door"]],
	[["Split-rail fence","fence"],["Garden gate","gate"],["Log bench","bench"],["Wood crate","wood_crate"],["Stockpile","stockpile"]],
	[["Post lantern","lantern"],["Hanging lantern","hanging_lantern"],["Stone-ring campfire","campfire"],["Flat roof","flat_roof"],["Garden bed","garden_bed"]]]
const Registry = preload("res://world/world_registry.gd")
var exhibit := Registry.new()
var stage: Node3D
var camera := Camera3D.new()
var ui := CanvasLayer.new()
var title := Label.new()
var switcher := Button.new()
var cabin := false
var focus := Vector3.ZERO
var yaw := 0.0
var pitch := 0.48
var radius := 18.0
var studio_size := 11.6

func _ready() -> void:
	get_tree().auto_accept_quit = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(camera)
	add_child(ui)
	var bar := HBoxContainer.new()
	ui.add_child(bar)
	bar.position = Vector2(22, 16)
	bar.add_theme_constant_override("separation", 14)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_constant_override("outline_size", 4)
	bar.add_child(title)
	bar.add_child(switcher)
	switcher.pressed.connect(_switch)
	var back := Button.new()
	back.text = "Back to village menu"
	back.pressed.connect(_back)
	bar.add_child(back)
	var capture := OS.get_cmdline_user_args()
	cabin = "--cabin" in capture
	_rebuild()
	for arg in capture:
		if arg.begins_with("--capture="):
			_capture.call_deferred(arg.trim_prefix("--capture="))
			break

func _capture(path: String) -> void:
	ui.hide()
	# A still capture can exit while the campfire mixer holds its looping WAV.
	for player: AudioStreamPlayer3D in stage.find_children("*", "AudioStreamPlayer3D", true, false):
		player.stop()
	for i in 18:
		await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(path)
	if error != OK:
		push_error("Could not write gallery capture")
	get_tree().quit(int(error != OK))

func _back() -> void:
	get_tree().change_scene_to_file("res://main.tscn")

func _switch() -> void:
	cabin = not cabin
	_rebuild()

func _rebuild() -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	add_child(stage)
	if cabin:
		_make_cabin()
	else:
		_make_studio()
	title.text = "Cabin at dusk" if cabin else "Cabin kit"
	switcher.text = "View kit" if cabin else "View cabin at dusk"
	camera.make_current()
	_aim()

func _aim() -> void:
	camera.position = focus + Vector3(sin(yaw)*cos(pitch), sin(pitch), cos(yaw)*cos(pitch))*radius
	camera.look_at(focus)
	camera.size = studio_size

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw -= event.relative.x * 0.006
		pitch = clampf(pitch + event.relative.y * 0.004, 0.12, 1.15)
		_aim()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var factor := 0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.11
		radius = clampf(radius*factor, 3.5, 35.0)
		studio_size = clampf(studio_size*factor, 3.0, 23.0)
		_aim()

func _piece(key: String, at: Vector3, angle := 0.0, opened := false) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = Kit.standalone_mesh(key, opened)
	part.position = at
	part.rotation.y = angle
	stage.add_child(part)
	return part

func _stock(at: Vector3, angle: float) -> void:
	var pile := Stock.instantiate()
	stage.add_child(pile)
	pile.position = at
	pile.rotation.y = angle
	pile.display({"wood":9,"stone":9})
	pile.label.hide()

func _make_studio() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#b0a090")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#eee3dd")
	env.environment.ambient_light_energy = 0.42
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	stage.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-53,-29,0)
	key.light_color = Color("#fff5ea")
	key.light_energy = 0.58
	key.shadow_enabled = true
	key.shadow_opacity = 0.65
	key.directional_shadow_max_distance = 45
	stage.add_child(key)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(140,140)
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color(0.40,0.395,0.39)
	clay.roughness = 1
	plane.material = clay
	ground.mesh = plane
	ground.position.y = -0.008
	stage.add_child(ground)
	# Inspection captures use the same lighting as the full kit.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--joint="):
			_make_joint(arg.trim_prefix("--joint="))
			return
	for row in ROWS.size():
		for col in ROWS[row].size():
			var entry: Array = ROWS[row][col]
			var p := Vector3((col-(ROWS[row].size()-1)*0.5)*3.80, 0, (row-1.5)*3.90)
			var part: String = entry[1]
			match part:
				"campfire":
					var fire := Fire.instantiate()
					stage.add_child(fire)
					fire.position = p
					fire.light.omni_range = 2.5
				"stockpile": _stock(p,-0.36)
				"request_board":
					_piece(part,p,-0.15)
					_piece("bench",p+Vector3(0.65,0,0.70),-0.15)
				"hanging_lantern":
					_piece("pillar",p+Vector3(-0.10,0,-0.12)).scale.y = 0.72
					_piece(part,p+Vector3(-0.10,1.58,0))
				"roof": _piece(part,p+Vector3.UP*0.08,2.68)
				"stairs": _piece(part,p+Vector3(0.12,0,0.22),-1.76)
				"floor": _piece(part,p+Vector3.UP*.18,-.38)
				_: _piece(part,p,-.30)
			var label := Label3D.new()
			label.text = entry[0]
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.modulate = Color("#292621")
			label.outline_size = 0
			label.no_depth_test = true
			label.font_size = 35
			label.pixel_size = 0.0067
			label.position = p+Vector3(0,.14,1.62)
			if part == "stairs":
				label.position.x -= 0.48
			stage.add_child(label)
	focus = Vector3(0,0.87,-0.2)
	yaw = 0
	pitch = 0.84
	radius = 21
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	studio_size = 13.55

func _make_joint(joint: String) -> void:
	exhibit = Registry.new()
	exhibit.load_layers()
	exhibit.objects.clear()
	match joint:
		"straight":
			for x: float in [-2.0, 0.0, 2.0]:
				_built("wall", Vector3(x, 0, 0))
		"corner":
			_built("wall", Vector3(-1, 0, 0))
			_built("wall", Vector3(0, 0, -1), PI / 2)
		"doorway":
			_built("doorway", Vector3.ZERO)
		_:
			push_error("Unknown joint gallery view: %s" % joint)
			return
	var objects := preload("res://world/placed_objects.gd").new()
	stage.add_child(objects)
	objects.display(exhibit)
	focus = Vector3(-0.3, 1.14, -0.3) if joint == "corner" else Vector3(0, 1.15, 0)
	yaw = 0.76 if joint == "corner" else 0.14
	pitch = 0.18
	radius = 10
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	studio_size = 4.0 if joint == "straight" else 3.25


func _make_cabin() -> void:
	# Use the clearing's actual environment, sunlight, terrain and tree placements.
	stage.add_child(preload("res://world/clearing_light.tscn").instantiate())
	stage.add_child(Ground.new())
	stage.add_child(preload("res://world/forest.gd").new())
	var objects := preload("res://world/placed_objects.gd").new()
	stage.add_child(objects)
	exhibit = Registry.new()
	exhibit.load_layers()
	var base := Vector3(-1,Ground.height_at(-2,-6)+0.18,-6)
	for x: float in [-1.0,1.0]:
		for z: float in [-1.0,1.0]:
			_built("floor",base+Vector3(x,0,z))
			_built("roof",base+Vector3(x,2.4,z),PI/2 if x<0 else -PI/2)
		_built("wall",base+Vector3(x,0,-2),PI)
	for z: float in [-1.0,1.0]:
		_built("ridge",base+Vector3(0,3.4,z),PI/2)
		_built("wall",base+Vector3(-2,0,z),-PI/2)
		_built("window" if z>0 else "wall",base+Vector3(2,0,z),PI/2)
	_built("doorway",base+Vector3(-1,0,2))
	_built("door",base+Vector3(-1,0,2),0,true)
	_built("window",base+Vector3(1,0,2))
	_built("hanging_lantern",base+Vector3(-1,2.38,2.08))
	var seat := Vector3(-3.85,0,0.85)
	seat.y = Ground.height_at(seat.x,seat.z)
	_built("bench",seat,-.56)
	var gathering := preload("res://world/gathering.gd").new()
	gathering.stockpile.assign({"wood":9,"stone":9})
	objects.display(exhibit,gathering)
	for stock in get_tree().get_nodes_in_group("village_stockpiles"):
		stock.label.hide()
	focus = Vector3(-1, 1.55, -4.9)
	yaw = 0.19
	pitch = 0.14
	radius = 13
	camera.fov = 28
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE


func _built(piece: String, pos: Vector3, angle := 0.0, opened := false) -> void:
	var fields := {"kind":"building", "piece":piece, "pos":[pos.x,pos.y,pos.z],
		"yaw":angle, "level":0, "open":opened, "builder":"gallery",
		"paid":Registry.Build.catalog.pieces[piece].cost}
	var id := "exhibit-%d" % exhibit.objects.size()
	exhibit.apply_event(exhibit.event_for("gallery",id,{"op":"add","fields":fields}))
