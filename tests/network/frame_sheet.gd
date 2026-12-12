extends RefCounted
## Produce a second sheet with the bun at a 15 m viewing distance.
## The front-door job collects this image along with the other captures.
const Study = preload("res://characters/body_study.gd")


static func capture(parent: Node, folder: String) -> bool:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(1600,780)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(view)
	var camera := Camera3D.new()
	camera.fov = 9.1
	camera.position = Vector3(0,.96,15)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("d4d1bd")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_energy = .72
	view.add_child(camera)
	var sun := DirectionalLight3D.new()
	view.add_child(sun)
	sun.rotation_degrees = Vector3(-32,35,0)
	var angles := [0,0,45,90,180]
	for i in angles.size():
		var study := Study.new()
		view.add_child(study)
		study.position.x = (i-2)*.94
		study.rotation_degrees.y = angles[i]
		study.actor.set_shape(Study.Body.LINEUP.default if i==0 else Study.Body.LINEUP.slight_feminine)
		study.show_pose(0)
		if i>0:
			_bun(study)
	for frame in 3:
		await RenderingServer.frame_post_draw
	var ok := view.get_texture().get_image().save_png(folder.path_join("frame-at-15m.png"))==OK
	view.queue_free()
	return ok


static func _bun(study: Study) -> void:
	var mesh: MeshInstance3D = study.actor.mesh
	for i in mesh.mesh.get_surface_count():
		if mesh.mesh.surface_get_material(i).resource_name=="Hair":
			var hidden := StandardMaterial3D.new()
			hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			hidden.albedo_color = Color.TRANSPARENT
			mesh.set_surface_override_material(i,hidden)
	var socket := BoneAttachment3D.new()
	socket.bone_name = "Head"
	study.sk.add_child(socket)
	for piece in preload("res://art/meshy/wear/wear.json").data.pieces:
		if piece.id!="hair_bun":
			continue
		var mount := Node3D.new()
		socket.add_child(mount)
		mount.position = Vector3(piece.offset[0],piece.offset[1],piece.offset[2])
		var r: Array = piece.rotation_degrees
		mount.rotation_degrees = Vector3(r[0],r[1],r[2])
		mount.scale *= float(piece.scale)
		mount.add_child(load(piece.file).instantiate())
