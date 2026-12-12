extends CanvasLayer

const Gear = preload("res://world/gear.gd")
const Bench = preload("res://ui/forge_bench.gd")
const GOLD := Color("f4cc85")
const CREAM := Color("fff3d9")
const MINT := Color("89d9b8")
signal closed
var swords := OptionButton.new()
var rows := {}
var player: Node


func _style(color: Color, radius := 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	return box


func _label(parent: Control, words: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _ready() -> void:
	hide()
	layer = 12
	var shade := ColorRect.new()
	shade.color = Color("07181d70")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var paper := _style(Color("172d32fa"), 16)
	paper.set_border_width_all(2)
	paper.border_color = GOLD.darkened(0.25)
	paper.content_margin_left = 26
	paper.content_margin_right = 26
	paper.content_margin_top = 20
	paper.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", paper)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	stack.custom_minimum_size.x = 410
	stack.add_theme_constant_override("separation", 8)
	_label(stack, "THE HEARTH    /    EQUIPMENT", 13, GOLD)
	_label(stack, "Weapon rack", 30, CREAM)
	_label(stack, "Choose one weapon. Return here to change it.", 16, CREAM)
	for kind in ["sword", "hammer"]:
		stack.add_child(HSeparator.new())
		var row := HBoxContainer.new()
		stack.add_child(row)
		var title := _label(row, "Sword + shield" if kind == "sword" else "Hammer", 21, CREAM)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var progress := _label(row, "", 15, MINT)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 7
		bar.add_theme_stylebox_override("background", _style(Color("0b191e")))
		bar.add_theme_stylebox_override("fill", _style(MINT))
		stack.add_child(bar)
		var actions := HBoxContainer.new()
		stack.add_child(actions)
		if kind == "sword":
			actions.add_child(swords)
			swords.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			swords.item_selected.connect(func(_i): refresh())
		else:
			var note := _label(actions, "Two-handed   ·   Blocks with hammer", 15, CREAM)
			note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var button := Button.new()
		button.custom_minimum_size = Vector2(104, 38)
		button.add_theme_stylebox_override("normal", _style(Color("87542e")))
		button.pressed.connect(_choose.bind(kind))
		actions.add_child(button)
		rows[kind] = {"label":progress, "bar":bar, "button":button}
	var cancel := Button.new()
	cancel.text = "Close"
	cancel.pressed.connect(close)
	stack.add_child(cancel)


func open(body: Node) -> void:
	player = body
	body.controls_enabled = false
	body.cancel_gather()
	swords.clear()
	for tier in Gear.Forge.tiers():
		_option("Lv %d   %s" % [tier, Gear.Forge.tiers()[tier].name], {"whole":tier})
	var saved := Bench._load()
	if Gear.valid_pick(saved) and not saved.has("whole") and saved != body.gear.pick:
		_option("Forged sword", saved)
	if not body.gear.pick.has("whole"):
		_option("Your forged sword", body.gear.pick)
	refresh()
	show()


func _option(title: String, pick: Dictionary) -> void:
	swords.add_item(title)
	swords.set_item_metadata(swords.item_count - 1, pick)
	if pick == player.gear.pick:
		swords.select(swords.item_count - 1)


func refresh() -> void:
	for kind in rows:
		var row: Dictionary = rows[kind]
		var hits := int(player.gear.hits[kind])
		var level := Gear.level(hits)
		var start := int(Gear.levels[level - 1].hits)
		var capped := level == Gear.levels.size()
		var needed := 1 if capped else int(Gear.levels[level].hits) - start
		row.bar.max_value = needed
		row.bar.value = 1 if capped else hits - start
		row.label.text = "Mastery %d   ·   %s" % [level, "MAX" if capped else "%d / %d" % [hits - start, needed]]
		var equipped: bool = player.gear.kind == kind and (kind == "hammer" or player.gear.pick == swords.get_selected_metadata())
		row.button.text = "Equipped" if equipped else "Equip"
		row.button.disabled = equipped


func _choose(kind: String) -> void:
	NetTransport.select_gear(kind, swords.get_selected_metadata() if kind == "sword" else {})
	close()


func _process(_delta: float) -> void:
	if visible and (not is_instance_valid(player) or player.downed or not Gear.near_rack(player.position)):
		close()


func close() -> void:
	if not visible:
		return
	hide()
	if is_instance_valid(player):
		player.controls_enabled = not player.downed
		player.speaker_input_until = Engine.get_physics_frames() + 1
	player = null
	closed.emit()
