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


func click(label: String, index := 0) -> void:
	for item: Button in album.find_children("*", "Button", true, false):
		if item.text != label or not item.is_visible_in_tree():
			continue
		if index > 0:
			index -= 1
			continue
		var pos := item.get_global_rect().get_center()
		for down: bool in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			event.position = pos
			get_viewport().push_input(event, true)
		return
	check(false, "Missing button " + label)


func shot(id: String) -> void:
	await frames(4)
	var image := get_viewport().get_texture().get_image()
	check(image.save_png(folder.path_join(id + ".png")) == OK, "Save " + id)
	if id in ["song-bloom", "Hearth-album"]:
		image.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		var preview := Marshalls.raw_to_base64(image.save_jpg_to_buffer(.87))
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
	hero.correct_pose(Vector3(0,.95,-7.0), PI)
	press("smoke_memories")
	check(not album.opened, "M away from the Hearth")
	hero.correct_pose(Vector3(0,.95,-3.4), PI)
	await frames(4)
	var stock: Dictionary = NetTransport.gathering.stockpile.duplicate()
	var original: Camera3D = hero.orbit.camera
	press("smoke_memories")
	check(album.opened and not hero.controls_enabled, "Open album at the fire")
	await shot("Hearth-album")
	var rack_label: Label3D = session.gear_rack.prompt
	var original_layers := rack_label.layers
	var live_banjo: AudioStreamPlayer3D = session.evening_view.band.players.bramble
	var volume := live_banjo.volume_db
	for id in ["manual-1", "manual-2", "hearth-song"]:
		var ids: Array = NetTransport.memories.catalog.map(func(card): return card.id)
		click("Watch", ids.find(id))
		if not album.stage:
			push_error("No playback for " + id + ": " + album._note.text)
			get_tree().quit(1)
			return
		await frames(2)
		click("Pause")
		check(album.paused and album.clip.id == id, "Mouse playback and pause")
		check(album.stage.echoes.size() >= 3, "Missing family members")
		check(rack_label.layers == 0, "No gameplay labels on the postcard")
		check(album.stage.camera.current and not original.current, "Spectator camera")
		var moment: float = album.clip.moment
		album._jump(maxf(0, moment - .4))
		click("Moment")
		check(is_equal_approx(album.elapsed, moment), "Seek to milestone")
		await shot(id)
		check(is_equal_approx(album.elapsed, moment), "Paused while rendered")
		if id == "manual-1":
			var in_frame := 0
			var camera: Camera3D = album.stage.camera
			for echo: Node3D in album.stage.echoes.values():
				if echo.visible and camera.is_position_in_frustum(echo.global_position):
					in_frame += 1
			check(in_frame >= 3, "All three family members at the fire in the shot")
			var before := camera.global_position
			var drag := InputEventMouseMotion.new()
			drag.button_mask = MOUSE_BUTTON_MASK_LEFT
			drag.position = Vector2(620,320)
			drag.relative = Vector2(56,20)
			get_viewport().push_input(drag, true)
			check(before.distance_to(camera.global_position) > 0.1, "Reframe a paused shot")
			click("Moment")
			album._jump(album.clip.duration - .2)
			await shot("late-arrival")
		if id == "hearth-song":
			var duet = album.stage.duet
			check(duet != null and duet.visible and duet.musicians.size() == 2, "Both musicians by the fire")
			check(live_banjo.volume_db < -60.0, "Only one local performance")
			var cue: float = duet.band.song_time
			check(not duet.band.players.bramble.playing, "Paused song")
			click("Play")
			await frames(2)
			check(duet.band.players.bramble.playing and duet.band.players.clem.playing, "Both song stems play")
			click("Pause")
			var delta := minf(2.4, float(album.clip.duration) - moment - .02)
			album._jump(moment + delta)
			await shot("song-bloom")
			check(is_equal_approx(duet.band.song_time, cue + delta), "Song follows seek")
			check(album.stage._lights.multimesh.visible_instance_count > 0, "Fireflies return with the song")
		if id == "manual-2":
			click("Postcard")
			await frames(3)
			var pictures := DirAccess.get_files_at("user://Memories")
			check(not pictures.is_empty(), "Postcard saved")
			if not pictures.is_empty():
				var postcard := Image.load_from_file("user://Memories".path_join(pictures[0]))
				check(postcard.save_png(folder.path_join("postcard.png")) == OK, "Copy actual postcard")
		album._jump(0.0)
		album._toggle()
		await frames(5)
		check(album.elapsed > 0.0, "Real clock advances")
		press("ui_cancel")
		await frames(2)
		check(is_equal_approx(live_banjo.volume_db, volume), "Return to live music")
		check(rack_label.layers == original_layers, "Restore world labels")
		check(original.current and album.stage == null and session.get_node("World/Players").visible, "Restore live view")
	check(album._folder_button.visible, "Saved pictures can be opened from the album")
	press("ui_cancel")
	check(hero.controls_enabled and not album.opened, "Restore input")
	press("smoke_memories")
	session._set_paused(true)
	check(not album.opened and not hero.controls_enabled, "Pause takes ownership of the controls")
	session._set_paused(false)
	check(hero.controls_enabled, "Return after pause")
	check(NetTransport.gathering.stockpile == stock, "Watching must not harvest again")
	await session._leave()
	print("SMOKE_CAPTURE errors=%d" % errors)
	get_tree().quit(1 if errors else 0)
