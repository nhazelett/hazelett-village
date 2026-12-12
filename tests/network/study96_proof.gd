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
	camera.position = Vector3(1.7,2.4,5.8)
	camera.look_at(Vector3(0,1.2,0))
	var supports := preload("res://world/build_supports.gd").new()
	add_child(supports)
	const rules = preload("res://world/build_rules.gd")
	for i in 3:
		var tile := {"piece":"floor","pos":[float(i-1)*2,.18,0],"yaw":0.0,"level":0}
		var wall := rules.snap(["wall","doorway","window"][i],rules.point(tile)+Vector3.FORWARD,0,tile)
		for record: Dictionary in [tile,wall]:
			record.open = false
			var body := preload("res://world/build_mesh.gd").body(record)
			add_child(body)
			body.position = rules.point(record)
			body.rotation.y = record.yaw
		wall.level = 1
		supports.update_piece(str(i),wall,null)
	supports.flush()
	for i in 6:
		await RenderingServer.frame_post_draw
	var file := OS.get_environment("HV_PORCH").path_join("study96_proof.png")
	if get_viewport().get_texture().get_image().save_png(file)==OK:
		print("CAPTURE OK")
	get_tree().quit()
