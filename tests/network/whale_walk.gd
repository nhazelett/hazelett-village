extends Node
## Evidence scene. Drive the same orbit, clock and album as the family.
@onready var session = $Session
@onready var album = $Session.album
const Flight = preload("res://wonders/whale_flight.gd")

func _ready() -> void:
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func mark(label: String) -> void:
	print("FOOTAGE ", label, " ", Engine.get_frames_drawn(), " ", NetTransport.whales.elapsed())

func run() -> void:
	await frames(3)
	session._host()
	await frames(12)
	var hero = get_tree().get_first_node_in_group("local_player")
	hero.correct_pose(Vector3(0, .95, -3.4), PI)
	var sky = NetTransport.whales
	var start := float(NetTransport.evening.data.town.start)
	NetTransport.gathering.play_seconds = sky.passage(start, 2) + 25.0
	await frames(4)
	hero.orbit.yaw = 2.6
	hero.orbit.pitch = -.075
	await frames(56)
	mark("live")
	var initial := float(hero.orbit.yaw)
	for frame in 24 * 24:
		var t: float = sky.elapsed()
		var target := Flight.place(t, false).lerp(Flight.place(t, true), .4)
		var dir: Vector3 = hero.orbit.global_position.direction_to(target)
		var look := smoothstep(.75, 4.5, float(frame) / 24.0)
		hero.orbit.yaw = lerp_angle(initial, atan2(-dir.x, -dir.z), look)
		hero.orbit.pitch = lerpf(-.075, asin(dir.y), look)
		await RenderingServer.frame_post_draw
		if frame % 96 == 0:
			print("FLYBY ", frame, " ", t, " ", hero.orbit.camera.current)
	mark("live_end")
	var input := InputEventAction.new()
	input.action = "smoke_memories"
	input.pressed = true
	session._input(input)
	album._watch(sky.MEMORY)
	await frames(5)
	if not album.stage or not album.stage.whales or sky.pair.visible:
		push_error("No whale replay")
		get_tree().quit(1)
		return
	album._jump(38.0 - album.stage._crossing)
	await frames(3)
	mark("album")
	for frame in 12 * 24:
		await RenderingServer.frame_post_draw
		if frame % 96 == 0:
			print("ALBUM ", frame, " ", album.elapsed, " ", album.stage.camera.current)
	mark("album_end")
	album.close()
	await frames(3)
	if not hero.orbit.camera.current or not hero.orbit.listener.is_current():
		push_error("Failed to restore player")
	await session._leave()
	# Let the scene and audio server release the title and the final
	# overlapping calls before the movie writer shuts down.
	session.queue_free()
	await frames(24)
	print("PLAYER_VIEW_OK")
	get_tree().quit()
