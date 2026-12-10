extends "res://tests/network/evening_capture.gd"
## Run with --autojoin in an isolated profile. Only starting materials are
## supplied; each new piece goes through the ordinary host build request.
var last_piece := ""
var denial := ""
var player
var passed := true

func build_part(piece: String, aim: Vector3, rotation_value: float, target := "") -> String:
	last_piece = ""
	denial = ""
	NetTransport.build("place",piece,aim,rotation_value,target)
	if last_piece == "":
		push_error("Rejected %s at %s target=%s: %s" % [piece,aim,target,denial])
		passed = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	return last_piece

func run() -> void:
	if folder.is_empty() or NetTransport.state != NetTransport.State.HOST:
		get_tree().quit(1)
		return
	add_child(lens)
	get_window().size = Vector2i(1600,900)
	var ui = $Session
	view = ui.evening_view
	player = get_tree().get_first_node_in_group("local_player")
	player.set_physics_process(false)
	NetTransport.object_event.connect(func(e):
		if e.verb=="piece_placed": last_piece=e.target)
	NetTransport.build_hint.connect(func(reason): denial=reason)
	var story = NetTransport.evening
	passed = view.markers.get_child_count()==6 and not view.markers.get_child(0).get_node("Glow").visible
	NetTransport.converse("bramble")
	NetTransport.gathering.stockpile = {"wood":120,"stone":20}
	story.apply({"verb":"tree_felled","actor":"local-1","target":"sample-wood","pos":[0,0,2],
		"details":{"sector":1,"material":"wood","amount":10}},NetTransport.registry,["local-1"],0)
	NetTransport._publish_evening()
	var base := Story.Home.point([-2,-8])+Vector3.UP*.18
	player.position = base+Vector3(2,1,-4)
	var floors := []
	var walls := []
	for z in [0,2]:
		for x in [0,2]:
			var p := base+Vector3(x,0,z)
			var floor_id := await build_part("floor",p,0)
			floors.append(floor_id)
			var edge := Vector3.FORWARD if z==0 else Vector3.BACK
			var wall_id := await build_part("doorway" if x==0 and z==0 else "window",p+edge*.9,0,floor_id)
			walls.append(wall_id)
			if x==0 and z==0:
				await build_part("door",p+edge,0,wall_id)
			var side := Vector3.LEFT if x==0 else Vector3.RIGHT
			await build_part("wall",p+side*.9,0,floor_id)
	for i in walls.size():
		if walls[i]=="":
			get_tree().quit(2)
			return
		var wall := Build.point(NetTransport.registry.objects[walls[i]])
		await build_part("flat_roof",wall+Vector3.UP*2.4,i,walls[i])
	var p0 := base+Vector3(1,0,1)
	await shot("flat-cabin",p0+Vector3(6.3,5.3,-7.5),p0+Vector3.UP*.95,45)
	passed = passed and story.data.index==2
	# Use a physics ray to verify the upper surface really is flat and walkable.
	var space = player.get_world_3d().direct_space_state
	var roof_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(base+Vector3.UP*5,base,1))
	var roof_id := preload("res://world/build_placement.gd").surface_id(roof_hit.collider) if not roof_hit.is_empty() else ""
	passed = passed and NetTransport.registry.objects.get(roof_id,{}).get("piece")=="flat_roof" and roof_hit.normal.y>.999
	var bed := Story.Home.point([-1,-14])
	player.position = bed+Vector3(0,1,-4)
	await build_part("garden_bed",bed,.16)
	var corners := [Vector2(-2,-2),Vector2(2,-2),Vector2(2,2),Vector2(-2,2)]
	for i in 4:
		var a: Vector2 = corners[i]
		var dir := a.direction_to(corners[(i+1)%4])
		for j in 2:
			var center := a+dir*(1+2*j)
			var aim := Story.Home.point([bed.x+center.x,bed.z+center.y])
			if i==3 and j==1:
				var toggle := InputEventKey.new()
				toggle.keycode = KEY_T
				toggle.pressed = true
				view.handle(toggle,player.position)
				passed = passed and view.guides.get_child_count()==0
				view.handle(toggle,player.position)
				passed = passed and view.guides.get_child_count()>0 and view.gap_ink != null
				view.queue.clear()
				view.bubble.hide()
				await shot("garden-gap",bed+Vector3(-6,6,-7),bed+Vector3.UP*.45,42)
				passed = passed and story.data.index==2 and story.data.feedback.gate and not story.data.feedback.closed
			if i>0:
				aim.x += .08
				aim.y = Build.Ground.height_at(aim.x,aim.z)
			await build_part("gate" if i==0 and j==0 else "fence",aim,atan2(-dir.y,dir.x))
	passed = passed and story.data.index==3 and view.markers.get_child(0).get_node("Glow").visible
	await shot("road-hooks",view.markers.get_child(0).global_position+Vector3(-2,1.8,-3),view.markers.get_child(0).global_position+Vector3.UP*.83,46)
	print("ROOF_GARDEN live build=",passed," stage=",story.data.index," walkable=",roof_id," captures=",checks)
	for audio in ui.find_children("*","AudioStreamPlayer3D",true,false):
		audio.stop()
	NetTransport.leave()
	ui._show_menu("")
	await get_tree().create_timer(.3).timeout
	get_tree().quit(0 if passed and checks==3 else 3)
