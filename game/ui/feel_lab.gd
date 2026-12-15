extends CanvasLayer
## Feel lab (F7, testing tools only). Live sliders for every movement, dodge,
## stamina, getting-hit and camera number, plus a move picker that swaps the
## clip each action plays. Everything changes while you play; Save writes the
## changed numbers to user://feel_lab.json (kept between launches) and Claude
## copies them into feel.json. See docs/milestones/C1-feel-lab.md.

signal visibility_changed_by_user(open: bool)

const Feel = preload("res://world/feel.gd")
const Style = preload("res://ui/village_theme.gd")
const WIDTH := 430.0

## [group, key, label, min, max, step]
const SECTIONS := [
	["Sword timing", [
		["combat_flow", "buffer", "Input buffer (s)", 0.3, 0.6, 0.01],
		["combat_flow", "light_cancel", "Light delay after contact (s)", 0.0, 0.15, 0.001],
		["combat_flow", "heavy_cancel", "Heavy delay after contact (s)", 0.0, 0.25, 0.001],
		["combat_flow", "assist", "Extra lock-on step (m)", 0.0, 0.75, 0.05],
	]],
	["Moving", [
		["move", "jog_speed", "Jog speed (normal pace)", 2.0, 6.0, 0.1],
		["move", "sprint_speed", "Sprint speed (Shift)", 4.0, 9.0, 0.1],
		["move", "walk_below", "Walk animation below this speed", 0.5, 3.5, 0.1],
		["turn_speed", "", "Turn snappiness", 4.0, 30.0, 0.5],
		["anim_rate", "walk", "Walk legs speed", 0.6, 1.6, 0.05],
		["anim_rate", "jog", "Jog legs speed", 0.6, 1.6, 0.05],
		["anim_rate", "sprint", "Sprint legs speed", 0.6, 1.6, 0.05],
	]],
	["Sidestep (C, or Space in a fight)", [
		["sidestep", "metres", "Distance (m)", 0.5, 4.0, 0.1],
		["sidestep", "seconds", "Time it takes (s)", 0.1, 0.8, 0.01],
		["sidestep", "anim_seconds", "Animation length (s)", 0.2, 1.5, 0.05],
		["sidestep", "safe_seconds", "Can't be hit for (s)", 0.0, 0.8, 0.01],
		["sidestep", "cooldown", "Wait before the next (s)", 0.0, 1.0, 0.02],
		["sidestep", "lift", "Lift off the ground (m)", 0.0, 1.2, 0.02],
		["sidestep", "air_seconds", "Time in the air (s)", 0.1, 1.0, 0.02],
	]],
	["Roll (Shift+Ctrl, or Shift+C)", [
		["roll", "metres", "Distance (m)", 1.0, 7.0, 0.1],
		["roll", "seconds", "Time it takes (s)", 0.2, 1.2, 0.01],
		["roll", "anim_seconds", "Animation length (s)", 0.3, 2.0, 0.05],
		["roll", "safe_seconds", "Can't be hit for (s)", 0.0, 1.0, 0.01],
		["roll", "cooldown", "Wait before the next (s)", 0.0, 1.0, 0.02],
		["roll", "lift", "Lift off the ground (m)", 0.0, 1.2, 0.02],
		["roll", "air_seconds", "Time in the air (s)", 0.1, 1.0, 0.02],
	]],
	["Chopping and mining", [
		["gather", "repeat_seconds", "Time between swings (s)", 0.4, 2.5, 0.05],
		["gather", "chop_seconds", "Chop animation length (s)", 0.4, 2.5, 0.05],
		["gather", "chop_from", "Chop: skip the start (s)", 0.0, 1.2, 0.01],
		["gather", "chop_contact", "Chop: axe lands at (clip s)", 0.2, 2.4, 0.01],
		["gather", "mine_seconds", "Mine animation length (s)", 0.4, 2.5, 0.05],
		["gather", "mine_from", "Mine: skip the start (s)", 0.0, 1.2, 0.01],
		["gather", "mine_contact", "Mine: pick lands at (clip s)", 0.2, 2.4, 0.01],
		["gather", "hitstop_seconds", "Freeze on hit (s)", 0.0, 0.25, 0.01],
		["gather", "shake", "Camera shake on hit", 0.0, 0.4, 0.01],
		["gather", "chips", "Chips per hit", 0.0, 40.0, 1.0],
		["gather", "fall_seconds", "Tree fall time (s)", 0.5, 4.0, 0.1],
		["gather", "rest_seconds", "Fallen tree stays (s)", 0.0, 4.0, 0.1],
	]],
	["Stamina", [
		["stamina", "max", "Stamina bar size", 50.0, 300.0, 5.0],
		["stamina", "refill_per_second", "Refill per second", 5.0, 80.0, 1.0],
		["stamina", "rest_seconds", "Pause before refilling (s)", 0.0, 3.0, 0.1],
		["stamina", "sidestep", "Sidestep cost", 0.0, 40.0, 1.0],
		["stamina", "roll", "Roll cost", 0.0, 50.0, 1.0],
		["stamina", "gather", "Chop/mine swing cost", 0.0, 20.0, 1.0],
	]],
	["Getting hit", [
		["health", "light_seconds", "Light flinch length (s)", 0.1, 1.5, 0.05],
		["health", "heavy_seconds", "Heavy stagger length (s)", 0.2, 2.5, 0.05],
		["health", "down_seconds", "Fall length (s)", 0.8, 5.0, 0.1],
		["health", "get_up_seconds", "Getting up length (s)", 0.8, 6.0, 0.1],
	]],
	["Whisperwood foes", [
		["thornling_lunge", "windup", "Lunge scratch wind-up (s)", 0.2, 1.8, 0.02],
		["thornling_lunge", "recovery", "Lunge scratch recovery (s)", 0.24, 2.4, 0.02],
		["thornling_lunge", "lunge", "Lunge scratch distance (m)", 0.4, 3.0, 0.05],
		["thornling_spin", "windup", "Thorn spin wind-up (s)", 0.2, 1.8, 0.02],
		["thornling_spin", "recovery", "Thorn spin recovery (s)", 0.24, 2.4, 0.02],
		["mossback_swipe", "windup", "Arm swipe wind-up (s)", 0.2, 1.8, 0.02],
		["mossback_swipe", "recovery", "Arm swipe recovery (s)", 0.24, 2.4, 0.02],
		["mossback_slam", "windup", "Ground slam wind-up (s)", 0.2, 1.8, 0.02],
		["mossback_slam", "recovery", "Ground slam recovery (s)", 0.24, 2.4, 0.02],
		["mossback_slam", "radius", "Ground slam radius (m)", 1.5, 5.0, 0.05],
	]],
	["Camera", [
		["camera", "distance", "Distance behind you (m)", 2.5, 9.0, 0.1],
		["camera", "shoulder", "Over the shoulder (m)", -3.0, 3.0, 0.02],
		["camera", "height", "Height (m)", 0.2, 1.4, 0.02],
		["camera", "fov", "Field of view", 45.0, 95.0, 1.0],
	]],
]

## [slot, label, clip name prefixes offered]. "Idle" is the settler's own clip.
const SLOTS := [
	["idle", "Standing still", ["Idle", "IdleB", "Breath"]],
	["walk", "Walk", ["Walk", "Jog"]],
	["jog", "Jog", ["Jog", "Walk", "Sprint"]],
	["sprint", "Sprint", ["Sprint", "Jog"]],
	["sidestep", "Sidestep", ["Sidestep", "Roll"]],
	["roll", "Roll", ["Roll", "Sidestep"]],
	["hit_light", "Light hit", ["Hit"]],
	["hit_heavy", "Heavy hit", ["Hit"]],
	["fall", "Falling down", ["random", "Down"]],
	["get_up", "Getting up (from the back)", ["GetUp"]],
	["get_up_front", "Getting up (from the knees)", ["GetUp"]],
	["chop", "Chopping a tree", ["two_hand", "ChopSide", "Chop", "HammerSwing", "MineDown"]],
	["mine", "Mining a rock", ["two_hand", "MineDown", "HammerSwing", "ChopSide", "Chop"]],
]
const NAMES := {
	"Idle": "Idle", "move/IdleB": "Idle B", "move/Breath": "Catching breath",
	"move/HitLight": "Flinch", "move/HitLightB": "Flinch B", "move/HitHeavy": "Doubled over",
	"move/Down1": "Slow fall back", "move/Down2": "Knocked off feet", "move/Down3": "Crumple to knees",
	"move/Down4": "Fall 4", "move/Down5": "Fall 5",
	"move/GetUp": "Stand up", "move/GetUpFront": "Stand up from knees",
	"move/GetUpB": "Stand up B", "move/GetUpC": "Stand up C",
	"random": "Random (all 3 falls)",
	"two_hand": "Two-hand swing (made for us)",
	"move/ChopSide": "Side chop", "move/Chop": "Charged chop (kneels)",
	"move/MineDown": "Overhead strike", "move/HammerSwing": "Hammer smash",
}

var panel := PanelContainer.new()
var status := Label.new()
var _feel_page := VBoxContainer.new()
var _moves_page := VBoxContainer.new()
var _rows := {} # "group/key" -> {slider, value, label, reset, spec}
var _pickers := {} # slot -> Label
var _tab_feel: Button
var _tab_moves: Button


func _ready() -> void:
	layer = 110
	visible = false
	panel.add_theme_stylebox_override("panel", Style.box(Color("#1c2822f0"), Color("#968667"), 12))
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -WIDTH - 16.0
	panel.offset_right = -16.0
	panel.offset_top = 16.0
	panel.offset_bottom = -16.0
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var title := Label.new()
	title.text = "Feel lab"
	title.add_theme_font_override("font", Style.FACE)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Style.GOLD)
	column.add_child(title)
	var note := Label.new()
	note.text = "Changes work right away. Keep moving (WASD, Shift+Ctrl or C to dodge) while you tune. F7 closes."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Style.MUTED)
	column.add_child(note)
	var tabs := HBoxContainer.new()
	column.add_child(tabs)
	_tab_feel = _button(tabs, "Feel", func(): _show_page(true))
	_tab_moves = _button(tabs, "Moves", func(): _show_page(false))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages)
	for page in [_feel_page, _moves_page]:
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 4)
		pages.add_child(page)
	_build_feel()
	_build_moves()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", Style.GOLD)
	column.add_child(status)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	var save := _button(actions, "Save", save_now, true)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(actions, "Reset all", reset_all)
	_button(actions, "Close", func(): toggle(false))
	_show_page(true)


func toggle(open := not visible) -> void:
	if open == visible:
		return
	visible = open
	if open:
		refresh()
		status.text = _changed_summary()
	visibility_changed_by_user.emit(open)


func _button(parent: Node, text: String, action: Callable, primary := false) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE # Space and WASD keep moving the player
	Style.button(node, primary)
	node.add_theme_font_size_override("font_size", 16)
	node.pressed.connect(action)
	parent.add_child(node)
	return node


func _heading(parent: Node, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Style.GOLD)
	label.add_theme_font_size_override("font_size", 17)
	parent.add_child(label)


func _show_page(feel: bool) -> void:
	_feel_page.visible = feel
	_moves_page.visible = not feel
	_tab_feel.disabled = feel
	_tab_moves.disabled = not feel


func _story_jump(day: int) -> void:
	NetTransport.Days.shortcut(NetTransport,"jump",day+1)

func _build_feel() -> void:
	_heading(_feel_page,"Story days · host")
	var story := HBoxContainer.new()
	_feel_page.add_child(story)
	for pair in [["Finish mission","finish"],["Dusk","dusk"],["Morning","morning"]]:
		_button(story,pair[0],NetTransport.Days.shortcut.bind(NetTransport,pair[1]))
	_button(_feel_page,"Toggle story gates",NetTransport.Days.shortcut.bind(NetTransport,"gates"))
	_button(_feel_page,"Old Stump preview",NetTransport.critters.preview_stump)
	var jump := MenuButton.new()
	jump.text = "Jump to chapter"
	for day in range(1, NetTransport.Days.chapters.size()+2):
		jump.get_popup().add_item(str(day))
	jump.get_popup().index_pressed.connect(_story_jump)
	_feel_page.add_child(jump)
	for section in SECTIONS:
		_heading(_feel_page, section[0])
		for spec in section[1]:
			var row := HBoxContainer.new()
			var label := Label.new()
			label.text = spec[2]
			label.custom_minimum_size.x = 190
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.add_theme_font_size_override("font_size", 14)
			row.add_child(label)
			var slider := HSlider.new()
			slider.min_value = spec[3]
			slider.max_value = spec[4]
			slider.step = spec[5]
			slider.focus_mode = Control.FOCUS_NONE
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(slider)
			var value := Label.new()
			value.custom_minimum_size.x = 46
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			value.add_theme_font_size_override("font_size", 14)
			row.add_child(value)
			var reset := Button.new()
			reset.text = "↺"
			reset.tooltip_text = "Back to the game's value"
			reset.focus_mode = Control.FOCUS_NONE
			reset.flat = true
			row.add_child(reset)
			var id := "%s/%s" % [spec[0], spec[1]]
			_rows[id] = {"slider": slider, "value": value, "label": label, "reset": reset, "spec": spec}
			slider.value_changed.connect(func(v: float): set_number(spec[0], spec[1], v))
			reset.pressed.connect(func():
				Feel.set_value(spec[0], spec[1], Feel.default_value(spec[0], spec[1]))
				refresh()
				status.text = _changed_summary())
			_feel_page.add_child(row)
		if section[0] == "Getting hit":
			var hits := HBoxContainer.new()
			_button(hits, "Hit me: light", func(): _test_hit("light"))
			_button(hits, "Heavy", func(): _test_hit("heavy"))
			_button(hits, "Knock me down", func(): _test_hit("down"))
			_button(hits, "Drop a red box", func(): if NetTransport.combat: NetTransport.combat.testing_red_box())
			_feel_page.add_child(hits)


func _build_moves() -> void:
	var help := Label.new()
	help.text = "Pick the animation each action plays. Arrows flip through the choices and play it on you."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 14)
	help.add_theme_color_override("font_color", Style.MUTED)
	_moves_page.add_child(help)
	for entry in SLOTS:
		var slot: String = entry[0]
		_heading(_moves_page, entry[1])
		var row := HBoxContainer.new()
		_button(row, "◀", func(): pick(slot, -1))
		var name := Label.new()
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.clip_text = true
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.add_theme_font_size_override("font_size", 15)
		row.add_child(name)
		_button(row, "▶", func(): pick(slot, 1))
		_button(row, "Watch", func(): preview(slot))
		_pickers[slot] = name
		_moves_page.add_child(row)


## Every clip the local settler can play for a slot, the game's default first.
func choices(slot: String) -> Array[String]:
	var prefixes: Array = []
	for entry in SLOTS:
		if entry[0] == slot:
			prefixes = entry[2]
	var found: Array[String] = []
	var settler := _settler()
	var names: Array[String] = []
	if settler:
		for clip in settler.animation.get_animation_list():
			names.append(String(clip))
	else:
		for clip in preload("res://characters/player_clips.res").get_animation_list():
			names.append("move/" + String(clip))
		names.append("Idle")
	for prefix in prefixes:
		if prefix == "random" or prefix == "two_hand":
			found.append(prefix)
			continue
		var group: Array[String] = []
		for clip in names:
			var bare := clip.trim_prefix("move/")
			if (bare == prefix or (bare.begins_with(prefix) and bare.length() <= prefix.length() + 6)) and bare != "SprintStop" and not found.has(clip):
				if clip.begins_with("move/") or clip == "Idle":
					group.append(clip)
		group.sort()
		found.append_array(group)
	var default := String(Feel.default_value("clips", slot))
	if found.has(default):
		found.erase(default)
		found.push_front(default)
	return found


func pick(slot: String, step: int) -> void:
	var options := choices(slot)
	if options.is_empty():
		return
	var at := options.find(String(Feel.get_value("clips", slot)))
	var next: String = options[posmod(at + step, options.size())]
	Feel.set_value("clips", slot, next)
	refresh()
	status.text = _changed_summary()
	preview(slot)


func preview(slot: String) -> void:
	var settler := _settler()
	if not settler:
		return
	var clip := String(Feel.get_value("clips", slot))
	if clip == "two_hand":
		var player := settler.get_parent()
		if player and player.has_method("play_gather"):
			player.play_gather("stone_pick" if slot == "mine" else "stone_axe", player.global_position - player.global_transform.basis.z * 2.0)
		return
	if clip == "random":
		clip = "move/Down1"
	if not settler.has_clip(StringName(clip)):
		return
	var length: float = settler.animation.get_animation(clip).length
	if slot in ["walk", "jog", "sprint", "idle"]:
		length = maxf(length, 2.0)
	settler.play_action(StringName(clip), length)
	if slot in ["walk", "jog", "sprint", "idle"]:
		settler.animation.speed_scale = 1.0


func set_number(group: String, key: String, value: float) -> void:
	var current: Variant = Feel.get_value(group, key)
	if (current is float or current is int) and is_equal_approx(float(current), value):
		return
	Feel.set_value(group, key, int(value) if current is int else value)
	_show_row("%s/%s" % [group, key])
	status.text = _changed_summary()


func refresh() -> void:
	for id in _rows:
		_show_row(id)
	for slot in _pickers:
		var clip := String(Feel.get_value("clips", slot))
		var text := _clip_name(clip)
		if clip == String(Feel.default_value("clips", slot)):
			text += " (game's)"
		_pickers[slot].text = text
		_pickers[slot].add_theme_color_override("font_color", Style.GOLD if Feel.is_changed("clips", slot) else Style.CREAM)


func _show_row(id: String) -> void:
	var row: Dictionary = _rows[id]
	var spec: Array = row.spec
	var current := Feel.number(spec[0], spec[1])
	row.slider.set_value_no_signal(current)
	var digits := 0 if spec[5] >= 1.0 else (1 if spec[5] >= 0.1 else 2)
	row.value.text = String.num(current, digits)
	var changed := Feel.is_changed(spec[0], spec[1])
	row.label.add_theme_color_override("font_color", Style.GOLD if changed else Style.CREAM)
	row.value.add_theme_color_override("font_color", Style.GOLD if changed else Style.CREAM)
	row.reset.visible = changed


func _clip_name(clip: String) -> String:
	if NAMES.has(clip):
		return NAMES[clip]
	var bare := clip.trim_prefix("move/")
	var last := bare.length() - 1
	if last > 0 and bare[last] >= "A" and bare[last] <= "Z" and bare[last - 1] >= "a":
		return bare.substr(0, last) + " " + bare[last]
	return bare


func _changed_summary() -> String:
	var count := 0
	for group in Feel.changes():
		var values: Variant = Feel.changes()[group]
		count += values.size() if values is Dictionary else 1
	return "Nothing changed yet." if count == 0 else "%d change%s from the game's values (gold)." % [count, "" if count == 1 else "s"]


func save_now() -> void:
	var path := Feel.save_overrides(str(ProjectSettings.get_setting("application/config/version", "")))
	if path.is_empty():
		status.text = "Couldn't save. Try again?"
		return
	print("FEEL_LAB saved %s %s" % [path, JSON.stringify(Feel.changes())])
	status.text = "Saved! %s Tell Claude \"feel lab saved\" and it becomes the game's default." % _changed_summary()


func reset_all() -> void:
	Feel.reset_all()
	refresh()
	status.text = "Back to the game's values. Save to keep it that way next launch."


func _test_hit(kind: String) -> void:
	if NetTransport.combat:
		NetTransport.combat.testing_hit(kind)


func _settler() -> Node:
	var body := get_tree().get_first_node_in_group("local_player") if is_inside_tree() else null
	return body.get_node_or_null("Settler") if body else null
