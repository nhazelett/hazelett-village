extends Node
## One live camera and a second player's saved sighting on the same build.
const FPS := 24
@onready var session = $Session
@onready var album = $Session.album


func _ready() -> void:
	run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


func mark(label: String) -> void:
	print("FOOTAGE ", label, " ", Engine.get_frames_drawn(), " ", NetTransport.migration.elapsed(), " ", album.elapsed)


func fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)


func run() -> void:
	var show = NetTransport.migration
	if not FileAccess.file_exists("user://worlds/hazelett/smoke/" + show.MEMORY + ".smoke"):
		fail("Expected the guest's saved migration")
		return
	await frames(3)
	session._host()
	await frames(12)
	var hero = get_tree().get_first_node_in_group("local_player")
	var started := float(NetTransport.evening.data.town.start)
	hero.correct_pose(Vector3(0, .95, 10.0), 0.0)
	hero.orbit.yaw = -0.86
	hero.orbit.pitch = -0.08
	NetTransport.gathering.play_seconds = show.passage(started, 3) + 12.0
	await frames(3 * FPS)
	if not show.flock or not show.flock.visible or not hero.orbit.camera.current:
		fail("The host cannot see the new migration")
		return
	mark("live")
	for i in 15 * FPS:
		var pan := smoothstep(0.0, 1.0, float(i) / (15 * FPS))
		hero.orbit.yaw = -0.86 + pan * 1.01
		hero.orbit.pitch = -0.08 + pan * 0.13
		await RenderingServer.frame_post_draw
	mark("live_end")
	hero.correct_pose(Vector3(0, .95, -3.4), PI)
	await frames(5)
	var input := InputEventAction.new()
	input.action = "smoke_memories"
	input.pressed = true
	session._input(input)
	album._watch(show.MEMORY)
	await frames(5)
	if not album.stage or not album.stage.migration or show.flock.visible or not show.replay:
		fail("Expected only the recorded lights")
		return
	var replay = album.stage.migration
	if get_viewport().get_audio_listener_3d().get_parent() != album.stage.camera:
		fail("The listener did not follow the recording")
		return
	album._moment()
	var point: Vector3 = replay.centers[57]
	var first: Transform3D = album.stage.camera.global_transform
	album._jump(album.clip.duration)
	album._moment()
	if not first.is_equal_approx(album.stage.camera.global_transform) or not point.is_equal_approx(replay.centers[57]):
		fail("The migration moved after rewinding")
		return
	album._film.hide()
	album._jump(30.0 - album.stage._swarm_offset)
	mark("album")
	await frames(28 * FPS + 4)
	mark("album_end")
	if replay.visible:
		fail("The fireflies did not depart")
		return
	album.close()
	await frames(4)
	if not hero.orbit.camera.current or not hero.orbit.listener.is_current() or show.replay:
		fail("The live view was not restored")
		return
	await session._leave()
	session.queue_free()
	await frames(FPS)
	print("FIREFLY_CAPTURE_OK")
	get_tree().quit()
