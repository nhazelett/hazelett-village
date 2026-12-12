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
## Timing (Nick, 2026-12-12, kept simple on purpose): press "Tap it", the
## combo plays, click where each hit should land. The hits move to your clicks
## and it plays back. Repeat until it feels right, then Save. The timeline just
## shows where the hits are (you can also drag them). Save also writes
## user://combo_timing/<combo>.json for Chat.

signal visibility_changed_by_user(open: bool)

const ComboPose = preload("res://world/combo_pose.gd")
const Timeline = preload("res://ui/combo_timeline.gd")
const SwordPlay = preload("res://world/sword_play.gd")
const TIMING_DIR := "user://combo_timing"
const Style = preload("res://ui/village_theme.gd")
const WIDTH := 460.0
const LEAD := 0.22 # first hit lands this long after the button press
const TAP_TIMEOUT := 1.6

var combos: Array = []
var current := 0
var beat := 0
var recording := false
var _taps: Array[float] = []
var _tap_types: Array[String] = [] # per tap while recording: swing / heavy / spell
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
var timeline := Timeline.new()
var _take: Button
var _tapping := false
var _take_start := 0.0
var _flash := ColorRect.new()
var _tick := AudioStreamPlayer.new()
var _last_play_time := -1.0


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
	_take = _button(rhythm, "Tap it", _toggle_take)
	_take.tooltip_text = "The combo plays: click (or press Space) where each hit should land"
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
	_heading(column, "Timing")
	column.add_child(timeline)
	timeline.beat_picked.connect(func(i: int): _select_beat(i))
	timeline.beat_moved.connect(_drag_beat)
	timeline.cancel_moved.connect(func(t: float): _set_timing("cancel_after", t))
	timeline.recover_moved.connect(func(t: float): _set_timing("recover", t))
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
	_flash.color = Color(1.0, 0.9, 0.6, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_flash)
	move_child(_flash, 0)
	_tick.stream = _tick_sound()
	_tick.volume_db = -6.0
	add_child(_tick)
	_refresh_picker()
	_select_combo(0)


func toggle(open := not visible) -> void:
	if open == visible:
		return
	visible = open
	recording = false
	_tapping = false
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
	timeline.show_combo(combos[current], beat)
	if beats.is_empty():
		return
	beat = clampi(beat, 0, beats.size() - 1)
	timeline.show_combo(combos[current], beat)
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
	_tap_types.clear()
	_record.text = "Recording… tap Space" if recording else "Record rhythm"
	status.text = "Tap once for each hit: Space or left click = swing, right click = heavy, side mouse button or Q = spell. Your first tap is the start of the combo, so take your time. Stops on its own after a pause." if recording else ""


func _input(event: InputEvent) -> void:
	if not visible or (not recording and not _tapping):
		return
	# Record rhythm uses the real buttons: Space or left click = swing,
	# right click = heavy, the spell button (side mouse button or Q) = spell.
	var kind := ""
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		kind = "swing"
	elif event is InputEventMouseButton and event.pressed and not panel.get_global_rect().has_point(event.position):
		kind = {MOUSE_BUTTON_LEFT: "swing", MOUSE_BUTTON_RIGHT: "heavy"}.get(event.button_index, "")
	if kind == "" and event.is_pressed() and not event.is_echo() and InputMap.has_action("spell") and event.is_action("spell"):
		kind = "spell"
	if kind != "":
		get_viewport().set_input_as_handled()
		if _tapping:
			take_tap(Time.get_ticks_msec() / 1000.0)
		else:
			record_tap(Time.get_ticks_msec() / 1000.0, kind)


## One tap of the rhythm (seconds, any clock). Tests call this directly.
func record_tap(now: float, kind := "swing") -> void:
	_taps.append(now)
	_tap_types.append(kind)
	_last_tap = now
	status.text = "%d hit%s…" % [_taps.size(), "" if _taps.size() == 1 else "s"]
	_record.text = "Recording… %d hit%s" % [_taps.size(), "" if _taps.size() == 1 else "s"]
	status.text += "  " + " ".join(_tap_types.map(func(t): return {"swing": "swing", "heavy": "HEAVY", "spell": "SPELL"}[t]))


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if recording and not _taps.is_empty() and now - _last_tap > TAP_TIMEOUT:
		finish_recording()
	if _tapping and now - _take_start > ComboPose.length_of(combos[current]) + 0.8:
		finish_take()
	_flash.color.a = maxf(_flash.color.a - delta * 3.0, 0.0)
	var settler := _settler() if visible else null
	if settler and settler.combo and settler.combo.playing:
		var t: float = settler.combo.time
		for b: Dictionary in _beats_of():
			if bool(b.hit) and _last_play_time < float(b.at) and t >= float(b.at):
				_flash.color.a = 0.18
				_tick.play()
		_last_play_time = t
		timeline.set_playhead(t)
	elif timeline.playhead >= 0.0:
		_last_play_time = -1.0
		timeline.set_playhead(-1.0)


## "Tap it": the combo plays from the press, so each click lands where you
## want that hit. When it ends, the hits move to the clicks and it plays back.
func _toggle_take() -> void:
	if _tapping:
		finish_take()
		return
	start_take(Time.get_ticks_msec() / 1000.0)


func start_take(now: float) -> void:
	_tapping = true
	_taps.clear()
	_take.text = "Stop"
	_take_start = now
	status.text = "Click (or press Space) where each hit should land."
	_play(1.0)


func take_tap(now: float) -> void:
	_taps.append(now)
	_last_tap = now
	status.text = "%d tap%s…" % [_taps.size(), "" if _taps.size() == 1 else "s"]


func finish_take() -> void:
	_tapping = false
	_take.text = "Tap it"
	if _taps.is_empty():
		status.text = "No clicks that time. Press Tap it and click while it plays."
		return
	var times := []
	for tap in _taps:
		times.append(snappedf(maxf(tap - _take_start, 0.02), 0.01))
	_taps.clear()
	apply_times(times)
	status.text = "Hits moved to your clicks. Watch it, tap again if it's off, Save when it feels good."
	_play(1.0)


## Put the hits at these times (in order). Extra clicks add hits.
func apply_times(times: Array) -> void:
	var beats := _beats_of()
	var hits := []
	for i in beats.size():
		if bool(beats[i].hit):
			hits.append(i)
	for i in times.size():
		if i < hits.size():
			beats[hits[i]].at = times[i]
		else:
			var b: Dictionary = ComboPose.new_beat(times[i])
			b.pose = (beats[-1].pose as Dictionary).duplicate()
			beats.append(b)
	beats.sort_custom(func(a, b): return float(a.at) < float(b.at))
	_refresh()


func _drag_beat(index: int, at: float) -> void:
	var beats := _beats_of()
	if index < 0 or index >= beats.size():
		return
	beat = index
	beats[index].at = at
	_resort()
	timeline._drag_index = beat
	_refresh()


func _set_timing(field: String, value: float) -> void:
	combos[current][field] = snappedf(value, 0.01)
	_refresh()


## A short wooden tick for each hit during Play, made here so it needs no file.
static func _tick_sound() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	var frames := int(rate * 0.05)
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / rate
		var v := sin(TAU * 1250.0 * t) * exp(-t * 90.0) + sin(TAU * 420.0 * t) * exp(-t * 60.0) * 0.6
		data.encode_s16(i * 2, int(clampf(v * 0.6, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


## Turn the taps into beats. Existing poses are kept in order; new hits copy
## the last pose so there's always something to start from.
func finish_recording() -> void:
	recording = false
	_record.text = "Got %d hit%s! Record again" % [_taps.size(), "" if _taps.size() == 1 else "s"] if not _taps.is_empty() else "Record rhythm"
	if _taps.is_empty():
		return
	var beats := _beats_of()
	var out := []
	for i in _taps.size():
		var b: Dictionary = beats[i].duplicate(true) if i < beats.size() else ComboPose.new_beat(0.0)
		if i >= beats.size() and not out.is_empty():
			b.pose = (out[-1].pose as Dictionary).duplicate()
		b.at = snappedf(LEAD + _taps[i] - _taps[0], 0.01)
		if i < _tap_types.size():
			b.type = _tap_types[i]
			b.hit = true
		out.append(b)
	combos[current].beats = out
	beat = 0
	status.text = "Got %d hits: %s. Play to feel it, Save when it's right (posing is optional)." % [out.size(), ", ".join(out.map(func(x): return str(x.type)))]
	_taps.clear()
	_tap_types.clear()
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
	var timing := save_timing(combos[current])
	SwordPlay.reload() # new timing is live on the buttons right away
	status.text = "Saved %d combos and the timing for Chat. Tell Claude when you're happy with them." % combos.size() if path != "" and timing != "" else "Couldn't save."


## The hand-off for Chat: hit times, gaps, cancel point and recovery,
## plus a picture of the timeline (on Nick's PC: %APPDATA%/Godot/app_userdata/
## Hazelett Village/combo_timing/).
func save_timing(item: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(TIMING_DIR)
	var safe := str(item.name).to_lower().replace(" ", "_").validate_filename()
	var hits := []
	var gaps := []
	var previous := -1.0
	for b: Dictionary in item.beats:
		if bool(b.hit):
			hits.append({"at": float(b.at), "type": b.type})
			if previous >= 0.0:
				gaps.append(snappedf(float(b.at) - previous, 0.01))
			previous = float(b.at)
	var sheet := {
		"combo": item.name,
		"first_hit_after_press": float(item.beats[0].at) if not item.beats.is_empty() else 0.0,
		"hits": hits,
		"gaps_between_hits": gaps,
		"cancel_after": Timeline.cancel_point(item),
		"recover": float(item.get("recover", 0.45)),
		"total": ComboPose.length_of(item),
		"saved": Time.get_datetime_string_from_system(),
	}
	var path := TIMING_DIR.path_join(safe + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return ""
	file.store_string(JSON.stringify(sheet, "\t"))
	file.close()
	if timeline.is_visible_in_tree() and DisplayServer.get_name() != "headless":
		var shot := get_viewport().get_texture().get_image()
		var area := Rect2i(timeline.get_global_rect())
		if Rect2i(Vector2i.ZERO, shot.get_size()).encloses(area) and area.size.x > 0 and area.size.y > 0:
			shot.get_region(area).save_png(TIMING_DIR.path_join(safe + ".png"))
	return ProjectSettings.globalize_path(path)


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
