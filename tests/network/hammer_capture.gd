extends Node3D
## Hammer check (Nick, 2026-12-12): the settler swings the two-handed hammer.
## Stills of every swing at its key moments from the front-left and the side,
## to HV_HAMMER_SHOTS (default /tmp/hammer). HV_HAMMER_TIERS=1 instead shows
## every hammer tier mid-swing; HV_SWORD_BODY picks a P1 lineup body.
const SwordPlay = preload("res://world/sword_play.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")
const Feel = preload("res://world/feel.gd")
const Builds = preload("res://ui/porch/builds.gd")
var lens := Camera3D.new()

func _ready() -> void:
	add_child(lens)
	lens.current = true
	lens.fov = 50
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-48, 145, 0)
	sun.shadow_enabled = true
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.55, .62, .7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = .7
	add_child(env)
	if OS.get_environment("HV_HAMMER_VIEW") in ["front","side"]:
		env.environment.background_color = Color("cec5ac")
		sun.shadow_enabled = false
		_lineup.call_deferred()
		return
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor.mesh = plane
	add_child(floor)
	run.call_deferred()

func _shot(path: String, from: Vector3, at: Vector3) -> void:
	lens.global_position = at + from
	lens.look_at(at)
	await RenderingServer.frame_post_draw
	if get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("Could not write " + path)
		get_tree().quit(1)

func run() -> void:
	var out := OS.get_environment("HV_HAMMER_SHOTS")
	if out == "":
		out = "/tmp/hammer"
	DirAccess.make_dir_recursive_absolute(out)
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "", "color": Slots.color_for(1).to_html(false), "start": Vector3(0, 0.9, 0), "yaw": 0.0})
	body.gear.kind = "hammer"
	add_child(body)
	body.set_physics_process(false)
	for i in 4:
		await get_tree().process_frame
	var settler = body.get_node("Settler")
	var shape_name := OS.get_environment("HV_SWORD_BODY")
	if shape_name != "":
		settler.set_shape(preload("res://characters/settler_body.gd").LINEUP[shape_name])
		await get_tree().process_frame
	var at := Vector3(0, 1.45, 0)
	var swings := ["hammer_sweep", "hammer_backhand", "hammer_rise", "hammer_hop", "hammer_overhead", "hammer_slam", "hammer_uppercut", "hammer_brace"]
	if OS.get_environment("HV_HAMMER_TIERS") != "":
		var tiers: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/hammers.json")).tiers
		for tier: Dictionary in tiers:
			var spec: Dictionary = Feel.get_value("tools", "hammer")
			spec.model = tier.model
			spec.length = tier.length
			settler.swing._shown = ""
			settler.play_weapon_swing("hammer_overhead", 1.0)
			await get_tree().process_frame
			settler.swing.freeze(999.0)
			settler.swing.time = 0.42
			for i in 3:
				await get_tree().process_frame
			await _shot("%s/tier_%03d.png" % [out, int(tier.level)], Vector3(-2.6, 0.3, -2.0), at + Vector3(0, 0.3, 0))
		print("HAMMER_CAPTURE tiers done")
		get_tree().quit()
		return
	for name: String in swings:
		var spec: Dictionary = Feel.get_value("swings", name)
		var hit := float(spec.contact)
		var moments := [0.0, hit*.68, hit*.90, hit, hit+.14*(1.-hit), hit+.5*(1.-hit)]
		if name == "hammer_brace":
			moments = [0.0, .08, .9]
		var still_duration := 1.2 if name == "hammer_hop" else 1.0
		settler.play_weapon_swing(name, still_duration, 0.0)
		await get_tree().process_frame
		settler.swing.freeze(999.0)
		for index in moments.size():
			settler.swing.time = still_duration * clampf(moments[index], 0.0, 0.999)
			for i in 3:
				await get_tree().process_frame
			await _shot("%s/%s_%d_a.png" % [out, name, index], Vector3(-1.25, 0.10, -5.20), at)
			await _shot("%s/%s_%d_b.png" % [out, name, index], Vector3(-4.15, 0.14, 0.0), at)
		settler.swing.stop()
		settler.swing._freeze = 0.0
		for i in 20:
			await get_tree().process_frame
	print("HAMMER_CAPTURE done")
	get_tree().quit()


# Two rows in one orthographic view keep scale, camera and time identical.
# HV_HAMMER_VIEW=front or side, --fixed-fps 60. Each frame uses the actual
# modifier and equipment. Only the lineup's review clock is stepped here.
func _lineup() -> void:
	var side := OS.get_environment("HV_HAMMER_VIEW") == "side"
	var out := OS.get_environment("HV_HAMMER_SHOTS")
	if out.is_empty() or DirAccess.make_dir_recursive_absolute(out) != OK:
		get_tree().quit(1)
		return
	var cast := []
	var shades := ["425f78","9d4d33","447064","734664"]
	var hair := ["hair_tousled","parted","hair_tousled","parted","hair_bun","hair_ponytail","hair_wavy","hair_bun"]
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.size = 9.12
	lens.position = Vector3(0,3.77,18)
	lens.look_at(Vector3(0,3.77,0))
	for row in 2:
		var baseline := 3.95 if row == 0 else 0.0
		var strip := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(22,.07,4)
		strip.mesh = box
		strip.position.y = baseline-.035
		var ink := StandardMaterial3D.new()
		ink.albedo_color = Color("756750")
		strip.material_override = ink
		add_child(strip)
		for index in 4:
			var body = Player.instantiate()
			var shape: Dictionary = Builds.frames(row==1)[index].duplicate()
			shape.merge({"hair":hair[row*4+index],"face":index,"skin":[2,4,3,1][index],"hair_color":[1,0,2,3][index]})
			var at := Vector3((index-1.5)*3.97+(.34 if side else 0.0),baseline+.90,0)
			body.gear.kind = "hammer"
			body.configure({"slot":index+1,"peer":11+cast.size(),"display_name":"","start":at,
					"yaw":PI*.5 if side else PI,"color":shades[index],"look":shape})
			add_child(body)
			body.set_physics_process(false)
			cast.append(body.get_node("Settler"))
	for warm in 5:
		await RenderingServer.frame_post_draw
	var total := 0
	var miss := 0.0
	for move in ["Hammer sweep","Hammer backhand","Hammer rising uppercut","Hammer hop slam","Hammer overhead","Hammer ground slam","Hammer uppercut","Hammer brace"]:
		var stats := SwordPlay.stats(move)
		var duration := float(stats.get("seconds",.20))
		var hit := float(stats.hits[0]) if stats.has("hits") else .08
		var frames := roundi(duration*60) if stats.has("hits") else 54
		var stop := roundi(SwordPlay.impact_pause(move)*60) if stats.has("hits") else 0
		var beat := ceili(hit*60.0)
		print("REEL ",move," start=", total, " contact=",total+beat)
		for visual in cast:
			visual.play_weapon_swing(stats.swing,duration,1.0 if stop==0 else 0.0)
			visual.swing.freeze(100.0)
		for frame in frames+stop:
			var t := float(frame)/60.0
			if frame >= beat:
				t = maxf(hit,float(frame-stop)/60.0)
			for visual in cast:
				visual.swing.time = minf(t,duration)
			await RenderingServer.frame_post_draw
			for visual in cast:
				miss = maxf(miss,visual.swing.last_error)
				if visual._shield or not visual.swing.tool.visible:
					push_error("Unexpected equipment on frame %d" % total)
					get_tree().quit(1)
					return
			if get_viewport().get_texture().get_image().save_png(out.path_join("%04d.png"%total)) != OK:
				get_tree().quit(1)
				return
			total += 1
		for visual in cast:
			visual.swing.stop()
	print("HAMMER_LINEUP frames=",total," actors=",cast.size()," grip_m=",miss)
	get_tree().quit(0 if miss < .001 else 1)
