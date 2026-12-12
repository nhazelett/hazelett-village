extends Node
## Watch a new visit through the player's normal camera. Return to the
## Hearth and replay the guest's earlier bow from the four-player test.
const Ground = preload("res://world/ground.gd")
const MEMORY := "wonder-glowing_deer"
const FPS := 24
@onready var session = $Session
@onready var album = $Session.album


func _ready() -> void:
	run.call_deferred()


func frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw


func mark(label: String) -> void:
	print("FOOTAGE ", label, " ", Engine.get_frames_drawn(), " ", NetTransport.stag.elapsed(), " ", album.elapsed)


func fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)


func run() -> void:
	if not FileAccess.file_exists("user://worlds/hazelett/smoke/" + MEMORY + ".smoke"):
		fail("The isolated family profile has no saved visit")
		return
	await frames(3)
	session._host()
	await frames(12)
	var hero = get_tree().get_first_node_in_group("local_player")
	hero.correct_pose(Vector3(-244, Ground.height_at(-244, 46) + .95, 46), 0.0)
	var stag = NetTransport.stag
	var at := float(stag.passage(NetTransport.evening.data.town.start, 3))
	NetTransport.gathering.play_seconds = at - 2.0
	hero.orbit.yaw = -.60
	hero.orbit.pitch = -.19
	await frames(FPS)
	mark("live")
	for frame in 17 * FPS:
		var t := NetTransport.evening_time() - at
		# Turn at the sound. Let the player keep the left of the frame
		# while the stag crosses the last few metres to their shoulder.
		var look := smoothstep(.95, 3.45, t)
		var near := smoothstep(6.5, 12.7, t)
		hero.orbit.yaw = -.6 + .83 * look + .62 * near
		hero.orbit.pitch = -.19 + .035 * look + .05 * near
		if frame == 11 * FPS:
			Input.action_press("stag_crouch")
		await RenderingServer.frame_post_draw
		if frame == 15 * FPS:
			if not stag.spirit or not stag.spirit.is_visible_in_tree() or stag.spirit.bow_weight < .4:
				fail("The live stag did not answer the player's gesture")
				return
			if not hero.orbit.camera.current or not hero.orbit.camera.is_position_in_frustum(stag.spirit.crown()):
				fail("Stag out of frame at the bow")
				return
	Input.action_release("stag_crouch")
	mark("live_end")
	hero.correct_pose(Vector3(0, .95, -3.4), PI)
	await frames(4)
	var input := InputEventAction.new()
	input.action = "smoke_memories"
	input.pressed = true
	session._input(input)
	album._watch(MEMORY)
	await frames(4)
	if not album.stage or not album.stage.stag or (stag.spirit and stag.spirit.is_visible_in_tree()):
		fail("Expected only the remembered stag")
		return
	if get_viewport().get_audio_listener_3d().get_parent() != album.stage.camera:
		fail("The listener stayed at the Hearth")
		return
	var event := {}
	for row: Dictionary in album.clip.events:
		if row.verb == "wonder_witnessed" and row.target == "glowing_deer":
			event = row
			break
	if event.is_empty():
		fail("Missing the guest's sighting")
		return
	album._moment()
	var first: Transform3D = album.stage.camera.global_transform
	var clip_plane: float = album.stage.camera.near
	if clip_plane < 1.0 or not album.stage.camera.is_position_in_frustum(album.stage.stag.crown()):
		fail("The default replay needs foreground clearance and room for antlers")
		return
	album._jump(album.clip.duration)
	album._moment()
	if not first.is_equal_approx(album.stage.camera.global_transform) or not is_equal_approx(clip_plane, album.stage.camera.near):
		fail("Seeking back changed the shot")
		return
	# Hide playback controls as in a postcard. Keep the album's original
	# timing, composition, smoke, world lighting and spatial sound.
	album._film.hide()
	album._jump(event.t - event.visit_time + 10.0)
	mark("album")
	await frames(roundi(16.5 * FPS))
	mark("album_end")
	if not album.stage or album.stage.stag.is_visible_in_tree():
		fail("The stag did not dissolve at the end of the memory")
		return
	album.close()
	await frames(3)
	if not hero.orbit.camera.current or not hero.orbit.listener.is_current():
		fail("Closing the memory did not restore the player")
		return
	await session._leave()
	session.queue_free()
	await frames(FPS)
	print("STAG_CAPTURE_OK")
	get_tree().quit()
