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
	var look := study.actor.shape.duplicate()
	look.merge({"hair":"hair_bun","skin":2})
	study.actor.set_shape(look)
	study.show_pose(0)


static func catalog(parent: Node, folder: String) -> bool:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(1800,360)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = .65
	camera.position = Vector3(0,1.58,6)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("d4d1bd")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_energy = .75
	view.add_child(camera)
	var sun := DirectionalLight3D.new()
	view.add_child(sun)
	sun.rotation_degrees = Vector3(-32,35,0)
	var studies := []
	for i in 6:
		var study := Study.new()
		view.add_child(study)
		study.position.x = (i-2.5)*.54
		studies.append(study)
	var wear = preload("res://characters/headwear.gd")
	var sheet := Image.create(1800,2160,false,Image.FORMAT_RGB8)
	for row in 6:
		for i in 6:
			var study: Study = studies[i]
			var look: Dictionary = Study.Body.LINEUP.values()[i].duplicate()
			look.merge({"skin":[2,3,1,6,4,2][i],"face":i,"hair_color":i,"beard_color":i,
				"hair":wear.ids("hair")[i+2],"hat":"" if row<3 else wear.ids("hat")[i+1],
				"beard":wear.ids("beard")[[1,2,3,4,0,0][i]]})
			study.actor.set_shape(look)
			study.show_pose(0)
			study.rotation_degrees.y = [0,90,150][row%3]
			var head := study.sk.find_bone("Head")
			study.position.y = 1.50-study.sk.get_bone_global_pose(head).origin.y*study.actor.physique.size
		for frame in 3:
			await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(image,Rect2i(0,0,1800,360),Vector2i(0,row*360))
	view.queue_free()
	return sheet.save_jpg(folder.path_join("catalog.jpg"),.93)==OK
