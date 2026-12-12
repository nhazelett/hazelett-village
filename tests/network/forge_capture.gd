extends Node3D
## Smithing preview: swords cut into parts and mixed (sword_forge.gd).
## godot --path game res://tests/network/forge_capture.tscn  (HV_FORGE_SHOTS=<dir>)
const Forge = preload("res://world/sword_forge.gd")
const Visual = preload("res://world/settler_visual.gd")
const COMBOS := [
	{"blade": 150, "guard": 45, "grip": 10, "pommel": 75},
	{"blade": 35, "guard": 75, "grip": 1, "pommel": 50},
	{"blade": 100, "guard": 20, "grip": 25, "pommel": 35},
	{"blade": 45, "guard": 35, "grip": 50, "pommel": 5},
	{"blade": 25, "guard": 50, "grip": 150, "pommel": 20},
	{"blade": 75, "guard": 10, "grip": 45, "pommel": 150},
	{"blade": 1, "guard": 45, "grip": 100, "pommel": 75},
	{"blade": 50, "guard": 150, "grip": 35, "pommel": 25},
]
var lens := Camera3D.new()

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#2b2a33")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.8, .8, .85)
	env.environment.ambient_light_energy = .7
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_energy = 1.3
	add_child(sun)
	add_child(lens)
	run.call_deferred()

func label(text: String, at: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = .0032
	l.font_size = 40
	l.modulate = Color("#f0d8a0")
	l.position = at
	add_child(l)

func snap(out: String, id: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(id + ".png"))

func run() -> void:
	get_window().size = Vector2i(1600, 900)
	var out := OS.get_environment("HV_FORGE_SHOTS")
	if out == "":
		out = "/tmp/forge_shots"
	DirAccess.make_dir_recursive_absolute(out)
	# 1. Three swords taken apart (parts spread out along the blade).
	var x := -2.4
	for tier: int in [1, 45, 150]:
		var whole := Forge.forge({"blade": tier, "guard": tier, "grip": tier, "pommel": tier})
		whole.rotation.z = PI # tip up
		whole.position = Vector3(x, .9, 0)
		add_child(whole)
		var apart := Forge.forge({"blade": tier, "guard": tier, "grip": tier, "pommel": tier})
		apart.rotation.z = PI
		apart.position = Vector3(x + .7, .9, 0)
		var gap := 0.0
		for part: String in Forge.PARTS:
			apart.get_node(part.capitalize()).position.y += gap
			gap += .12
		add_child(apart)
		label("Level %d: whole / taken apart" % tier, Vector3(x + .35, -.35, 0))
		x += 2.0
	lens.fov = 50
	lens.position = Vector3(-.4, .55, 4.2)
	lens.look_at(Vector3(-.4, .55, 0))
	await snap(out, "apart")
	for c in get_children():
		if c is MeshInstance3D or c is Label3D or (c is Node3D and c.has_meta("length")):
			c.queue_free()
	await get_tree().process_frame
	# 2. Mixed swords, tip up, recipe under each.
	x = -3.15
	for pick: Dictionary in COMBOS:
		var sword := Forge.forge(pick)
		sword.rotation.z = PI
		sword.position = Vector3(x, .75, 0)
		add_child(sword)
		label("B%d G%d\nH%d P%d" % [pick.blade, pick.guard, pick.grip, pick.pommel], Vector3(x, -.55, 0))
		x += .9
	lens.position = Vector3(0, .45, 4.4)
	lens.look_at(Vector3(0, .45, 0))
	await snap(out, "combos")
	# 3. Hold check: the spec tool_mesh needs puts the hand on the grip.
	var held := Forge.forge(COMBOS[0])
	var spec := Forge.hold_spec(held)
	spec.node = held
	var holder := Visual.tool_mesh(spec)
	print("FORGE_HOLD length=%.2f grip=%.2f" % [spec.length, spec.grip])
	holder.free()
	print("FORGE_CAPTURE done")
	get_tree().quit()
