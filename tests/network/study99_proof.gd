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
	camera.position = Vector3(2,43,48)
	camera.look_at(Vector3(0,0,23))
	const Ground = preload("res://world/ground.gd")
	const Zones = preload("res://world/public_zones.gd")
	add_child(Ground.new())
	var yards := {"builder":[[1,9,11,19],[-3,9,3,16]]}
	Zones.paint(Ground.meadow(),{},yards)
	Ground.meadow().set_shader_parameter("unveiled",true)
	for i in 2:
		var box := BoxMesh.new()
		box.size = Vector3(6,3,6) if i==0 else Vector3(2,.6,2)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("864f32") if i==0 else Color("693e24")
		box.material = mat
		var view := MeshInstance3D.new()
		view.mesh = box
		add_child(view)
		view.position = Vector3(6,1.3,14) if i==0 else Vector3(.1,.24,12.6)
	for i in 6:
		await RenderingServer.frame_post_draw
	var file := OS.get_environment("HV_PORCH").path_join("study99_proof.png")
	if get_viewport().get_texture().get_image().save_png(file)==OK:
		print("CAPTURE OK")
	get_tree().quit()
