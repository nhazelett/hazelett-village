extends Node

var slot: int
var folder := OS.get_environment("HV_VIBE")
var seen := {}
var travel := {}
var first_bone := {}
var active := false
var players: Node
var actor

func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func mark(label: String) -> void:
	FileAccess.open(folder.path_join(label),FileAccess.WRITE).store_line("ok")

func _ready() -> void:
	slot = SessionLog.arguments.instance
	players = get_parent().get_node("World/Players")
	run.call_deferred()

func _physics_process(_delta: float) -> void:
	if not active or not is_instance_valid(actor):
		return
	var v = actor.get_node("Settler")
	var clip: String = v.animation.assigned_animation
	seen[clip] = int(seen.get(clip,0))+1
	var skel: Skeleton3D = v.mesh.get_parent()
	var rot := skel.get_bone_pose_rotation(skel.find_bone("thigh_l"))
	if not first_bone.has(clip):
		first_bone[clip]=rot
	travel[clip]=maxf(travel.get(clip,0.0),rot.angle_to(first_bone[clip]))

func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var result := img.save_jpg(folder.path_join(label+".jpg"),0.94)
	print("SCREEN ",label," ",img.get_size()," result=",result)

func run() -> void:
	while players.get_child_count()!=4:
		await ticks(1)
	await ticks(20)
	actor=players.get_node("local-2")
	active=true
	if slot==1:
		get_window().size=Vector2i(1160,710)
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		var host=players.get_node("local-1")
		host.orbit.yaw=0.10
		host.orbit.pitch=-0.24
		await ticks(35)
		var colors: Array = []
		for body in players.get_children():
			var visual=body.get_node("Settler")
			var cloth=visual.mesh.get_surface_override_material(0)
			print("BODY ",body.stable_id," pos=",body.position," tag=",body.get_node("Name").text," yaw=",body.rotation.y," tint=",cloth.albedo_color.to_html(false)," rig bones=",visual.mesh.get_parent().get_bone_count())
			colors.append(cloth.albedo_color.to_html(false))
		print("COLORS ",colors)
		await shot("campfire")
		var photo := Camera3D.new()
		add_child(photo)
		var front: Vector3 = -actor.global_basis.z
		var center: Vector3 = actor.position+Vector3.UP*0.48
		photo.global_position = center + front*2.55 + actor.global_basis.x*0.72 + Vector3.UP*0.14
		photo.look_at(center,Vector3.UP)
		photo.fov=41
		photo.make_current()
		await ticks(3)
		await shot("close-up")
		host.orbit.camera.make_current()
		photo.queue_free()
		mark("photo-done")
	while not FileAccess.file_exists(folder.path_join("photo-done")):
		await ticks(1)
	if slot==2:
		for i in 52:
			Input.action_press("walk_left")
			await ticks(1)
		Input.action_release("walk_left")
		for i in 56:
			Input.action_press("run")
			Input.action_press("walk_right")
			await ticks(1)
		Input.action_release("walk_right")
		Input.action_release("run")
		await ticks(15)
		Input.action_press("jump")
		await ticks(3)
		Input.action_release("jump")
		await ticks(75)
		mark("motion-done")
	while not FileAccess.file_exists(folder.path_join("motion-done")):
		await ticks(1)
	await ticks(15)
	print("POSES slot=",slot," observed Player 2 ",seen," thigh_angle_range_rad=",travel)
	var result=FileAccess.open(folder.path_join("poses-%d.json"%slot),FileAccess.WRITE)
	result.store_string(JSON.stringify({"seen":seen,"thigh":travel}))
	result.close()
	while not FileAccess.file_exists(folder.path_join("close-%d"%slot)):
		await ticks(1)
	get_parent()._quit()
