extends Node3D
## Close-up frames of the band and the Mayor for clipping checks.
## xvfb-run godot --path game res://tests/network/clip_probe.tscn -- <out_dir>
const Musician = preload("res://world/evening/musician.gd")
const Human = preload("res://characters/meshy_humanoid.gd")
const Props = preload("res://world/evening/evening_props.gd")
var lens := Camera3D.new()
var out := "/tmp/clip_probe"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	add_child(lens)
	lens.current = true
	lens.fov = 40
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
	run.call_deferred()

func snap(name: String, target: Vector3, offsets: Array) -> void:
	for i in offsets.size():
		lens.global_position = target + offsets[i]
		lens.look_at(target)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [out, name, i])

func run() -> void:
	var views := [Vector3(0, .25, 1.9), Vector3(1.4, .35, 1.2), Vector3(-1.4, .35, 1.2), Vector3(.9, 1.2, 1.0)]
	for id in ["bramble", "clem"]:
		var actor := Musician.new()
		add_child(actor)
		actor.bench = Props.kit(self, "bench", Vector3.ZERO)
		actor.setup(id)
		actor.playing = true
		for t in [0.0, 0.23]:
			actor.set_pose(t)
			await snap("%s_%s" % [id, str(t)], actor.to_global(Vector3(0, .95, .1)), views)
		actor.bench.queue_free()
		actor.queue_free()
		await get_tree().process_frame
	if OS.get_environment("HV_BAND_ONLY") != "":
		get_tree().quit()
		return
	var mayor := Human.new()
	add_child(mayor)
	mayor.setup("res://art/meshy/characters/mayor.glb", 1.8)
	for clip in ["Idle", "Talk", "Wave", "Laugh", "Shrug", "Point", "Think", "Proud"]:
		if not mayor.animation.has_animation(clip):
			continue
		var length := mayor.animation.get_animation(clip).length
		for f in [.3, .6]:
			for guarded in [false, true]:
				mayor.animation.play(clip)
				mayor.animation.seek(length * f, true)
				if guarded:
					mayor.keep_arms_clear()
				mayor.pose_sampled.emit()
				await snap("mayor_%s_%d_%s" % [clip, int(f * 10), "after" if guarded else "before"], Vector3(0, 1.1, 0), [Vector3(0, .1, 2.2), Vector3(1.8, .2, 1.0)])
	get_tree().quit()
