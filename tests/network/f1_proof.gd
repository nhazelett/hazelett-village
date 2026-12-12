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
	get_tree().quit()
