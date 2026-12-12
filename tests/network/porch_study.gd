extends Node
## Standalone preview export only. Uses the real title scene and real editor,
## under its own application name. Never creates a world or joins a session.
var session
var book
var bench := OS.get_environment("HV_PORCH_BENCH")=="1"

func _ready() -> void:
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func run() -> void:
	session = load("res://main.tscn").instantiate()
	add_child(session)
	get_window().title = "Make your settler  •  Porch preview"
	book = session.panels
	# Stay on the player card. The preview has its own device preferences.
	book.closed.connect(finish)
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280,720)
	get_window().move_to_center()
	book.open_card(Preferences.requested_color if Preferences.requested_color>0 else 3)
	if not bench:
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	book.name_field.text = "Rowan"
	book.name_field.release_focus()
	var outfit: Dictionary = preload("res://characters/settler_body.gd").LINEUP.slight_feminine.duplicate()
	outfit.merge({"height":174,"hair":"hair_ponytail","face":3,"brows":5,"skin":3,"hair_color":2})
	book.creator.begin(outfit,3)
	for size in [Vector2i(1280,720), Vector2i(1920,1080)]:
		get_window().size=size
		await frames(12)
		var at := OS.get_environment("HV_PORCH")
		if not at.is_empty():
			get_viewport().get_texture().get_image().save_png(at.path_join("windows-%d.png"%size.y))
		await sample(size,true)
		await sample(size,false)
	finish()

func sample(size: Vector2i, mirror: bool) -> void:
	var view: SubViewport = book.creator.reflection
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if mirror else SubViewport.UPDATE_DISABLED
	await frames(12)
	var times := PackedFloat64Array()
	var then := Time.get_ticks_usec()
	for i in 240:
		book.creator._turn(.004 if i < 120 else -.004)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(float(now-then)/1000.)
		then = now
	times.sort()
	print("PORCH_NATIVE size=",size," mirror=",mirror," median_ms=",times[120]," p95_ms=",times[228]," GPU=",RenderingServer.get_video_adapter_name())

func finish() -> void:
	# The preview exits directly from the card. Let the mixer release
	# the title song and the crackle before the engine shuts down.
	get_viewport().disable_3d = true
	session.queue_free()
	await session.tree_exited
	await get_tree().create_timer(.18).timeout
	get_tree().quit()
