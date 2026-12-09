extends Node3D

const Registry = preload("res://world/world_registry.gd")
const Rules = preload("res://world/build_rules.gd")
const Gathering = preload("res://world/gathering.gd")
const LAYOUT := [
	["floor", -1, 0, -1, 0], ["floor", 1, 0, -1, 0], ["floor", -1, 0, 1, 0], ["floor", 1, 0, 1, 0],
	["wall", -2, 0, -1, 1], ["window", -2, 0, 1, 1], ["wall", 2, 0, -1, 1], ["window", 2, 0, 1, 1],
	["doorway", -1, 0, 2, 0], ["door", -1, 0, 2, 0], ["wall", 1, 0, 2, 0], ["wall", -1, 0, -2, 0],
	["stairs", 1, 0, -4, 2], ["pillar", 2, 0, 2, 0], ["lantern", 1, 0, 1, 0], ["fence", 3, 0, 2, 0],
	["roof", -1, 2.4, -1, 0], ["roof", -1, 2.4, 1, 2], ["ridge", -1, 3.4, 0, 0], ["roof", 1, 2.4, -1, 0]]
var view := preload("res://world/placed_objects.gd").new()

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Budget needs a rendered viewport")
		get_tree().quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	add_child(preload("res://world/ground.gd").new())
	add_child(preload("res://world/forest.gd").new())
	add_child(view)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(27, 21, 34)
	camera.look_at(Vector3(0, 1, 0))
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-55, -25, 0)
	sun.shadow_enabled = true
	run.call_deferred()

func populate(count: int) -> void:
	var world := Registry.new()
	world.load_layers()
	var width := roundi(sqrt(count / 20.0))
	for i in count:
		var cabin := floori(i / 20.0)
		var x := (cabin%width - (width - 1) / 2.0) * 8.0
		var z := (floori(float(cabin) / width) - (width - 1) / 2.0) * 8.0
		var part: Array = LAYOUT[i%20]
		var fields := {"kind":"building","piece":part[0],"pos":[x + part[1], Rules.Ground.height_at(x, z) + part[2], z + part[3]],"yaw":part[4] * PI / 2,"builder":"budget","level":0,"open":false,"paid":Rules.catalog.pieces[part[0]].cost}
		world.apply_event(world.event_for("budget","budget-%d"%i, {"op":"add","fields":fields}))
	view.display(world, Gathering.new())

func run() -> void:
	for count: int in [500, 2000]:
		populate(count)
		var placed := 0
		for child in view.get_children():
			if str(child.get_meta("world_id", "")).begins_with("budget-") and child is StaticBody3D:
				placed += 1
		if placed != count:
			push_error("Expected %d wood pieces, found %d" % [count, placed])
			get_tree().quit(1)
			return
		for i in 80:
			await RenderingServer.frame_post_draw
		var samples := []
		var start := Time.get_ticks_usec()
		for i in 300:
			await RenderingServer.frame_post_draw
			var end := Time.get_ticks_usec()
			samples.append((end - start) / 1000.0)
			start = end
		samples.sort()
		print("BUILD_BUDGET ", JSON.stringify({"pieces":count,"frames":samples.size(),"median_ms":samples[149],"p95_ms":samples[284],"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"viewport":str(get_viewport().size)}))
	get_tree().quit()
