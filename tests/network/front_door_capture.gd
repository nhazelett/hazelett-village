extends Node
var folder := OS.get_environment("HV_A12_CAPTURES")
@onready var session = $Session
var errors := 0

func _ready() -> void:
	run.call_deferred()

func verify(ok: bool,what: String) -> void:
	if not ok:
		errors += 1
		push_error(what)

func frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw

func click(control: Control) -> void:
	var pos := control.get_global_rect().get_center()
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pos
		event.global_position = pos
		event.pressed = down
		get_viewport().push_input(event,true)
		await get_tree().process_frame
	await frames(2)

func shot(id: String) -> void:
	await frames(5)
	verify(get_viewport().get_texture().get_image().save_png(folder.path_join(id+".png"))==OK,"Save "+id)

func run() -> void:
	if folder.is_empty():
		get_tree().quit(1)
		return
	if SessionLog.arguments.autojoin:
		await frames(12)
		verify(session.panels.page == "card", "The local launcher asks a new player for a card")
		await shot("local-card")
		await click(session.panels.swatches[2])
		verify(session.panels.selection==3,"Local swatch accepted")
		verify(session.panels.apply_card.get_global_rect().intersects(get_viewport().get_visible_rect()),"Local Done is on screen")
		await click(session.panels.apply_card)
		verify(session.panels.page!="card","Local Done completed")
		await frames(15)
		var local_body = get_tree().get_first_node_in_group("local_player")
		verify(local_body != null and local_body.color == NetTransport.Slots.color_for(3), "Saving the local card starts the launcher session")
		await session._leave()
		print("LOCAL_CARD errors=", errors)
		get_tree().quit(0 if errors == 0 else 1)
		return
	get_window().size = Vector2i(1280,720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await frames(45)
	var times := PackedFloat64Array()
	for i in 240:
		var before := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		times.append((Time.get_ticks_usec()-before)/1000.0)
	times.sort()
	print("TITLE_FRAMES 1280x720 frames=240 median_ms=%.3f p95_ms=%.3f GPU=%s"%[(times[119]+times[120])/2.0,times[227],RenderingServer.get_video_adapter_name()])
	for key in [KEY_ESCAPE, KEY_B]:
		var press := InputEventKey.new()
		press.keycode = key
		press.physical_keycode = key
		press.pressed = true
		get_viewport().push_input(press, true)
		await frames(2)
	verify(not session.get_node("Pause").visible and not session.construction.palette.visible,"Gameplay menus stay closed on title")
	var crackle := session.get_node("World/Objects/hearth-01/Crackle") as AudioStreamPlayer3D
	verify(crackle.bus == &"Effects" and crackle.playing,"The title Hearth plays on Effects")
	verify(session.title_camera.music.bus == &"Music" and session.title_camera.music.playing,"First Embers plays on Music")
	var title_fps: int = session.title_camera.foreground_fps
	get_window().focus_exited.emit()
	verify(Engine.max_fps == 1, "A background title yields rendering time to the active window")
	get_window().focus_entered.emit()
	verify(Engine.max_fps == title_fps, "Focusing the title restores its frame rate")
	await shot("title-dusk")
	await click(session.get_node("%More"))
	verify(session.get_node("%CabinGallery").is_visible_in_tree(),"More reveals cabin gallery")
	await click(session.get_node("%More"))
	await click(session.get_node("%Settings"))
	verify(session.panels.page=="settings","Open settings with a mouse")
	await shot("settings")
	await click(session.panels.settings.get_child(-1))
	await click(session.get_node("%Host"))
	verify(session.panels.page=="card","First Play opens the card")
	session.panels.name_field.text = "Hazel"
	await click(session.panels.swatches[4])
	var editor = session.panels.creator
	await click(editor.tabs[1])
	await click(editor.fields.skin[4])
	await click(editor.fields.eyes[3])
	await shot("creator-face")
	await click(editor.tabs[2])
	for kind in ["hair","beard","hat"]:
		var id: String = {"hair":"hair_tousled","beard":"beard_short","hat":"hat_frontier"}[kind]
		var index := preload("res://characters/headwear.gd").ids(kind).find(id)
		editor.fields[kind][0].select(index)
		editor.fields[kind][0].item_selected.emit(index)
	await shot("creator-hat")
	await click(editor.tabs[0])
	editor.fields.height[0].value = 169
	await shot("player-card")
	await click(session.panels.apply_card)
	await frames(12)
	var body = get_tree().get_first_node_in_group("local_player")
	if not body:
		push_error("Play did not host the world")
		get_tree().quit(1)
		return
	verify(body.player_name=="Hazel" and body.color==NetTransport.Slots.color_for(5),"Chosen identity reached the host")
	verify(body.look.height==169 and body.look.skin==4 and body.look.eyes==3,"Custom look reaches host")
	verify(body.first_visit and session.hint.visible,"First visit welcomed with controls")
	verify(Engine.max_fps == title_fps, "Gameplay restores the original frame rate")
	await get_tree().create_timer(.85).timeout
	await shot("controls-hint")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	get_viewport().push_input(esc,true)
	await frames(3)
	verify(session.get_node("Pause").visible,"Esc opens the pause menu")
	await click(session.get_node("%PauseSettings"))
	verify(session.panels.page=="settings","Esc menu opens the same settings")
	await click(session.panels.inputs["hint"])
	verify(not session.hint.visible,"Turning the hint off hides it")
	await click(session.panels.inputs["hint"])
	verify(session.hint.visible and session.hint.done.is_empty(),"Re-enabling the hint starts it again")
	await click(session.panels.settings.get_child(0))
	session.panels.name_field.text = "Juniper"
	verify(editor.look.height==169 and editor.look.skin==4,"Pause card restores look")
	editor.fields.height[0].value = 183
	await click(session.panels.swatches[2])
	await click(session.panels.apply_card)
	verify(session.panels.page == "settings" and body.player_name == "Juniper","Save a live player card from Settings")
	verify(body.color == NetTransport.Slots.color_for(3) and session.identity_label.text.contains("Juniper"),"Live color and HUD agree")
	await click(session.panels.settings.get_child(-1))
	await session._leave()
	await frames(5)
	await click(session.get_node("%Host"))
	await frames(10)
	body = get_tree().get_first_node_in_group("local_player")
	verify(body!=null and not body.first_visit,"Reload does not welcome the same player twice")
	verify(body != null and body.player_name == "Juniper" and body.color == NetTransport.Slots.color_for(3),"Edited card survives reload")
	verify(body.look.height==183 and body.look.eyes==3,"New shape and earlier face survive reload")
	verify(body.look.hair=="hair_tousled" and body.look.hat=="hat_frontier" and body.look.beard=="beard_short","Head pieces survive reload")
	var sheet = load("res://tests/network/frame_sheet.gd")
	verify(await sheet.capture(self,folder),"Save the 15 m frame comparison")
	verify(await sheet.catalog(self,folder),"Save wear comparison")
	print("FRONT_DOOR errors=",errors)
	await session._leave()
	await frames(3)
	get_tree().quit(0 if errors==0 else 1)
