extends "res://tests/network/evening_capture.gd"
## Compare the same live campfire view at the same resolution and camera on both builds.
func shot(id: String, eye: Vector3, target: Vector3, fov: float) -> void:
	if id in ["wagon","duet"]:
		view.hud.hide()
		view.bubble.hide()
		$Session.get_node("HUD").hide()
		for label: Label3D in $Session.find_children("*","Label3D",true,false):
			label.hide()
	if id == "wagon":
		eye = view.wagon.to_global(Vector3(-6.8,2.8,5.4))
		target = view.wagon.to_global(Vector3(0,1.05,1.6))
		fov = 43
	if id == "duet":
		eye = Vector3(.8,1.62,5.65)
		target = Vector3(-.86,.94,1.04)
		fov = 39
	await super.shot(id,eye,target,fov)
	if id != "duet":
		return
	get_window().size = Vector2i(960,540)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for i in 80:
		await RenderingServer.frame_post_draw
	var samples := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	for i in 300:
		await RenderingServer.frame_post_draw
		var end := Time.get_ticks_usec()
		samples.append((end-start)/1000.0)
		start = end
	samples.sort()
	print("EVENING_FRAME version=%s renderer=%s device=%s size=%s frames=300 median_ms=%.3f p95_ms=%.3f" %
		[ProjectSettings.get_setting("application/config/version"),RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name(),get_viewport().size,(samples[149]+samples[150])*.5,samples[284]])
