extends Node
## Story scenes shot like a show (closeups, letterbox, subtitles, Space = next).
## Seed with seed_scenes.tscn, then run this with --autojoin --instance=1 and
## HV_EVENING_CAPTURES=<folder>. Prints SCENE_CAPTURE passed=true|false.
const Town = preload("res://world/evening/village_morning.gd")
const Story = preload("res://world/evening/first_evening.gd")
var out := OS.get_environment("HV_EVENING_CAPTURES")
var view
var ok := true

func _ready() -> void:
	if SessionLog.arguments.autojoin and $Session.panels.page == "card":
		$Session.panels.apply_card.pressed.emit()
	run.call_deferred()

func frames(n := 4) -> void:
	for i in n:
		await get_tree().process_frame

func snap(id: String) -> void:
	for i in 6:
		await RenderingServer.frame_post_draw
	if out != "":
		get_viewport().get_texture().get_image().save_png(out.path_join(id+".png"))

func space() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_SPACE
	e.physical_keycode = KEY_SPACE
	e.pressed = true
	var body = get_tree().get_first_node_in_group("local_player")
	view.handle(e, body.position)

func check(what: String, pass_: bool) -> void:
	print("SCENE_CHECK ", what, " ", pass_)
	ok = ok and pass_

func run() -> void:
	get_window().size = Vector2i(1600,900)
	await get_tree().create_timer(3.0).timeout
	view = $Session.evening_view
	$Session.get_node("HUD").hide()
	# Software rendering is slow: nearly freeze the clock so each still lands
	# on the line it is named for.
	Engine.time_scale = .02
	var arrived: float = NetTransport.evening.data.flags.wagon_arrived
	view.changed([],true)
	var lines: Array = Story.chain.scene.lines
	# One frame per line, at the moment it is said (plus a beat).
	for i in lines.size():
		NetTransport.gathering.play_seconds = arrived+float(lines[i][0])+.8
		await frames()
		await snap("arrival-%d-%s" % [i,lines[i][1]])
		print("SHOT arrival ",i," ",lines[i][1]," ",view.cine.shot_kind," card=",view.cine.speaker.text)
	check("letterbox during arrival", view.cine.on)
	# Space jumps ahead: replay, stop at Clem's greeting and press Space.
	Preferences.mark_seen(view.WAGON_SCENE)
	view.changed([],true)
	NetTransport.gathering.play_seconds = arrived+float(lines[1][0])+.5
	await frames()
	var before: int = view.scene_line
	space()
	await frames()
	check("space moves to the next line", view.scene_line == before+1 and view.cine.speaker.text == "Old Bramble")
	space()
	await frames()
	check("second space moves again", view.scene_line == before+2)
	for i in lines.size():
		space()
		await frames(2)
	check("space past the last line ends the scene", not view.arriving and not view.camera.current)
	await frames(30)
	check("letterbox gone after the scene", not view.cine.on)
	# The Mayor's welcome.
	var town: Dictionary = NetTransport.evening.data.town
	town.welcomed = true
	town.facts = {"first_wood":"Nick","lamplighter":"Nick"}
	town.start = arrived+60.0
	NetTransport.welcome_live = true
	NetTransport.gathering.play_seconds = town.start
	view.refresh()
	var body = get_tree().get_first_node_in_group("local_player")
	var spot := Town.ground(Town.MAYOR+Vector2(-1.7,2.4))+Vector3.UP*.95
	NetTransport._motion[1].position = spot
	body.correct_pose(spot,0)
	body.position = spot
	body.rotation.y = atan2(-(Town.MAYOR.x-spot.x),-(Town.MAYOR.y-spot.z))
	# Let the morning sky arrive at full speed, then freeze again for stills.
	Engine.time_scale = 1.0
	await get_tree().create_timer(4.0).timeout
	Engine.time_scale = .02
	await frames(10)
	var cues := Town.speech_times(town.facts)
	for i in Town.catalog.speech.size():
		if cues[i+1]-cues[i] < .01:
			continue
		NetTransport.gathering.play_seconds = town.start+cues[i]+minf(1.6,(cues[i+1]-cues[i])*.5)
		await frames()
		await snap("welcome-%d" % i)
		print("SHOT welcome ",i," ",view.cine.shot_kind," fov=",view.morning.camera.fov)
	check("letterbox during welcome", view.cine.on)
	# Space in the welcome: back to the third line, then one press.
	view.morning.skip_ahead = 0.0
	NetTransport.gathering.play_seconds = town.start+cues[2]+.5
	await frames()
	var line_before: int = view.morning._line
	space()
	await frames()
	check("space moves the Mayor on", view.morning._line == line_before+1)
	for i in 12:
		space()
		await frames(2)
	check("space past his last line ends the welcome", view.morning.skipped and not view.morning.camera.current)
	print("SCENE_CAPTURE passed=", ok)
	NetTransport.leave()
	get_tree().quit(0 if ok else 1)
