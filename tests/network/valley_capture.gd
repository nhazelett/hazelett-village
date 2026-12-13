extends Node
## Identical benchmark harness can be copied into the pinned comparison revision.
const Town = preload("res://world/evening/village_morning.gd")
var folder := OS.get_environment("HV_VALLEY_CAPTURE")
@onready var session = $Session

func _ready() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw

func sample(label: String) -> void:
	await frames(45)
	var samples := PackedFloat64Array()
	for i in 240:
		var start := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		samples.append((Time.get_ticks_usec()-start)/1000.0)
	samples.sort()
	print("VALLEY_FRAME version=%s view=%s median_ms=%.3f p95_ms=%.3f samples=240 resolution=1280x720 GPU=%s" % [ProjectSettings.get_setting("application/config/version"),label,(samples[119]+samples[120])*.5,samples[227],RenderingServer.get_video_adapter_name()])

func run() -> void:
	get_window().size = Vector2i(1280,720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# Measure scene and code cost, not edge smoothing: MSAA runs on the CPU in the
	# llvmpipe software renderer (about 3x the frame) but is cheap on real GPUs (Nick, 2026-12-13).
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	session.title_camera.set_process(true)
	session.title_camera._set_focus(true)
	await sample("title")
	Preferences.save_card("Hazel",2)
	session._host()
	await frames(12)
	if NetTransport.state != NetTransport.State.HOST:
		get_tree().quit(1)
		return
	await sample("village")
	if FileAccess.file_exists("res://world/data/wilds.json"):
		await pictures()
	session._quitting = true
	await session._leave()
	session.queue_free()
	await frames(6)
	# Allow the audio mixer to release its last playback on fast GPUs as well.
	await get_tree().create_timer(.35).timeout
	get_tree().quit()

func shot(cam: Camera3D, label: String, eye: Vector3, target: Vector3) -> void:
	cam.position = eye
	cam.look_at(target)
	await frames(12)
	var result := get_viewport().get_texture().get_image().save_png(folder.path_join(label+".png"))
	assert(result==OK)

func pictures() -> void:
	var town: Dictionary = NetTransport.evening.data.town
	NetTransport.evening.data.index = 4
	NetTransport.evening.data.flags = {"wagon_arrived":1,"clem_present":true,"duet_at":44,"bright_fire":1}
	NetTransport.gathering.play_seconds = 150
	town.start = 0
	town.welcomed = true
	town.hearth = {"points":1,"level":2}
	var id := "first-02"
	var deed: Array = Town.plots(town)[id]
	var marker := Town.ground(Town.marker(deed))
	if not Town.claim(NetTransport.evening,NetTransport.registry,"local-1","Hazel",id,marker):
		push_error("Could not claim the photographed homestead")
		get_tree().quit(1)
		return
	NetTransport._publish_evening()
	var cam := Camera3D.new()
	session.get_node("World").add_child(cam)
	cam.far = 2500
	cam.make_current()
	for child in session.get_children():
		if child is CanvasItem:
			child.hide()
	# A survey camera has no HUD. Keep the real scene and sky driver.
	get_viewport().debug_draw = Viewport.DEBUG_DRAW_DISABLED
	for layer in session.find_children("*","CanvasLayer",true,false):
		layer.visible = false
	session.evening_view.sky.apply(preload("res://world/sky/sky_driver.gd").look(125),-1,125)
	var center := Town.ground(Town.rect(deed).get_center())
	await shot(cam,"homestead",marker+Vector3(-9,9,-10),center+Vector3.UP*.4)
	var crossing := Vector3(198+28*sin(-58*.014-.65)+10*sin(-58*.033),-2,-58)
	await shot(cam,"river-ford",crossing+Vector3(-14,9,21),crossing)
	NetTransport.gathering.play_seconds = 293
	session.evening_view.sky.apply(preload("res://world/sky/sky_driver.gd").dusk_look(),-1,293)
	await shot(cam,"dusk-horizon",Vector3(-169,32,75),Vector3(100,23,-90))
	# The aerial survey needs a longer viewing distance than a walking player.
	# Extend its distant canopy and atmospheric range without changing gameplay.
	session.evening_view.set_process(false)
	session.evening_view.sky.apply(preload("res://world/sky/sky_driver.gd").look(140),-1,140)
	session.get_node("World/Forest").find_child("Clouds",true,false).hide()
	cam.environment = session.get_node("World/Lighting/Environment").environment.duplicate()
	cam.environment.fog_depth_begin = 500
	cam.environment.fog_depth_end = 1600
	for view in session.get_node("World/Objects").get_children():
		if view is MultiMeshInstance3D and view.visibility_range_begin > 0:
			view.visibility_range_end = 0
	cam.fov = 59
	await shot(cam,"valley-aerial",Vector3(-88,568,550),Vector3(0,2,10))
