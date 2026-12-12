extends Node3D
func _ready() -> void:
	run.call_deferred()

func run() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(1,5,7)
	camera.look_at(Vector3.ZERO)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-50,25,0)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(50,50)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("758454")
	plane.material = mat
	floor_mesh.mesh = plane
	add_child(floor_mesh)
	var view := preload("res://world/farm_view.gd").new()
	add_child(view)
	var i := 0
	for crop: String in ["","cabbage","potatoes","carrots"]:
		var pos := Vector3((i-1.5)*2.25,0,0)
		var bed := preload("res://art/meshy/meshy_model.gd").fit_width(preload("res://art/meshy/props/garden_bed.glb"),2)
		add_child(bed)
		bed.position = pos
		if crop!="":
			view._show(crop,pos,crop)
		i += 1
	for frame in 6:
		await RenderingServer.frame_post_draw
	var file := OS.get_environment("HV_PORCH").path_join("f1_proof.png")
	if get_viewport().get_texture().get_image().save_png(file)==OK:
		print("CAPTURE OK")
	for child in get_children():
		if child != camera and child != sun:
			child.queue_free()
	await get_tree().process_frame
	var ground := preload("res://world/ground.gd").new()
	add_child(ground)
	var route := PackedVector2Array()
	var story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/chains/bramble.json"))
	for pair: Array in story.track:
		route.append(Vector2(pair[0],pair[1]))
	preload("res://world/ground.gd").set_paths(route)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 148
	camera.position = Vector3(0,160,-6)
	camera.look_at(Vector3(0,0,-6),Vector3.FORWARD)
	var wild := preload("res://world/farm_view.gd").new()
	add_child(wild)
	for key in wild.bushes:
		var pos: Vector3 = wild.bushes[key]
		wild._show(key,pos,"")
		mark(pos,1.75,Color("ffe088"))
	mark(Vector3.ZERO,32.,Color("fef6d9"))
	for ring: Dictionary in preload("res://world/ground.gd").plot_catalog.bounds:
		for j in int(ring.count):
			var at := (Vector2.RIGHT.rotated(TAU*j/float(ring.count))*float(ring.radius)).round()
			mark(Vector3(at.x,0,at.y),float(ring.side)*.5,Color("90d4ff"),4)
	for frame in 5:
		await RenderingServer.frame_post_draw
	var overview := OS.get_environment("HV_PORCH").path_join("meadow-yellow-bushes-white-hearth-blue-plots.png")
	get_tree().quit(0 if get_viewport().get_texture().get_image().save_png(overview)==OK else 1)

func mark(at: Vector3, radius: float, tint: Color, steps := 48) -> void:
	var mesh := ImmediateMesh.new()
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.albedo_color = tint
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,ink)
	for i in steps+1:
		var dir := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/steps + (PI/4 if steps==4 else 0.))
		for edge in [radius-.23,radius+.23]:
			mesh.surface_add_vertex(at+Vector3.UP*12+dir*edge*(sqrt(2.) if steps==4 else 1.))
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	add_child(node)
