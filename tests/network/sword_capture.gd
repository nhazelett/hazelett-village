extends Node3D
## C4b check: the settler holds sword + shield and freezes on each beat of
## every sword move (two angles). Frames to HV_SWORD_SHOTS (default /tmp/sword).
const ComboPose = preload("res://world/combo_pose.gd")
const SwordPlay = preload("res://world/sword_play.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")
const Feel = preload("res://world/feel.gd")
var lens := Camera3D.new()

func _ready() -> void:
	add_child(lens)
	lens.current = true
	lens.fov = 45
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-45, 35, 0)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.55, .62, .7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = .7
	add_child(env)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor.mesh = plane
	add_child(floor)
	run.call_deferred()

func run() -> void:
	var out := OS.get_environment("HV_SWORD_SHOTS")
	if out == "":
		out = "/tmp/sword"
	DirAccess.make_dir_recursive_absolute(out)
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "P", "color": Slots.color_for(1).to_html(false), "start": Vector3(0, 0.95, 0), "yaw": 0.0})
	add_child(body)
	body.set_physics_process(false)
	for i in 4:
		await get_tree().process_frame
	var settler = body.get_node("Settler")
	var shape_name := OS.get_environment("HV_SWORD_BODY") # "default" (male) or "female": the only two fits
	if shape_name != "":
		settler.set_shape(preload("res://characters/settler_body.gd").LINEUP[shape_name])
		await get_tree().process_frame
	settler.arm(999.0)
	var rules := SwordPlay.rules()
	var names: Array = rules.lights.duplicate()
	for key in rules.slots:
		if not names.has(rules.slots[key]):
			names.append(rules.slots[key])
	var model: Node3D = settler.get_node("Model")
	if OS.get_environment("HV_SWORD_TIERS") != "":
		# One frame per sword tier (world/data/swords.json), mid-swing, same camera.
		var tiers: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/swords.json")).tiers
		var swing := SwordPlay.combo_for(names[0])
		var beat: float = 0.0
		for b in swing.beats:
			if b.hit:
				beat = float(b.at)
				break
		for row: Dictionary in tiers:
			Feel.set_value("tools", "sword", row)
			settler.arm(0.0)
			await get_tree().process_frame
			settler.arm(999.0)
			settler.combo.body_travel = false
			settler.combo.hold(swing, beat)
			for f in 3:
				await RenderingServer.frame_post_draw
			var mid := model.global_position + Vector3(0, 1.0, 0)
			lens.global_position = mid + Vector3(-3.6, 0.5, 1.2)
			lens.look_at(mid)
			for f in 2:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/tier_%03d.png" % [out, int(row.tier)])
		print("SWORD_CAPTURE done")
		get_tree().quit()
		return
	if OS.get_environment("HV_SWORD_PLAY") != "":
		# Play every move at full speed in a row (30 fps frames for a video).
		var frame := 0
		var guard = settler.physique.guard
		# Skeleton3D restores the animated pose after all modifiers finish.
		# Measure the live studio result before that restoration.
		var probe := {"depth":0.0,"samples":0}
		settler.combo.modification_processed.connect(func():
			probe.depth = maxf(probe.depth,guard.worst())
			probe.samples += 1)
		var side := OS.get_environment("HV_SWORD_ANGLE")=="side"
		var rear := OS.get_environment("HV_SWORD_ANGLE")=="rear"
		for name: String in names:
			var item := SwordPlay.combo_for(name)
			probe.depth = 0.0
			probe.samples = 0
			settler.combo.body_travel = false
			var label := Label.new()
			label.text = shape_name+"  /  "+name
			label.add_theme_font_size_override("font_size", 16)
			add_child(label)
			var moment := float(item.beats[0].at)
			for beat: Dictionary in item.beats:
				if beat.hit:
					moment = float(beat.at)
					break
			var steps := int(ceil(ComboPose.length_of(item) * 30.0)) + 8
			for f in steps:
				settler.combo.hold(item, minf(f / 30.0, ComboPose.length_of(item)))
				var at := model.global_position + Vector3.UP*.93
				lens.global_position = at + (Vector3(-4.5,.35,0) if side else Vector3(0,.35,4.5 if rear else -4.5))
				lens.look_at(at)
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/play_%04d.png" % [out, frame])
				if shape_name=="default" and not side and not rear:
					var times := [float(item.beats[0].at),moment,float(item.beats[-1].at)] if item.beats.size()>1 else [moment*.5,moment,moment+.09]
					for col in 3:
						if f==roundi(times[col]*30):
							get_viewport().get_texture().get_image().save_png("%s/phase_%02d_%d.png"%[out,names.find(name),col])
				if f==roundi(moment*30):
					get_viewport().get_texture().get_image().save_png("%s/pose_%02d.png" % [out,names.find(name)])
				frame += 1
			print("CLEARANCE ",shape_name," ",name," measured=",guard.ready and probe.samples>0," worst=",probe.depth)
			settler.combo.stop()
			label.queue_free()
		if shape_name == "default" and not side and not rear:
			body.hide()
			await _flow_reel(out, frame)
		print("SWORD_CAPTURE done")
		get_tree().quit()
		return
	var file := FileAccess.open(out + "/index.txt", FileAccess.WRITE)
	for name: String in names:
		var item := SwordPlay.combo_for(name)
		var i := 0
		for b in item.beats:
			settler.combo.body_travel = false
			settler.combo.hold(item, float(b.at))
			for f in 2:
				await RenderingServer.frame_post_draw
			var mid := model.global_position + Vector3(0, 0.9, 0)
			var views := {"a": Vector3(2.2, 0.5, -2.6), "b": Vector3(-3.2, 0.6, 0.4)}
			# Keep legacy file names for the sheet builder. A requested angle
			# must also apply to the stills, not just the moving reel.
			match OS.get_environment("HV_SWORD_ANGLE"):
				"front":
					views.a = Vector3(0, 0.15, -3.4)
				"side":
					views.a = Vector3(-3.4, 0.15, 0)
				"rear":
					views.a = Vector3(0, 0.15, 3.4)
			for v in views:
				lens.global_position = mid + views[v] + settler.global_basis * Vector3.ZERO
				lens.look_at(mid)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var path := "%s/%s_%d_%s.png" % [out, name.replace(" ", "_"), i, v]
				get_viewport().get_texture().get_image().save_png(path)
			file.store_line("%s|%d|%.2f|%s" % [name, i, float(b.at), "HIT" if b.hit else ""])
			i += 1
	file.close()
	print("SWORD_CAPTURE done")
	get_tree().quit()


# Drive the player using real input actions at the reel's fixed 30 fps.
# The training target provides no AI. Only the two success signals are staged.
class Target extends Node3D:
	var health := 100.0
	var state := "idle"


func _flow_reel(out: String, offset: int) -> void:
	var ground := StaticBody3D.new()
	var surface := CollisionShape3D.new()
	surface.shape = WorldBoundaryShape3D.new()
	ground.add_child(surface)
	add_child(ground)
	var actor = Player.instantiate()
	actor.peer_id = NetTransport._local_peer
	actor.stable_id = "flow"
	actor.position = Vector3.UP
	add_child(actor)
	actor.orbit.yaw = 0.0
	lens.make_current()
	var target := Target.new()
	add_child(target)
	target.add_to_group("critter")
	target.position = Vector3(0, 0.9, -2.65)
	actor.lock.set_target(target)
	var pad := MeshInstance3D.new()
	pad.mesh = CapsuleMesh.new()
	pad.scale = Vector3(.65, .85, .65)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color("#894a38")
	pad.material_override = cloth
	target.add_child(pad)
	var caption := Label.new()
	caption.position = Vector2(14, 10)
	caption.add_theme_color_override("font_color", Color("#172634"))
	add_child(caption)
	var previous := ""
	for f in 195:
		match f:
			0: caption.text = "Four lights   /   1x"
			6, 10, 15, 21, 142, 162: Input.action_press("gather_click")
			7, 11, 16, 22, 143, 163: Input.action_release("gather_click")
			55:
				caption.text = "Guard   /   hold and walk"
				actor.position = Vector3(0, 0.95, 0)
				actor.orbit.yaw = 0.0
				pad.hide()
			61: Input.action_press("block")
			75: Input.action_press("walk_right")
			96: Input.action_release("walk_right")
			101:
				caption.text = "Guard   /   simulated parry"
				actor._on_guard("parried")
			119:
				caption.text = "Guard   /   release"
				Input.action_release("block")
			135:
				caption.text = "Light   /   buffered Shift tap"
				actor.position = Vector3(0, 0.95, 0)
				actor.orbit.yaw = 0.0
				pad.show()
			145:
				Input.action_press("walk_left")
				Input.action_press("run")
			146: Input.action_release("run")
			151:
				Input.action_release("walk_left")
				if actor.dodging != &"":
					caption.text = "Counter   /   simulated perfect dodge"
					actor._on_guard("dodged")
		var focus: Vector3 = actor.global_position + Vector3.UP * .10
		var guarding := f >= 55 and f < 135
		var facing := Vector3(0.4, .34, -3.25).rotated(Vector3.UP, actor.rotation.y)
		lens.global_position = focus + (facing if guarding else Vector3(4.25, .65, 1.25))
		lens.look_at(focus)
		await RenderingServer.frame_post_draw
		var state := "%s %s %s" % [actor.sword.current, actor._guarding, actor.dodging]
		if previous != state:
			print("FLOW ", f, " ", state, " ", actor.position)
			previous = state
		var shot := get_viewport().get_texture().get_image()
		shot.save_png("%s/play_%04d.png" % [out, offset + f])
		var encoded := Marshalls.raw_to_base64(shot.save_jpg_to_buffer(0.82))
		for start in range(0, encoded.length(), 6000):
			print("FLOWFRAME ", f, " ", start, " ", encoded.substr(start, 6000))
