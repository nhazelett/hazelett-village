extends Node3D
## A20: straight-on, unshaded, orthographic render of each head in its rest
## pose (the framing in art/faces/<who>/face.json), magenta background. These
## are the pictures the painted expressions are made from.
## HV_FACE_SHOT=<expression> overlays one expression to check it lines up.
const Model = preload("res://art/meshy/meshy_model.gd")
var out := OS.get_environment("HV_EVENING_CAPTURES")
const WHO := {"mayor":[1.8,1.625],"bramble":[1.75,1.515],"clem":[1.75,1.51]}
const SIZE := 0.26
func _ready() -> void:
	run.call_deferred()
func run() -> void:
	get_window().size = Vector2i(1024,1024)
	get_viewport().debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(1,0,1); add_child(env)
	var cam := Camera3D.new(); add_child(cam); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.make_current()
	for who: String in WHO:
		var pivot := Model.fit(load("res://art/meshy/characters/%s.glb" % who), WHO[who][0])
		add_child(pivot)
		var sk := pivot.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
		sk.reset_bone_poses()
		var shot := OS.get_environment("HV_FACE_SHOT")
		if not shot.is_empty():
			var face = preload("res://characters/face_paint.gd").attach(pivot, pivot, "res://art/meshy/characters/%s.glb" % who)
			if face:
				face.set_process(false)
				face.material.set_shader_parameter("mood_tex", face.textures.get(StringName(shot)))
				face.material.set_shader_parameter("mood", 1.0)
		cam.size = SIZE
		cam.position = Vector3(0, WHO[who][1], 3)
		cam.look_at(cam.position + Vector3.FORWARD)
		for i in 8:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("face-%s.png" % who))
		pivot.queue_free()
		await get_tree().process_frame
	get_tree().quit()
