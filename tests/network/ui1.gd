extends Node
## Mounted under the real main scene, never shipped with the game.
@onready var game = get_parent()
var out := OS.get_environment("UI1_OUT")
var seen := {}

func _ready() -> void:
	run.call_deferred()

func shoot(key: String) -> void:
	for frame in 4:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	print("UI1 screen ", key, " ", image.get_size())
	assert(image.save_png(out.path_join(key + ".png")) == OK)
	for node in get_tree().root.find_children("*", "Control", true, false):
		if not (node is Label or node is Button or node is LineEdit) or not node.is_visible_in_tree() or node.text.is_empty():
			continue
		var face: Font = node.get_theme_font("font")
		var px: int = node.get_theme_font_size("font_size")
		var font := face.get_font_name()
		var sample: String = node.text.left(52).replace("\n"," ")
		var bounds: Rect2 = node.get_global_rect()
		var scroll := node.find_parent("*Scroll*")
		var reason := ""
		if not scroll and not get_viewport().get_visible_rect().grow(2).encloses(bounds):
			reason = "bounds"
		if node is Label and node.autowrap_mode == TextServer.AUTOWRAP_OFF and face.get_multiline_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > node.size.x + 2:
			reason = "width"
		if node is Button and not node is OptionButton and face.get_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > node.size.x + 1:
			reason = "button"
		if font.contains("Caveat") and px < 28:
			reason = "small script"
		if not reason.is_empty():
			print("UI1 CHECK ",key," ",reason," ",bounds," ",sample)
		var tag := key + " " + font + " " + str(px)
		if not seen.has(tag):
			print("UI1 FONT ",tag," ",sample)
			seen[tag] = true

func run() -> void:
	await shoot("title")
	game.panels.open_settings()
	await shoot("settings")
	game.panels.open_controls()
	await shoot("controls")
	game.panels.close_panel()
	game.panels.open_card(1)
	await shoot("creator")
	game.panels.close_panel()
	game._host()
	for frame in 8:
		await get_tree().process_frame
	var body = get_tree().get_first_node_in_group("local_player")
	assert(body != null)
	NetTransport.combat.local_vitals().health = 50.0
	game.combat_hud._flash()
	await shoot("combat")
	# Fixture is display-only. Render the actual shelf and its real buttons.
	NetTransport.memories.catalog.append({"id":"sample", "title":"Whisperwood Stag", "favorite":true,
		"recording":false,"stamp":"2026-12-12","duration":59.0,"participants":["Nick","Ezgi","Makayla","Nazlı"]})
	assert(NetTransport.memories.near_hearth(body.position))
	game.album.opened = true
	game.album._viewer = body
	game.album._back()
	await shoot("album")
	var recorder = NetTransport.memories._recorder
	var stamp: float = NetTransport.evening_time()
	assert(recorder.mark(stamp, "ui-proof", "Smoke Memories", body.position))
	game.album._pending = "ui-proof"
	game.album._play(recorder.snapshot(stamp, "ui-proof")[0])
	await shoot("playback")
	game.album.close()
	for key in ["forge_bench","combo_studio","feel_lab"]:
		var layer = game.get(key)
		layer.toggle(true)
		await shoot(key)
		layer.toggle(false)
	game._set_paused(true)
	await shoot("pause")
	game._set_paused(false)
	ProblemReport.open()
	await shoot("report")
	ProblemReport.close()
	var event := InputEventKey.new()
	event.physical_keycode = KEY_B
	event.pressed = true
	game.construction.handle(event)
	await shoot("palette")
	game.construction.select("wall")
	await shoot("build")
	print("UI1 COMPLETE")
	get_tree().quit()
