extends Node
## Open the Family world's actual recording and compare it with live flight.
@onready var session = $Session
@onready var album = $Session.album
var folder := OS.get_environment("WHALE_PROOF")


func _ready() -> void:
	run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


func shot(label: String) -> void:
	await frames(3)
	var image := get_viewport().get_texture().get_image()
	if image.save_png(folder.path_join(label + ".png")) != OK:
		push_error("Missing " + label)


func run() -> void:
	if folder == "" or not FileAccess.file_exists("user://worlds/hazelett/smoke/wonder-sky_whales.smoke"):
		push_error("Expected the isolated Family profile")
		get_tree().quit(1)
		return
	await frames(3)
	session._host()
	await frames(12)
	var hero = get_tree().get_first_node_in_group("local_player")
	hero.correct_pose(Vector3(0, .95, -3.4), PI)
	var sky = NetTransport.whales
	var start := float(NetTransport.evening.data.town.start)
	NetTransport.gathering.play_seconds = sky.passage(start, 2) + 37.0
	await frames(3)
	var aim: Vector3 = sky.pair.mother.position.lerp(sky.pair.calf.position, .4)
	var dir: Vector3 = hero.orbit.global_position.direction_to(aim)
	hero.orbit.yaw = atan2(-dir.x, -dir.z)
	hero.orbit.pitch = asin(dir.y)
	await shot("From-the-Hearth")
	if not hero.orbit.camera.is_position_in_frustum(sky.pair.mother.global_position):
		push_error("Mother out of frame")
	var input := InputEventAction.new()
	input.action = "smoke_memories"
	input.pressed = true
	session._input(input)
	album._watch(sky.MEMORY)
	await frames(3)
	if not album.stage or not album.stage.whales or sky.pair.visible:
		push_error("Expected just one family in the replay")
		get_tree().quit(1)
		return
	album.paused = true
	album._moment()
	await shot("Whales-above-the-valley")
	album.close()
	await frames(3)
	if not hero.orbit.camera.current or not sky.pair.visible:
		push_error("Did not restore player camera and live flight")
	await session._leave()
	await frames(2)
	print("WHALE_CAPTURE_OK")
	get_tree().quit()
