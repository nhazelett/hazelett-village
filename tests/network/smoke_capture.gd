extends Node
## Reopen the verification world's actual three-player moments in the game.
@onready var session = $Session
@onready var album = $Session.album
var folder := OS.get_environment("HV_SMOKE_CAPTURES")
var errors := 0


func _ready() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		errors += 1


func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


func press(action: String) -> void:
	var input := InputEventAction.new()
	input.action = action
	input.pressed = true
	session._input(input)


func shot(id: String) -> void:
	await frames(4)
	var image := get_viewport().get_texture().get_image()
	check(image.save_png(folder.path_join(id + ".png")) == OK, "Save " + id)
	image.resize(832,468,Image.INTERPOLATE_LANCZOS)
	var preview := Marshalls.raw_to_base64(image.save_jpg_to_buffer(.84))
	for i in range(0, preview.length(), 4000):
		print("PREVIEW ", id, " ", preview.substr(i,4000))


func run() -> void:
	if folder == "" or not FileAccess.file_exists("user://worlds/hazelett/smoke/manual-1.smoke"):
		push_error("Smoke capture requires the isolated Family profile")
		get_tree().quit(1)
		return
	await frames(3)
	session._host()
	await frames(12)
	var hero = get_tree().get_first_node_in_group("local_player")
	if not hero:
		push_error("Host not available")
		get_tree().quit(1)
		return
	hero.correct_pose(Vector3(0,.95,-3.4), PI)
	await frames(4)
	var stock: Dictionary = NetTransport.gathering.stockpile.duplicate()
	var original: Camera3D = hero.orbit.camera
	press("smoke_memories")
	check(album.opened and not hero.controls_enabled, "Open album at the fire")
	await shot("Hearth-album")
	for id in ["manual-1", "embers"]:
		album._watch(id)
		if not album.stage:
			push_error("No playback for " + id + ": " + album._note.text)
			get_tree().quit(1)
			return
		album._toggle()
		check(album.stage.echoes.size() >= 3, "Missing family members")
		check(album.stage.camera.current and not original.current, "Spectator camera")
		var moment: float = album.clip.moment
		album._jump(maxf(0, moment - .4))
		album._moment()
		check(is_equal_approx(album.elapsed, moment), "Seek to milestone")
		await shot(id)
		check(is_equal_approx(album.elapsed, moment), "Paused while rendered")
		if id == "manual-1":
			await album._postcard()
			check(DirAccess.get_files_at("user://Memories").size() > 0, "Postcard saved")
		album._jump(0.0)
		album._toggle()
		await frames(5)
		check(album.elapsed > 0.0, "Real clock advances")
		press("ui_cancel")
		await frames(2)
		check(original.current and album.stage == null and session.get_node("World/Players").visible, "Restore live view")
	press("ui_cancel")
	check(hero.controls_enabled and not album.opened, "Restore input")
	check(NetTransport.gathering.stockpile == stock, "Watching must not harvest again")
	await session._leave()
	print("SMOKE_CAPTURE errors=%d" % errors)
	get_tree().quit(1 if errors else 0)
