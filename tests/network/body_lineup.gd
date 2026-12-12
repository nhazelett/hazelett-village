extends SceneTree
const Study = preload("res://characters/body_study.gd")
func _initialize():
	call_deferred("go")
func go():
	var world=Node3D.new()
	root.add_child(world)
	var camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=13.2
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.position=Vector3(0,1.05,8)
	world.add_child(camera)
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("d4d1bd")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("fffbf6")
	env.ambient_light_energy=.72
	camera.environment=env
	var light=DirectionalLight3D.new()
	world.add_child(light)
	light.rotation_degrees=Vector3(-32,35,0)
	light.light_energy=1.15
	var actors=[]
	for id in Study.Body.LINEUP:
		var a=Study.new()
		world.add_child(a)
		a.position.x=(actors.size()-2.5)*2.1
		a.actor.set_shape(Study.Body.LINEUP[id])
		actors.append(a)
	for k in 7:
		for a in actors:
			a.show_pose(k)
			print(k," ",a.actor.physique.guard.worst()," ",a.actor.shape)
		for angle in [0,90,180]:
			for a in actors:
				a.rotation_degrees.y=angle
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://%d-%d.png"%[k,angle])
	quit()
