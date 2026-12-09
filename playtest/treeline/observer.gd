extends Node

const Ground = preload("res://world/ground.gd")
var folder := OS.get_environment("HV_CAPTURE")
var label := OS.get_environment("HV_LABEL")

func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	get_parent().get_node("%Host").pressed.emit()
	await ticks(30)
	var player = get_tree().get_first_node_in_group("local_player")
	var forest := get_parent().get_node("World/Forest")
	var tree_base := Vector3.ZERO
	var closest := INF
	for batch in forest.get_children():
		if not batch is MultiMeshInstance3D or batch.multimesh.instance_count != 72:
			continue
		for i in batch.multimesh.instance_count:
			var pos: Vector3 = batch.multimesh.get_instance_transform(i).origin
			var d := Vector2(pos.x,pos.z).distance_to(Vector2(0,-22))
			if d < closest:
				closest = d
				tree_base = pos
	print("BUILD ", SessionLog.build_label, " GPU ", RenderingServer.get_video_adapter_name(), " TREE ",tree_base)
	var x := tree_base.x + 1.0
	var z := tree_base.z - 4.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.position = Vector3(x,Ground.height_at(x,z)+0.93,z)
	player.orbit.yaw = PI
	player.orbit.pitch = -0.13
	await ticks(150)
	var trace := FileAccess.open(folder.path_join(label+".csv"),FileAccess.WRITE)
	trace.store_line("tick,x,y,z,orbit_m")
	var min_d := INF
	var best_tick := 0
	var capture_tick := int(OS.get_environment("HV_SHOT_TICK"))
	for i in 125:
		player.orbit.yaw = PI
		player.orbit.pitch = -0.13
		Input.action_press("run")
		Input.action_press("walk_forward")
		await ticks(1)
		var distance: float = player.orbit.global_position.distance_to(player.orbit.camera.global_position)
		trace.store_line("%d,%.4f,%.4f,%.4f,%.4f" % [i,player.position.x,player.position.y,player.position.z,distance])
		if distance < min_d:
			min_d = distance
			best_tick = i
		if i == capture_tick:
			await RenderingServer.frame_post_draw
			var result := get_viewport().get_texture().get_image().save_jpg(folder.path_join(label+".jpg"),0.93)
			print("SHOT tick=",i," pos=",player.position," camera_m=",player.orbit.camera.global_position.distance_to(player.orbit.global_position)," write=",result)
	Input.action_release("walk_forward")
	Input.action_release("run")
	trace.close()
	print("TREELINE COMPLETE min=",min_d," min_tick=",best_tick," end=",player.position)
	if label == "after":
		await obstacles(player, forest)
	get_parent()._quit()

func obstacles(player, forest: Node) -> void:
	var boulder: StaticBody3D
	for obj in forest.get_children():
		if obj is StaticBody3D and str(obj.name).begins_with("Boulder") and (boulder == null or obj.basis.get_scale().y > boulder.basis.get_scale().y):
			boulder = obj
	var p := boulder.global_position
	player.orbit.yaw = 0.0
	player.orbit.pitch = 0.27
	player.position = Vector3(p.x, Ground.height_at(p.x, p.z-8) + 0.93, p.z-8)
	await ticks(90)
	var widest := 0.0
	var nearest := 100.0
	var step_max := 0.0
	var prev: float = player.orbit.camera.position.length()
	var overlaps := 0
	var shape := SphereShape3D.new()
	shape.radius = 0.08
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 4
	var terrain_min := 100.0
	for action: String in ["walk_back","walk_forward"]:
		for i in 68:
			Input.action_press(action)
			Input.action_press("run")
			await ticks(1)
			var camera: Camera3D = player.orbit.camera
			var d := camera.position.length()
			nearest = minf(nearest,d)
			step_max = maxf(step_max, absf(d - prev))
			prev = d
			q.transform = Transform3D(Basis.IDENTITY,camera.global_position)
			if not player.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
				overlaps += 1
		Input.action_release(action)
	Input.action_release("run")
	await ticks(120)
	widest = player.orbit.camera.position.length()
	print("BOULDER center=",p," min_m=",nearest," recovered_m=",widest," max_step_m=",step_max," solid_overlaps=",overlaps)
	player.position = Vector3(0,Ground.height_at(0,10)+0.93,10)
	player.orbit.yaw = 0.0
	player.orbit.pitch = -0.13
	await ticks(120)
	for i in 90:
		player.orbit.pitch = lerpf(-0.13,0.54,minf(1.0,i/45.0))
		await ticks(1)
		var eye: Vector3 = player.orbit.camera.global_position
		terrain_min = minf(terrain_min,eye.y-Ground.height_at(eye.x,eye.z))
	print("GROUND shortest_height_m=",terrain_min," camera_m=",player.orbit.camera.position.length())
	if nearest < 1.149 or nearest > 3.5 or widest < 5.0 or step_max > 0.35 or overlaps != 0 or terrain_min < 0.07:
		push_error("Solid camera clearance / easing check failed")

