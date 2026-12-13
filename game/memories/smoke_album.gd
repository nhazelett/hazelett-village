extends CanvasLayer
## A private viewer in a continuing shared world. Only the player opening the
## album loses movement. The server and the other cameras keep running.
const Wisps = preload("res://memories/stage_wisps.gd")
const Moments = preload("res://memories/smoke_moments.gd")
const Stage = preload("res://memories/smoke_stage.gd")
const Style = preload("res://ui/village_theme.gd")
const Keys = preload("res://ui/bindings.gd")
const AQUA := Color("a2dfd1")
const INK := Color("132628fa")

var opened := false
var stage: Stage
var paused := false
var elapsed := 0.0
var clip := {}
var _session
var _viewer
var _prompt := Label.new()
var _shelf := CenterContainer.new()
var _list := VBoxContainer.new()
var _note := Label.new()
var _film := Control.new()
var _title := Label.new()
var _clock := Label.new()
var _pause := Button.new()
var _seek := HSlider.new()
var _flash := Label.new()
var _shade := ColorRect.new()
var _mist := ColorRect.new()
var _keep_button := Button.new()
var _folder_button := Button.new()
const POSTCARDS := "user://Memories"
var _pending := ""
var _hidden := []
var _taking := false
var _flash_time := 0.0
var _last_ids := []
var _fireflies: Wisps
var _song_at := -INF


func setup(session) -> void:
	_session = session
	layer = 15
	add_child(_prompt)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.offset_top = 14
	_prompt.add_theme_stylebox_override("normal", Style.box(Color("172828de"), Color("88704e"), 18))
	_prompt.add_theme_color_override("font_color", Style.GOLD)
	_prompt.hide()
	_make_shelf()
	_make_film()
	NetTransport.memories.album_changed.connect(_changed)
	NetTransport.memories.clip_ready.connect(_play)
	NetTransport.memories.notice.connect(_notice)


func _label(parent: Control, node: Label, words: String, size: int, color: Color) -> void:
	node.text = words
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	parent.add_child(node)


func _button(parent: Control, words: String, action: Callable, primary := false, button := Button.new()) -> Button:
	button.text = words
	button.pressed.connect(action)
	Style.button(button, primary)
	button.add_theme_font_size_override("font_size", 16)
	parent.add_child(button)
	return button


func _make_shelf() -> void:
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color("08151986")
	_shade.hide()
	add_child(_shelf)
	_shelf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shelf.hide()
	var panel := PanelContainer.new()
	_shelf.add_child(panel)
	var paper := Style.box(INK, Color("b69763"), 16)
	paper.content_margin_left = 24
	paper.content_margin_right = 24
	paper.content_margin_top = 16
	paper.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", paper)
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.custom_minimum_size.x = clampf(get_viewport().get_visible_rect().size.x - 84, 340, 576)
	column.add_theme_constant_override("separation", 8)
	_label(column, Label.new(), "THE HEARTH     /     FAMILY ALBUM", 12, Style.GOLD)
	var title := Label.new()
	_label(column, title, "Smoke Memories", 46, Style.CREAM)
	title.add_theme_font_override("font", Style.FACE)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = clampf(get_viewport().get_visible_rect().size.y * .35, 120, 310)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	scroll.add_child(_list)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_label(column, _note, "", 14, AQUA)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.y = 40
	var actions := HBoxContainer.new()
	column.add_child(actions)
	_button(actions, "Keep this moment", _keep, true, _keep_button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(actions, "Postcards", _folder, false, _folder_button).tooltip_text = "Open saved pictures on this computer"
	_button(actions, "Close", close)


func _make_film() -> void:
	add_child(_mist)
	_mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mist.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil := ShaderMaterial.new()
	veil.shader = preload("res://memories/mist.gdshader")
	_mist.material = veil
	_mist.hide()
	add_child(_film)
	_film.gui_input.connect(_compose)
	_film.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_film.hide()
	_label(_film, _title, "", 36, Style.CREAM)
	_title.add_theme_font_override("font", Style.FACE)
	_title.add_theme_constant_override("outline_size", 6)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.offset_top = 14
	var hint := Label.new()
	_label(_film, hint, "Drag to turn   ·   Scroll to zoom", 14, Style.CREAM)
	hint.add_theme_constant_override("outline_size", 4)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.offset_top = 64
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := PanelContainer.new()
	_film.add_child(bar)
	bar.add_theme_stylebox_override("panel", Style.box(Color("0f2024e8"), Color("526660"), 14))
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_left = 18
	bar.offset_right = -18
	bar.offset_bottom = -14
	var row := HBoxContainer.new()
	bar.add_child(row)
	row.add_theme_constant_override("separation", 10)
	_button(row, "Pause", _toggle, true, _pause)
	_pause.custom_minimum_size.x = 85
	_seek.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seek.step = .01
	_seek.value_changed.connect(_jump)
	row.add_child(_seek)
	_label(row, _clock, "", 15, AQUA)
	_button(row, "Moment", _moment).tooltip_text = "Jump to the moment that saved this memory"
	_button(row, "Postcard", _postcard).tooltip_text = "Save this view without the controls"
	_button(row, "Album", _back)
	_label(_film, _flash, "", 16, Style.CREAM)
	_flash.add_theme_constant_override("outline_size", 5)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_flash.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_flash.offset_top = -104


func _compose(event: InputEvent) -> void:
	if not stage:
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		stage.compose(event.relative, 0.0)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			stage.compose(Vector2.ZERO, -1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			stage.compose(Vector2.ZERO, 1.0)


func _in_scene() -> bool:
	var view = _session.evening_view
	return view != null and (view.talk.active or view.arriving or (view.morning and view.morning.watching))


func _can_open(body) -> bool:
	return body != null and _session.get_node("HUD").visible and not _session.get_node("Pause").visible \
		and not _session.panels.visible and body.controls_enabled and not body.downed and not body.building \
		and not _session.gear_panel.visible and not _session.forge_bench.visible and not _session.feel_lab.visible and not _session.combo_studio.visible \
		and NetTransport.memories.near_hearth(body.position) and not _in_scene() \
		and not _session.construction.palette.visible and not (_session.evening_view and _session.evening_view.board_open) \
		and not body._guarding and not body._sword_click and not body.sword.busy(body._clock) and body.dodging == &""


func handle(event: InputEvent) -> bool:
	if opened:
		if event.is_action_pressed("ui_cancel"):
			if stage:
				_back()
			else:
				close()
		elif event.is_action_pressed("smoke_memories"):
			close()
		elif stage and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
			_toggle()
		else:
			return true # Let the GUI handle the click.
	elif event.is_action_pressed("smoke_memories"):
		var body := get_tree().get_first_node_in_group("local_player")
		if not _can_open(body):
			return false
		open_for(body)
	else:
		return false
	get_viewport().set_input_as_handled()
	return true


func open_for(body: Node) -> void:
	if opened or not _can_open(body):
		return
	_viewer = body
	opened = true
	body.controls_enabled = false
	body.cancel_gather()
	_prompt.hide()
	_hidden = [_session.get_node("HUD"), _session.get_node("HintLayer")]
	if _session.evening_view:
		_hidden.append(_session.evening_view.hud)
	_hidden = _hidden.filter(func(item): return item.visible)
	for item in _hidden:
		item.hide()
	_session._update_mouse()
	_back()


func _changed() -> void:
	var ids := NetTransport.memories.catalog.map(func(entry): return entry.id)
	for entry: Dictionary in NetTransport.memories.catalog:
		if entry.id == Moments.SONG and entry.recording and entry.has("started"):
			_song_at = entry.started
		if entry.recording and not _last_ids.has(entry.id) and not opened and _session.get_node("HUD").visible:
			_session._show_testing_notice("Memory kept  ·  " + entry.title, 3.5)
			break
	_last_ids = ids
	if opened and not stage:
		_refresh()


func _keep() -> void:
	if not _pending.is_empty() or NetTransport.memories.recording():
		return
	_note.text = "The fire will remember the next 30 seconds, too."
	NetTransport.memories.keep()


func _notice(words: String) -> void:
	_pending = ""
	_keep_button.disabled = NetTransport.memories.recording()
	_note.text = words


func _refresh() -> void:
	_folder_button.visible = DirAccess.dir_exists_absolute(POSTCARDS)
	var busy: bool = NetTransport.memories.recording()
	_keep_button.disabled = busy or not _pending.is_empty()
	_keep_button.text = "Recording this moment…" if busy else "Keep this moment"
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if NetTransport.memories.catalog.is_empty():
		var empty := Label.new()
		_label(_list, empty, "The first page is yours.\n\nGather around the fire and keep a moment,\nor wait for a night the village will remember.", 17, Style.MUTED)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = 120
	for entry: Dictionary in NetTransport.memories.catalog:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.box(Color("223c3c"), Style.GOLD if entry.favorite else Color("435a51"), 9))
		_list.add_child(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var heading := Label.new()
		_label(text, heading, entry.title, 18, Style.GOLD if entry.favorite else Style.CREAM)
		heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var names := ", ".join(entry.participants)
		var detail := Label.new()
		_label(text, detail, "%s   ·   %s   ·   %s" % [str(entry.stamp).left(10), "Recording" if entry.recording else _time(entry.duration), names], 14, AQUA)
		detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		detail.tooltip_text = names + "   ·   " + str(entry.stamp).left(10)
		if NetTransport.state == NetTransport.State.HOST:
			var pin := _button(row, "Unpin" if entry.favorite else "Pin", NetTransport.memories.favorite.bind(entry.id))
			pin.tooltip_text = "Remove from favorites" if entry.favorite else "Pin this favorite for the family"
		elif entry.favorite:
			_label(row, Label.new(), "Favorite  ", 14, Style.GOLD)
		_button(row, "Watch", _watch.bind(entry.id))


func _watch(id: String) -> void:
	if not _pending.is_empty():
		return
	_pending = id
	_keep_button.disabled = true
	_note.text = "Gathering the smoke…"
	NetTransport.memories.watch(id)


func _play(memory: Dictionary) -> void:
	if not opened or memory.id != _pending or stage or not is_instance_valid(_viewer):
		return
	_pending = ""
	clip = memory
	_shelf.hide()
	_shade.hide()
	_title.text = clip.title
	_flash.text = ""
	_mist.show()
	_film.show()
	_seek.max_value = clip.duration
	_seek.set_value_no_signal(0)
	paused = false
	elapsed = 0.0
	_pause.text = "Pause"
	stage = Stage.new()
	_session.get_node("World").add_child(stage)
	stage.begin(clip, _viewer.orbit.camera, _session.evening_view)
	_update_clock()


func _time(seconds: float) -> String:
	var whole := roundi(seconds)
	return "%d:%02d" % [int(whole / 60.0), whole % 60]


func _update_clock() -> void:
	_mist.material.set_shader_parameter("clock", elapsed)
	_mist.material.set_shader_parameter("moment", clip.moment)
	_clock.text = _time(elapsed) + " / " + _time(clip.duration)
	_seek.set_value_no_signal(elapsed)


func _moment() -> void:
	stage.reset_composition()
	_jump(clip.moment)


func _jump(seconds: float) -> void:
	if not stage:
		return
	elapsed = clampf(seconds, 0.0, clip.duration)
	stage.render_at(elapsed, 0.0)
	_update_clock()


func _toggle() -> void:
	if elapsed >= clip.duration:
		_jump(0.0)
		paused = false
	else:
		paused = not paused
	_pause.text = "Play" if paused else "Pause"


func _live_fireflies() -> void:
	if not is_finite(_song_at):
		return
	var active: bool = NetTransport.state in [NetTransport.State.HOST, NetTransport.State.CLIENT]
	var age := float(NetTransport.evening_time()) - _song_at if active else INF
	if age >= Wisps.SONG_LIGHTS or age < -1.0:
		_song_at = -INF
		if is_instance_valid(_fireflies):
			_fireflies.queue_free()
			_fireflies = null
		return
	if not is_instance_valid(_fireflies):
		_fireflies = Wisps.new()
		_session.get_node("World").add_child(_fireflies)
	_fireflies.visible = not stage
	_fireflies.song(age)


func _process(delta: float) -> void:
	if not _session:
		return
	_live_fireflies()
	if _flash_time > 0.0:
		_flash_time -= delta
		if _flash_time <= 0.0:
			_flash.text = ""
	if not opened:
		var show_prompt := _can_open(get_tree().get_first_node_in_group("local_player"))
		if show_prompt and not _prompt.visible:
			var binding := InputMap.action_get_events("smoke_memories")
			var key := Keys.caption(Keys.code(binding[0])) if not binding.is_empty() else "H"
			_prompt.text = "  %s   ·   Smoke Memories  " % key
		_prompt.visible = show_prompt
		return
	if not is_instance_valid(_viewer) or _viewer.downed or _in_scene() or not NetTransport.memories.near_hearth(_viewer.position):
		close()
		return
	if stage and not paused:
		elapsed = minf(elapsed + delta, clip.duration)
		stage.render_at(elapsed, delta)
		_update_clock()
		if elapsed >= clip.duration:
			paused = true
			_pause.text = "Replay"
	if stage and stage.whales and paused:
		stage.whales.calls.update_flight(0.0, Vector3.ZERO, Vector3.ZERO, false)
	if stage and stage.migration and paused:
		stage.migration.chorus.listen(-1.0)
	if stage and stage.stag and paused:
		stage.stag.silence()
	if stage and stage.duet:
		stage.duet.render_at(elapsed, not paused)


func _folder() -> void:
	if OS.shell_open(ProjectSettings.globalize_path(POSTCARDS)) != OK:
		_note.text = "Pictures are in " + ProjectSettings.globalize_path(POSTCARDS)


func _postcard() -> void:
	if not stage or _taking:
		return
	_taking = true
	var current := stage
	var resume := not paused
	paused = true
	_film.hide()
	await RenderingServer.frame_post_draw
	_taking = false
	if not stage or current != stage:
		return
	var picture := get_viewport().get_texture().get_image()
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var path := POSTCARDS.path_join("%s-%s-%d-%d.png" % [stamp, clip.id, OS.get_process_id(), Time.get_ticks_usec()])
	var result := DirAccess.make_dir_recursive_absolute(POSTCARDS)
	if result == OK:
		result = picture.save_png(path)
	_film.show()
	paused = not resume
	_flash.text = "Postcard saved in Memories" if result == OK else "Could not save postcard"
	_flash_time = 3.0


func _end_stage() -> void:
	if stage:
		stage.finish()
		stage.queue_free()
		stage = null
	clip = {}
	_flash_time = 0.0
	_mist.hide()
	_pending = ""
	_film.hide()


func _back() -> void:
	_end_stage()
	_shade.show()
	_shelf.show()
	_note.text = "Watch here while everyone else keeps playing.\nThe village looks as it does today."
	_refresh()


func close() -> void:
	if not opened:
		return
	_end_stage()
	opened = false
	_shelf.hide()
	_shade.hide()
	for item in _hidden:
		if is_instance_valid(item):
			item.show()
	_hidden.clear()
	if is_instance_valid(_viewer):
		var view = _session.evening_view
		_viewer.controls_enabled = not (view and view._scene_lock) and not _session.get_node("Pause").visible
		_viewer.speaker_input_until = Engine.get_physics_frames() + 1
	_viewer = null
	_session._update_mouse()
