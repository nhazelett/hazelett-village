extends Node3D
## Run in graphical Godot with tests mounted under res://tests.
const View = preload("res://world/critter_view.gd")
const Roster = preload("res://art/whisperwood/roster.gd")

func _ready() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(1.55,1.2,2.45)
	camera.look_at(Vector3(0,.58,0))
	camera.fov = 40
	camera.add_to_group("local_player")
	var light := DirectionalLight3D.new()
	add_child(light)
	light.rotation_degrees = Vector3(-40,30,0)
	for key: String in Roster.NAMES:
		var view := View.new()
		view.critter_id = "test-ww-"+key+"-check"
		view.configure("thornling")
		add_child(view)
		view.health = 35
		view.state = "chase"
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var row: Array = Roster.MOTION[key]
		if not view.visible or not view._animation or view._animation.assigned_animation != StringName(row[0]) or not view._animation.has_animation(row[0]) or not view._animation.has_animation(row[1]) or not view._animation.has_animation("Idle"):
			push_error("Missing clips for "+key)
			get_tree().quit(1)
			return
		if key == "Rattlewing" and view._flight_bone < 0:
			push_error("Missing Flight bone")
			get_tree().quit(1)
			return
		get_viewport().get_texture().get_image().save_png("user://"+key+".png")
		view.state = "attack"
		view._play_strike("Attack")
		await RenderingServer.frame_post_draw
		if view._animation.assigned_animation != StringName(row[1]):
			push_error("Missing gesture for "+key)
			get_tree().quit(1)
			return
		print("PASS ",key," ",row[0]," / ",row[1])
		view.queue_free()
		await get_tree().process_frame
	get_tree().quit()
