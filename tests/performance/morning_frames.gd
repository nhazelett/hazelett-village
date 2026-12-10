extends RefCounted
static func measure(tree: SceneTree) -> void:
	tree.root.size = Vector2i(960,540)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for frame in 80:
		await RenderingServer.frame_post_draw
	var times := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	for frame in 300:
		await RenderingServer.frame_post_draw
		var end := Time.get_ticks_usec()
		times.append((end-start)/1000.0)
		start = end
	times.sort()
	print("MORNING_FRAME v%s 960x540 300 frames %s median_ms=%.3f p95_ms=%.3f"%[ProjectSettings.get_setting("application/config/version"),RenderingServer.get_video_adapter_name(),(times[149]+times[150])/2,times[284]])
