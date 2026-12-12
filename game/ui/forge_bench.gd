extends CanvasLayer
## Forge bench (F12, testing tools only). Try Nick's swords before the real
## Blacksmith exists: hold any whole sword (levels 1 to 150), or mix a blade,
## guard, grip and pommel from different swords (sword_forge.gd) and swing it.
## Only the look changes for now: damage, reach and parts stats come with the
## Blacksmith (docs/milestones/C4d-forge-bench.md). The pick is kept in
## user://forge_bench.json between launches.

signal visibility_changed_by_user(open: bool)

const Forge = preload("res://world/sword_forge.gd")
const Style = preload("res://ui/village_theme.gd")
const SAVE := "user://forge_bench.json"
const WIDTH := 400.0
const PART_NAMES := {"blade": "Blade", "guard": "Guard", "grip": "Grip", "pommel": "Pommel"}

var panel := PanelContainer.new()
var status := Label.new()
var whole := OptionButton.new()
var parts := {} # part -> OptionButton
var preview := SubViewport.new()
var _spin := Node3D.new()
var _shown: Node3D
var _levels: Array[int] = []
var pick := {} # what the bench shows now (same shape as SettlerVisual.sword_pick)
var _pending: Variant = null # saved pick waiting for the player to spawn


func _ready() -> void:
	layer = 110
	visible = false
	for tier: int in Forge.tiers().keys():
		_levels.append(tier)
	_levels.sort()
	panel.add_theme_stylebox_override("panel", Style.box(Color("#1c2822f0"), Color("#968667"), 12))
	panel.offset_left = 16.0
	panel.offset_top = 16.0
	panel.offset_right = 16.0 + WIDTH
	panel.anchor_bottom = 1.0
	panel.offset_bottom = -16.0
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var title := Label.new()
	title.text = "Forge bench"
	title.add_theme_font_override("font", Style.FACE)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Style.GOLD)
	column.add_child(title)
	var note := Label.new()
	note.text = "Pick a whole sword, or mix parts from different swords. Hold it, then swing (left click) to see it in your hands. Looks only for now. F12 closes."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Style.MUTED)
	column.add_child(note)
	_build_preview(column)
	column.add_child(_row("Whole sword", whole))
	whole.add_item("(mixed parts)")
	for tier in _levels:
		whole.add_item("Level %d  %s" % [tier, Forge.tiers()[tier].name])
	whole.item_selected.connect(_on_whole)
	for part: String in Forge.PARTS:
		var option := OptionButton.new()
		for tier in _levels:
			option.add_item("Level %d  %s" % [tier, Forge.tiers()[tier].name])
		option.item_selected.connect(func(_i): _on_part())
		parts[part] = option
		column.add_child(_row(PART_NAMES[part], option))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", Style.GOLD)
	status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(status)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	var hold := _button(actions, "Hold this sword", equip, true)
	hold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(actions, "Starter sword", starter)
	_button(actions, "Close", func(): toggle(false))
	var saved := _load()
	if saved.is_empty():
		select({"whole": _levels[0]})
	else:
		select(saved)
		_pending = saved


func toggle(open := not visible) -> void:
	if open == visible:
		return
	visible = open
	visibility_changed_by_user.emit(open)


func _process(delta: float) -> void:
	if _pending != null and _settler():
		_apply(_pending)
		_pending = null
	if visible:
		_spin.rotate_object_local(Vector3.UP, delta * 0.8) # turn around the blade's own length


## Show a pick on the bench (doesn't change what the player holds).
func select(new_pick: Dictionary) -> void:
	pick = new_pick.duplicate()
	if pick.has("whole"):
		whole.select(_levels.find(int(pick.whole)) + 1)
		for part: String in Forge.PARTS:
			(parts[part] as OptionButton).select(_levels.find(int(pick.whole)))
	else:
		whole.select(0)
		for part: String in Forge.PARTS:
			(parts[part] as OptionButton).select(_levels.find(int(pick[part])))
	_show()


## Put the bench's sword in the player's hands (and keep it next launch).
func equip() -> void:
	_apply(pick)
	_save(pick)
	var settler := _settler()
	var body := get_tree().get_first_node_in_group("local_player")
	if body and body.get("sword") != null and body.sword.has_method("equip"):
		body.sword.equip("sword") # switch back from the hammer (key 2) if it was out
	if settler:
		settler.arm(4.0)
	status.text = "You're holding it. Swing with left click; it stays until you pick another."


func starter() -> void:
	pick = {}
	_apply({})
	_save({})
	select({"whole": _levels[0]})
	status.text = "Back to the starter sword."


func _apply(p: Dictionary) -> void:
	var settler := _settler()
	if settler and settler.has_method("set_sword"):
		settler.set_sword(p)


func _on_whole(index: int) -> void:
	if index == 0:
		_on_part()
		return
	select({"whole": _levels[index - 1]})


func _on_part() -> void:
	var mix := {}
	for part: String in Forge.PARTS:
		mix[part] = _levels[(parts[part] as OptionButton).selected]
	var same := true
	for part: String in Forge.PARTS:
		same = same and int(mix[part]) == int(mix.blade)
	select({"whole": int(mix.blade)} if same else mix)


func _show() -> void:
	if _shown:
		_shown.queue_free()
	var Visual := preload("res://world/settler_visual.gd")
	var spec := Visual.sword_spec(pick)
	_shown = Visual.tool_mesh(spec)
	_spin.add_child(_shown)
	# Centre the whole sword on the spin axis and fit its length to the frame.
	var length := float(spec.length)
	_shown.scale = Vector3.ONE * (1.5 / maxf(length, 0.5))
	var box := _box(_shown)
	_shown.position = -box.get_center()
	status.text = _describe(spec)


## The sword's bounds in _spin space (works before the first frame).
func _box(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var at: Node = mesh
		while at and at != _spin:
			if at is Node3D:
				t = (at as Node3D).transform * t
			at = at.get_parent()
		var part := t * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


func _describe(spec: Dictionary) -> String:
	if pick.has("whole"):
		return "%s: %.2f m long." % [Forge.tiers()[int(pick.whole)].name, float(spec.length)]
	var bits := PackedStringArray()
	for part: String in Forge.PARTS:
		bits.append("%s from level %d" % [PART_NAMES[part].to_lower(), int(pick[part])])
	return "Your own mix, %.2f m long: %s." % [float(spec.length), ", ".join(bits)]


func _build_preview(column: Control) -> void:
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.custom_minimum_size = Vector2(0, 260)
	column.add_child(frame)
	preview.own_world_3d = true
	preview.transparent_bg = true
	preview.msaa_3d = Viewport.MSAA_4X
	frame.add_child(preview)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 1.5)
	camera.fov = 40.0
	preview.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 35, 0)
	sun.light_energy = 1.6
	preview.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, -140, 0)
	fill.light_energy = 0.6
	preview.add_child(fill)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8a7f6a")
	env.environment.ambient_light_energy = 0.7
	preview.add_child(env)
	# Lay the sword on its side so the long blade fits the wide frame.
	_spin.rotation_degrees.z = 90.0
	var tilt := Node3D.new()
	tilt.rotation_degrees.x = 12.0
	preview.add_child(tilt)
	tilt.add_child(_spin)


func _row(label_text: String, control: Control) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 110
	label.add_theme_color_override("font_color", Style.MUTED)
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.focus_mode = Control.FOCUS_NONE
	row.add_child(control)
	return row


func _button(parent: Node, text: String, action: Callable, primary := false) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	Style.button(node, primary)
	node.add_theme_font_size_override("font_size", 16)
	node.pressed.connect(action)
	parent.add_child(node)
	return node


func _settler() -> Node:
	var body := get_tree().get_first_node_in_group("local_player") if is_inside_tree() else null
	return body.get_node_or_null("Settler") if body else null


static func _load() -> Dictionary:
	if not FileAccess.file_exists(SAVE):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not (data is Dictionary):
		return {}
	var tiers := Forge.tiers()
	var out := {}
	for key: String in (data as Dictionary).keys():
		var tier := int(data[key])
		if not tiers.has(tier) or not (key == "whole" or key in Forge.PARTS):
			return {}
		out[key] = tier
	return out


static func _save(p: Dictionary) -> void:
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(p))
