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
	camera.position = Vector3(1,2,5)
	camera.look_at(Vector3.UP)
	for on in [false,true]:
		var marker := preload("res://world/waystones.gd").marker(on)
		add_child(marker)
		marker.position.x = 1.2 if on else -1.2
	for i in 6:
		await RenderingServer.frame_post_draw
	var file := OS.get_environment("HV_PORCH").path_join("w3_proof.png")
	if get_viewport().get_texture().get_image().save_png(file)==OK:
		print("CAPTURE OK")
	get_tree().quit()
