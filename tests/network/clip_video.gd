extends Node3D
## Before/after clipping video frames: the band and the Mayor, same pose twice.
## xvfb-run godot --path game res://tests/network/clip_video.tscn -- <out_dir>
const Musician = preload("res://world/evening/musician.gd")
const Human = preload("res://characters/meshy_humanoid.gd")
const Props = preload("res://world/evening/evening_props.gd")
const FPS := 24.0
var lens := Camera3D.new()
var out := "/tmp/clip_video"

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

func shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)

func run() -> void:
	var n := 0
	for id in ["bramble", "clem"]:
		var actor := Musician.new()
		add_child(actor)
		actor.bench = Props.kit(self, "bench", Vector3.ZERO)
		actor.setup(id)
		actor.playing = true
		actor.set_process(false)
		actor.model.set_process(false)
		var target := actor.to_global(Vector3(0, .95, .1))
		lens.global_position = target + Vector3(1.0, .35, 1.6)
		lens.look_at(target)
		for i in int(FPS * 2.5):
			for guarded in [false, true]:
				actor.model.keep_clear = guarded
				actor.set_pose(i / FPS)
				await shot("%s/%s_%04d.png" % [out, "after" if guarded else "before", n])
			n += 1
		actor.bench.queue_free()
		actor.queue_free()
		await get_tree().process_frame
	var mayor := Human.new()
	add_child(mayor)
	mayor.setup("res://art/meshy/characters/mayor.glb", 1.8)
	mayor.set_process(false)
	lens.global_position = Vector3(1.2, 1.25, 2.0)
	lens.look_at(Vector3(0, 1.05, 0))
	for clip in ["Laugh", "Think", "Talk", "Proud"]:
		if not mayor.animation.has_animation(clip):
			continue
		var length := minf(mayor.animation.get_animation(clip).length, 3.0)
		for i in int(length * FPS):
			for guarded in [false, true]:
				mayor.keep_clear = guarded
				mayor.animation.play(clip)
				mayor.animation.seek(i / FPS, true)
				mayor.curl_hands()
				mayor.add_life(i / FPS)
				mayor.keep_arms_clear()
				mayor.pose_sampled.emit()
				await shot("%s/%s_%04d.png" % [out, "after" if guarded else "before", n])
			n += 1
	get_tree().quit()
