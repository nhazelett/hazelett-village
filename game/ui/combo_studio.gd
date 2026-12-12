extends CanvasLayer
## C4 Combo Studio (F6, testing tools only; Nick's idea 2026-12-11).
## 1. Record rhythm: tap Space (or click the game) once per hit. The gaps
##    between taps become the beats.
## 2. Pick a beat and pose your own character with the sliders: waist, arms,
##    crouch, tucked feet, plus jump height, travel and spins on any axis.
##    Your character holds that pose so you can walk the camera round it.
## 3. Play runs the whole combo on your character (slow it down to check).
## 4. Save writes user://combos.json; Claude copies it into the game and
##    hooks the combos to LMB / RMB / the spell button.

signal visibility_changed_by_user(open: bool)

const ComboPose = preload("res://world/combo_pose.gd")
const Style = preload("res://ui/village_theme.gd")
const WIDTH := 460.0
const LEAD := 0.22 # first hit lands this long after the button press
const TAP_TIMEOUT := 1.6

var combos: Array = []
var current := 0
var beat := 0
var recording := false
var _taps: Array[float] = []
var _last_tap := 0.0
var _play_speed := 1.0
var _quiet := false # refreshing the sliders, not Nick moving them

var panel := PanelContainer.new()
var status := Label.new()
var _picker := OptionButton.new()
var _name := LineEdit.new()
var _beats := HBoxContainer.new()
var _type := OptionButton.new()
var _hit := CheckBox.new()
var _at := HSlider.new()
var _at_value := Label.new()
var _record: Button
var _rows := {} # key -> {slider, value}


func _ready() -> void:
	layer = 111
	visible = false
	combos = ComboPose.load_all()
	if combos.is_empty():
		combos.append(_blank("My combo"))
	panel.add_theme_stylebox_override("panel", Style.box(Color("#1c2822f0"), Color("#968667"), 12))
	panel.anchor_bottom = 1.0
	panel.offset_left = 16.0
	panel.offset_right = 16.0 + WIDTH
	panel.offset_top = 16.0
	panel.offset_bottom = -16.0
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var title := Label.new()
	title.text = "Combo Studio"
	title.add_theme_font_override("font", Style.FACE)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Style.GOLD)
	column.add_child(title)
	var note := Label.new()
	note.text = "Record the rhythm, then pose each hit. Your character holds the pose, so you can walk the camera round it. F6 closes."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Style.MUTED)
	column.add_child(note)
	var top := HBoxContainer.new()
	column.add_child(top)
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.item_selected.connect(func(i: int): _select_combo(i))
	top.add_child(_picker)
	_button(top, "New", func(): _add_combo(_blank("Combo %d" % (combos.size() + 1))))
	_button(top, "Copy", func():
		var copy: Dictionary = combos[current].duplicate(true)
		copy.name = str(copy.name) + " copy"
		_add_combo(copy))
	var name_row := HBoxContainer.new()
	column.add_child(name_row)
	_label(name_row, "Name", 60)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_submitted.connect(func(text: String): _rename(text))
	_name.focus_exited.connect(func(): _rename(_name.text))
	name_row.add_child(_name)
	var rhythm := HBoxContainer.new()
	column.add_child(rhythm)
	_record = _button(rhythm, "Record rhythm", _toggle_record, true)
	_button(rhythm, "▶ Play", func(): _play(_play_speed))
	_button(rhythm, "Slow", func(): _play(0.35))
	var speed := HSlider.new()
	speed.min_value = 0.25
	speed.max_value = 1.5
	speed.step = 0.05
	speed.value = 1.0
	speed.focus_mode = Control.FOCUS_NONE
	speed.custom_minimum_size.x = 80
	speed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	speed.tooltip_text = "Play speed"
	speed.value_changed.connect(func(v: float): _play_speed = v)
	rhythm.add_child(speed)
	_heading(column, "Hits")
	var beat_row := HBoxContainer.new()
	column.add_child(beat_row)
	beat_row.add_child(_beats)
	_button(beat_row, "+", _add_beat).tooltip_text = "Add a hit after the selected one"
	_button(beat_row, "−", _remove_beat).tooltip_text = "Remove the selected hit"
	var kind := HBoxContainer.new()
	column.add_child(kind)
	_label(kind, "Move", 60)
	for t in ComboPose.TYPES:
		_type.add_item({"swing": "Swing", "heavy": "Heavy", "spell": "Spell", "dodge": "Dodge"}[t])
	_type.focus_mode = Control.FOCUS_NONE
	_type.item_selected.connect(func(i: int): _set_beat_field("type", ComboPose.TYPES[i]))
	kind.add_child(_type)
	_hit.text = "Hits here"
	_hit.focus_mode = Control.FOCUS_NONE
	_hit.toggled.connect(func(on: bool): _set_beat_field("hit", on))
	kind.add_child(_hit)
	_button(kind, "Copy last pose", _copy_previous)
	var at_row := HBoxContainer.new()
	column.add_child(at_row)
	_label(at_row, "Lands at (s)", 120)
	_at.min_value = 0.0
	_at.max_value = 5.0
	_at.step = 0.01
	_at.focus_mode = Control.FOCUS_NONE
	_at.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_at.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_at.value_changed.connect(func(v: float):
		_at_value.text = "%.2f" % v
		_set_beat_field("at", v))
	at_row.add_child(_at)
	_at_value.custom_minimum_size.x = 46
	at_row.add_child(_at_value)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var sliders := VBoxContainer.new()
	sliders.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sliders)
	for group in ComboPose.PARAMS:
		_heading(sliders, group[0])
		for spec in group[1]:
			_slider_row(sliders, spec)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", Style.GOLD)
	column.add_child(status)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	var save := _button(actions, "Save", save_now, true)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(actions, "Close", func(): toggle(false))
	_refresh_picker()
	_select_combo(0)


func toggle(open := not visible) -> void:
	if open == visible:
		return
	visible = open
	recording = false
	if open:
		_hold_beat()
	else:
		var settler := _settler()
		if settler and settler.combo:
			settler.combo.stop()
	visibility_changed_by_user.emit(open)


func _blank(name: String) -> Dictionary:
	return ComboPose.tidy({"name": name, "beats": [ComboPose.new_beat(LEAD)]})


func _add_combo(item: Dictionary) -> void:
	combos.append(ComboPose.tidy(item))
	_refresh_picker()
	_select_combo(combos.size() - 1)


func _rename(text: String) -> void:
	text = text.strip_edges()
	if text == "" or text == str(combos[current].name):
		return
	combos[current].name = text
	_refresh_picker()


func _refresh_picker() -> void:
	_picker.clear()
	for item in combos:
		_picker.add_item(str(item.name))
	_picker.select(current)


func _select_combo(index: int) -> void:
	current = clampi(index, 0, combos.size() - 1)
	beat = 0
	_picker.select(current)
	_name.text = str(combos[current].name)
	_refresh()


func _beats_of() -> Array:
	return combos[current].beats


func _refresh() -> void:
	for child in _beats.get_children():
		child.queue_free()
	var beats := _beats_of()
	for i in beats.size():
		var b := _button(_beats, str(i + 1), func(): _select_beat(i))
		b.disabled = i == beat
		b.tooltip_text = "%s at %.2f s" % [beats[i].type, float(beats[i].at)]
	if beats.is_empty():
		return
	beat = clampi(beat, 0, beats.size() - 1)
	var b: Dictionary = beats[beat]
	_quiet = true
	_type.select(ComboPose.TYPES.find(b.type))
	_hit.button_pressed = bool(b.hit)
	_at.value = float(b.at)
	_at_value.text = "%.2f" % float(b.at)
	for key in _rows:
		_rows[key].slider.value = float(b.pose[key])
		_rows[key].value.text = _fmt(float(b.pose[key]))
	_quiet = false
	_hold_beat()


func _select_beat(i: int) -> void:
	beat = i
	_refresh()


func _set_beat_field(field: String, value: Variant) -> void:
	if _quiet or _beats_of().is_empty():
		return
	_beats_of()[beat][field] = value
	if field == "at":
		_resort()
	_hold_beat()


func _set_pose(key: String, value: float) -> void:
	if _quiet or _beats_of().is_empty():
		return
	_beats_of()[beat].pose[key] = value
	_rows[key].value.text = _fmt(value)
	_hold_beat()


## Beats stay in time order; the selected one stays selected.
func _resort() -> void:
	var beats := _beats_of()
	var chosen: Dictionary = beats[beat]
	beats.sort_custom(func(a, b): return float(a.at) < float(b.at))
	beat = beats.find(chosen)


func _add_beat() -> void:
	var beats := _beats_of()
	var at := LEAD
	var pose := ComboPose.neutral()
	if not beats.is_empty():
		at = float(beats[beat].at) + 0.3
		pose = (beats[beat].pose as Dictionary).duplicate()
	var fresh := ComboPose.new_beat(at)
	fresh.pose = pose
	beats.insert(beat + 1 if not beats.is_empty() else 0, fresh)
	beat = beats.find(fresh)
	_resort()
	_refresh()


func _remove_beat() -> void:
	var beats := _beats_of()
	if beats.size() <= 1:
		status.text = "A combo needs at least one hit."
		return
	beats.remove_at(beat)
	beat = maxi(beat - 1, 0)
	_refresh()


func _copy_previous() -> void:
	if beat == 0:
		status.text = "This is the first hit; there's no pose before it."
		return
	var beats := _beats_of()
	beats[beat].pose = (beats[beat - 1].pose as Dictionary).duplicate()
	_refresh()


func _toggle_record() -> void:
	recording = not recording
	_taps.clear()
	_record.text = "Stop" if recording else "Record rhythm"
	status.text = "Tap Space (or click the game) once for each hit. Stops on its own after a pause." if recording else ""


func _input(event: InputEvent) -> void:
	if not visible or not recording:
		return
	var tap := false
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		tap = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tap = not panel.get_global_rect().has_point(event.position)
	if tap:
		get_viewport().set_input_as_handled()
		record_tap(Time.get_ticks_msec() / 1000.0)


## One tap of the rhythm (seconds, any clock). Tests call this directly.
func record_tap(now: float) -> void:
	_taps.append(now)
	_last_tap = now
	status.text = "%d hit%s…" % [_taps.size(), "" if _taps.size() == 1 else "s"]


func _process(_delta: float) -> void:
	if recording and not _taps.is_empty() and Time.get_ticks_msec() / 1000.0 - _last_tap > TAP_TIMEOUT:
		finish_recording()


## Turn the taps into beats. Existing poses are kept in order; new hits copy
## the last pose so there's always something to start from.
func finish_recording() -> void:
	recording = false
	_record.text = "Record rhythm"
	if _taps.is_empty():
		return
	var beats := _beats_of()
	var out := []
	for i in _taps.size():
		var b: Dictionary = beats[i].duplicate(true) if i < beats.size() else ComboPose.new_beat(0.0)
		if i >= beats.size() and not out.is_empty():
			b.pose = (out[-1].pose as Dictionary).duplicate()
		b.at = snappedf(LEAD + _taps[i] - _taps[0], 0.01)
		out.append(b)
	combos[current].beats = out
	beat = 0
	status.text = "Got %d hits. Now pose each one." % out.size()
	_taps.clear()
	_refresh()


func _play(speed: float) -> void:
	var settler := _settler()
	if not settler or not settler.combo:
		status.text = "Your character isn't in the world yet."
		return
	settler.combo.body_travel = false
	settler.combo.play(combos[current], speed)
	await get_tree().create_timer(ComboPose.length_of(combos[current]) / maxf(speed, 0.05) + 0.6).timeout
	if visible and not settler.combo.playing:
		_hold_beat()


func _hold_beat() -> void:
	if not visible or _beats_of().is_empty():
		return
	var settler := _settler()
	if settler and settler.combo and not settler.combo.playing:
		settler.combo.body_travel = false
		settler.combo.hold(combos[current], float(_beats_of()[beat].at))


func save_now() -> void:
	var path := ComboPose.save_all(combos)
	status.text = "Saved %d combos. Tell Claude when you're happy with them." % combos.size() if path != "" else "Couldn't save."


func _settler() -> Node:
	if not is_inside_tree():
		return null
	var body := get_tree().get_first_node_in_group("local_player")
	return body.get_node_or_null("Settler") if body else null


func _fmt(v: float) -> String:
	return "%.2f" % v if absf(v) < 10.0 and v != roundf(v) else str(int(roundf(v)))


func _slider_row(parent: Node, spec: Array) -> void:
	var row := HBoxContainer.new()
	_label(row, spec[1], 190)
	var slider := HSlider.new()
	slider.min_value = spec[2]
	slider.max_value = spec[3]
	slider.step = spec[4]
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value := Label.new()
	value.custom_minimum_size.x = 46
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.add_theme_font_size_override("font_size", 14)
	row.add_child(value)
	var key: String = spec[0]
	_rows[key] = {"slider": slider, "value": value}
	slider.value_changed.connect(func(v: float): _set_pose(key, v))
	parent.add_child(row)


func _label(parent: Node, text: String, width: float) -> void:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 14)
	parent.add_child(label)


func _heading(parent: Node, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Style.GOLD)
	label.add_theme_font_size_override("font_size", 17)
	parent.add_child(label)


func _button(parent: Node, text: String, action: Callable, primary := false) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	Style.button(node, primary)
	node.add_theme_font_size_override("font_size", 16)
	node.pressed.connect(action)
	parent.add_child(node)
	return node
