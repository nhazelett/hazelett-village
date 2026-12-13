extends "res://tests/network/light_review.gd"
## Same host, AI, camera, save isolation and 2.60 m opening as the sword
## review. Real presses only. Set HV_HAMMER_COUNTER=1 for the second take.
var counter := OS.get_environment("HV_HAMMER_COUNTER") == "1"
var parried := false


func _ready() -> void:
	out = OS.get_environment("HV_HAMMER_SHOTS")
	if out.is_empty() or DirAccess.make_dir_recursive_absolute(out) != OK:
		get_tree().quit(1)
		return
	view = OS.get_environment("HV_HAMMER_VIEW")
	if view.is_empty():
		view = "side"
	_run.call_deferred()


func _set_camera(start: Vector3, target: Vector3) -> void:
	super._set_camera(start,target)
	if view == "side":
		var camera := get_viewport().get_camera_3d()
		var mid := start.lerp(target+Vector3.UP*.95,.54)+Vector3.UP*.37
		camera.fov = 39
		camera.global_position = mid+Vector3(5.15,.41,.38)
		camera.look_at(mid)


func _run() -> void:
	if not _set_up_world():
		get_tree().quit(1)
		return
	var gear: Dictionary = actor.gear.duplicate(true)
	gear.kind = "hammer"
	actor.apply_gear(gear)
	NetTransport.combat.guard_event.connect(func(event): parried = event == "parried")
	for warm in 12:
		await RenderingServer.frame_post_draw
	var creatures := NetTransport.critters
	var brain := creatures.brains[FOE]
	var enemy := creatures.views[FOE]
	var previous_hp := brain.health
	var visual = actor.get_node("Settler")
	var swing = visual.swing
	var hits := 0
	var press := FIRST
	var taps := 0
	var move := ""
	var last_hit := -100
	var ok := true
	var finish := 420
	var prior := OS.get_environment("HV_HAMMER_PRIOR") == "1"
	var goals := ["Hammer sweep","Hammer backhand","Hammer rising uppercut","Hammer hop slam"]
	if prior:
		goals = ["Hammer sweep","Hammer backhand","Hammer overhead","Hammer ground slam"]
	if counter:
		goals = ["Hammer uppercut"]
	var apex := 0.0
	for frame in 450:
		if frame == FIRST:
			encounter = true
			creatures.set_physics_process(true)
		if counter:
			if not parried and brain.attack_phase == "active" and not Input.is_action_pressed("block"):
				Input.action_press("block")
			if parried and taps == 0:
				press = frame+9
				taps = 1
			if taps == 1 and frame == press:
				taps = 2
				Input.action_release("block")
				Input.action_press("gather_click")
			elif Input.is_action_pressed("gather_click"):
				Input.action_release("gather_click")
		elif frame == press and taps < 4:
			Input.action_press("gather_click")
			taps += 1
		elif Input.is_action_pressed("gather_click") and (not prior or taps < 4 or frame > press+20):
			Input.action_release("gather_click")
		await RenderingServer.frame_post_draw
		if move != actor.sword.current:
			move = actor.sword.current
			if move != "":
				if not counter:
					press = frame+12
				print("START ",frame," ",move)
		if frame == last_hit+10 and not counter:
			var pose: Dictionary = swing.hammer.last
			print("FINISH ",frame," move=",move," yaw=",pose.yaw," chest=",pose.turn,
					" hip=",pose.hip," bend=",pose.bend," drop=",pose.drop)
		if not move.is_empty() and swing.tool and swing.active:
			var advance := float(swing.hammer.last.get("phase",0.0))
			if move == "Hammer hop slam":
				apex = maxf(apex,float(swing.hammer.last.get("flight",0.0)))
			if advance >= .91 and hits < goals.size() and move == goals[hits]:
				var overlap := _measure_mesh(enemy,swing.tool,frame,advance)
				if move == "Hammer rising uppercut" and brain.health < previous_hp:
					ok = ok and overlap > 0
		if brain.health < previous_hp:
			last_hit = frame
			var distance: Vector3 = actor.global_position-brain.position
			distance.y = 0.0
			var reacted: bool = enemy.latest_action=="Hit" and is_equal_approx(enemy.health,brain.health)
			var phase := float(swing.hammer.last.get("phase",-1.0))
			var head: Vector3 = swing.tool.to_global(Vector3.UP*1.06)
			print("CONTACT ",frame," move=",move," hp=",brain.health," reaction=",enemy.latest_action,
					" grip_m=",swing.last_error," phase=",phase," gap_m=",distance.length()," head=",head)
			ok = ok and hits < goals.size() and goals[hits] == move and reacted and absf(phase-1.0)<.001
			ok = ok and swing.last_error < .001 and distance.length() >= 2.29
			if not counter:
				ok = ok and hits < 4 and is_equal_approx(brain.health,float([118,96,64,22][hits]))
			previous_hp = brain.health
			hits += 1
			if hits == goals.size():
				finish = frame+45
		if visual._shield or (swing.active and swing.last_error > .001):
			ok = false
		if OS.get_environment("HV_HAMMER_PNG") == "1":
			if get_viewport().get_texture().get_image().save_png(out.path_join("%04d.png" % frame)) != OK:
				ok = false
				break
		if frame >= finish:
			break
	ok = ok and hits == goals.size() and (not counter or parried)
	if not counter and not prior:
		print("HOP apex_m=",apex)
		ok = ok and apex > .14 and apex < .18
	print("HAMMER_REVIEW passed=",ok," hits=",hits," parried=",parried," player_hp=", NetTransport.combat.local_vitals().health)
	encounter = false
	Input.action_release("gather_click")
	Input.action_release("block")
	actor.set_physics_process(false)
	var review_world := NetTransport._world
	NetTransport._world = null
	NetTransport.leave()
	review_world.events.close()
	actor.lock.release()
	for sound in find_children("*","AudioStreamPlayer3D",true,false):
		sound.stop()
		sound.stream = null
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(0 if ok else 1)


# Visual evidence only. Sample deformed enemy vertices against the same
# tool-local head box as the clipping suite, including the downswing before
# the radial floor hit. The server continues to use its own reach and arc.
func _measure_mesh(enemy: Node3D, tool: Node3D, frame: int, phase: float) -> int:
	var box := AABB(Vector3(-.205,.90,-.088),Vector3(.41,.271,.176))
	var nearest := INF
	var inside := 0
	for mesh: MeshInstance3D in enemy._model_mount.find_children("*","MeshInstance3D",true,false):
		if not mesh.is_visible_in_tree() or not mesh.mesh:
			continue
		var shape: Mesh = mesh.bake_mesh_from_current_skeleton_pose() if mesh.skin else mesh.mesh
		if not shape:
			continue
		var local := tool.global_transform.affine_inverse()*mesh.global_transform
		for surface in shape.get_surface_count():
			var points: PackedVector3Array = shape.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point in points:
				var v := local * point
				var gap := v.distance_to(v.clamp(box.position,box.end))
				nearest = minf(nearest,gap)
				if gap < .0001:
					inside += 1
	print("MESH ",frame," phase=",phase," nearest_m=",nearest," vertices_inside=",inside)
	return inside
