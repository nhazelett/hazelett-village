extends ColorRect
const Style = preload("res://ui/village_theme.gd")
const Slots = preload("res://network/player_slots.gd")
const COLORS := ["Terracotta","Sky","Sage","Honey","Lilac","Turquoise","Cream","Rose"]
signal card_saved(label: String,shade: int)
signal closed
var creator := preload("res://ui/creator.gd").new()
var page := ""
var selection := 1
var name_field := LineEdit.new()
var frame := PanelContainer.new()
const Art = preload("res://ui/porch/porch_art.gd")
var card := Art.new()
var controls := preload("res://ui/controls_page.gd").new()
var settings := VBoxContainer.new()
var heading := Label.new()
var swatches := []
var color_name := Label.new()
var inputs := {}
var indicators := {}
var apply_card: Button
var card_actions := HBoxContainer.new()
var _original_name := ""
var _return_to_settings := false
var _loading := false
var testing_unlock: Button
var testing_options := VBoxContainer.new()
var world_options := VBoxContainer.new()
var drop_toggle := CheckButton.new()

func _ready() -> void:
	color = Color("#0e1613ae")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(frame)
	add_child(creator)
	creator.hide()
	frame.add_theme_stylebox_override("panel",Style.box(Color("#202d26"),Color("#968667"),13))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Settings can scroll independently of the scaled fitting room.
	var stack := VBoxContainer.new()
	frame.add_child(stack)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(scroll)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",10)
	scroll.add_child(column)
	heading.add_theme_font_override("font",Style.FACE)
	heading.add_theme_font_size_override("font_size",40)
	heading.modulate = Style.GOLD
	column.add_child(heading)
	column.add_child(settings)
	settings.add_theme_constant_override("separation",9)
	column.add_child(controls)
	controls.add_theme_constant_override("separation",9)
	creator.add_child(card)
	creator.panel = card
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.size = Vector2(384,696)
	_make_card()
	_make_settings()
	controls.hide()
	controls.back_requested.connect(open_settings)
	resized.connect(_layout)
	hide()

func _layout() -> void:
	frame.visible = page in ["settings","controls"]
	creator.visible = page=="card"
	if creator.visible:
		creator.position = Vector2.ZERO
		creator.size = size
		creator._layout()
		return
	var width := minf(460,size.x-22)
	var settings_height := heading.get_combined_minimum_size().y+settings.get_combined_minimum_size().y+30
	var height := minf(maxf(495,settings_height) if page=="settings" else 650,size.y-26)
	frame.position = ((size-Vector2(width,height))*.5).floor()
	frame.size = Vector2(width,height)

func label(parent: Control,words: String) -> Label:
	var value := Label.new()
	value.text = words
	value.modulate = Style.CREAM
	parent.add_child(value)
	return value

func button(parent: Control,words: String,action: Callable,primary := false) -> Button:
	var node := Button.new()
	node.text = words
	Style.button(node,primary)
	node.pressed.connect(action)
	parent.add_child(node)
	return node

func _make_card() -> void:
	var title := label(card,"Make your settler")
	title.modulate = Color.WHITE
	Art.text_theme(title,33,Art.CREAM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(22,14)
	title.size = Vector2(340,43)
	var caption := label(card,"Name")
	caption.modulate = Color.WHITE
	Art.text_theme(caption)
	caption.position = Vector2(32,97)
	name_field.position = Vector2(111,89)
	name_field.size = Vector2(241,42)
	name_field.add_theme_stylebox_override("normal", Art.box(Color("ffeac2"),Color("b37e49")))
	name_field.add_theme_stylebox_override("focus",Art.box(Color.TRANSPARENT,Art.PINE,5,2))
	for key in ["font_color","caret_color","font_placeholder_color"]:
		name_field.add_theme_color_override(key,Art.INK)
	name_field.add_theme_color_override("selection_color",Art.PINE)
	name_field.add_theme_color_override("font_selected_color",Art.CREAM)
	name_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(name_field)
	name_field.name = "PlayerName"
	name_field.owner = owner
	name_field.unique_name_in_owner = true
	name_field.max_length = 24
	name_field.placeholder_text = "Enter your name"
	name_field.custom_minimum_size.y = 42
	name_field.add_theme_font_size_override("font_size",20)
	name_field.text_changed.connect(func(value): apply_card.disabled = value.strip_edges().is_empty())
	card.add_child(color_name)
	color_name.position = Vector2(32,133)
	Art.text_theme(color_name,17)
	var grid := GridContainer.new()
	grid.position = Vector2(32,160)
	grid.size = Vector2(320,36)
	grid.columns = 8
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",7)
	card.add_child(grid)
	for i in Slots.count():
		var swatch := Button.new()
		swatch.tooltip_text = COLORS[i]
		swatch.accessibility_name = COLORS[i]
		swatch.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swatch.custom_minimum_size.y = 36
		swatch.pressed.connect(_select.bind(i+1))
		grid.add_child(swatch)
		swatches.append(swatch)
	card.add_child(creator.controls)
	creator.controls.position = Vector2(32,210)
	creator.controls.size = Vector2(320,390)
	card.add_child(card_actions)
	card_actions.position = Vector2(27,626)
	card_actions.size = Vector2(330,49)
	card_actions.add_theme_constant_override("separation",7)
	var cancel := button(card_actions,"Back",back)
	Art.button(cancel,false,true,17)
	cancel.custom_minimum_size = Vector2(73,47)
	var shuffle := button(card_actions,"Random",creator.randomize_look)
	Art.button(shuffle,false,true,17)
	shuffle.custom_minimum_size = Vector2(95,47)
	apply_card = button(card_actions,"Ready",_save_card)
	Art.button(apply_card,true,false,25)
	apply_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_field.text_submitted.connect(func(_s): _save_card())

func _select(shade: int) -> void:
	selection = clampi(shade,1,Slots.count())
	creator.shade = selection
	creator.dirty = true
	color_name.text = "Your color   ·   "+COLORS[selection-1]
	for i in swatches.size():
		Art.swatch(swatches[i],Slots.color_for(i+1),i+1==selection)

func open_card(shade: int,from_settings := false) -> void:
	controls.hide()
	_original_name = name_field.text
	_return_to_settings = from_settings
	page = "card"
	heading.text = "Make your settler"
	var body := get_tree().get_first_node_in_group("local_player")
	creator.begin(body.look if body else Preferences.card_look(),shade)
	settings.hide()
	card.show()
	_select(shade)
	apply_card.disabled = name_field.text.strip_edges().is_empty()
	show()
	_layout()
	name_field.grab_focus()
	name_field.select_all()

func _save_card() -> void:
	var player_name := name_field.text.strip_edges()
	if player_name.is_empty():
		return
	name_field.text = player_name
	card_saved.emit(player_name,selection)
	if _return_to_settings:
		open_settings()
	else:
		close_panel()

func open_controls() -> void:
	page = "controls"
	heading.text = "Controls"
	card.hide()
	settings.hide()
	controls.refresh()
	controls.show()
	show()
	_layout()
	controls.get_child(1).get_child(0).grab_focus()

func _make_settings() -> void:
	button(settings,"Edit player card",func(): open_card(Preferences.requested_color if Preferences.requested_color > 0 else SessionLog.arguments.instance,true))
	button(settings,"Controls",open_controls)
	for item in [["sensitivity","Mouse sensitivity"],["invert_y","Invert mouse Y"],["master","Master volume"],
			["music","Music"],["effects","Effects"],["fullscreen","Fullscreen"],["hint","Show controls hint"]]:
		var key: String = item[0]
		var row := HBoxContainer.new()
		settings.add_child(row)
		var caption := label(row,item[1])
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if Preferences.DEFAULTS[key] is bool:
			var toggle := CheckButton.new()
			toggle.accessibility_name = item[1]
			row.add_child(toggle)
			toggle.toggled.connect(func(on): _change(key,on))
			inputs[key] = toggle
		else:
			var slider := HSlider.new()
			slider.accessibility_name = item[1]
			slider.custom_minimum_size = Vector2(132,32)
			slider.min_value = .25 if key=="sensitivity" else 0.0
			slider.max_value = 3.0 if key=="sensitivity" else 1.0
			slider.step = .05
			row.add_child(slider)
			indicators[key] = label(row,"")
			indicators[key].custom_minimum_size.x = 51
			indicators[key].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			slider.value_changed.connect(func(value): _change(key,value))
			inputs[key] = slider
	settings.add_child(world_options)
	var world_label := label(world_options,"World")
	world_label.modulate = Style.GOLD
	drop_toggle.text = "Drop collected items when defeated"
	drop_toggle.accessibility_name = drop_toggle.text
	drop_toggle.toggled.connect(func(on): NetTransport.combat.set_drop_collected(on))
	world_options.add_child(drop_toggle)
	var testing_label := label(settings,"Testing")
	testing_label.modulate = Style.GOLD
	testing_unlock = button(settings,"Unlock testing tools",func():
		Preferences.set_option("testing_unlocked",true)
		_testing_settings())
	settings.add_child(testing_options)
	var godmode := CheckButton.new()
	godmode.text = "Can't be defeated"
	godmode.accessibility_name = godmode.text
	godmode.toggled.connect(func(on): _change("invulnerable",on))
	testing_options.add_child(godmode)
	inputs["invulnerable"] = godmode
	var hint := label(testing_options,"F9 · Take a test hit\nF7 · Feel lab: tune movement, dodges, camera, pick moves\nF6 · Combo Studio: time hits and pose them")
	hint.modulate = Style.MUTED
	var critter_hint := label(testing_options,"F10 · Hit a nearby critter\nF11 · Cycle practice creatures in the wilds\nShift+F11 · Host calls the next Whisperwood practice enemy")
	critter_hint.modulate = Style.MUTED
	button(settings,"Done",close_panel,true)

func _testing_settings() -> void:
	var unlocked := Preferences.testing_enabled()
	testing_unlock.visible = not unlocked
	testing_options.visible = unlocked
	inputs.invulnerable.disabled = NetTransport.state not in [NetTransport.State.IDLE,NetTransport.State.HOST]
	if visible:
		_layout()

func _change(key: String,value: Variant) -> void:
	if indicators.has(key):
		indicators[key].text = "%.2f×"%value if key=="sensitivity" else "%d%%"%roundi(value*100)
	if not _loading:
		Preferences.set_option(key,value)

func open_settings() -> void:
	controls.hide()
	page = "settings"
	heading.text = "Settings"
	card.hide()
	settings.show()
	_loading = true
	for key: String in inputs:
		var value: Variant = Preferences.values[key]
		if inputs[key] is HSlider:
			inputs[key].value = value
			_change(key,value)
		else:
			inputs[key].button_pressed = value
	_loading = false
	world_options.visible = NetTransport.state == NetTransport.State.HOST
	drop_toggle.set_pressed_no_signal(NetTransport.combat.world != null and NetTransport.combat.world.drop_collected)
	_testing_settings()
	show()
	_layout()
	settings.get_child(0).grab_focus()

func back() -> void:
	if page=="controls":
		if controls.listening!="":
			controls.refresh()
		else:
			open_settings()
		return
	if page=="card":
		name_field.text = _original_name
	if page=="card" and _return_to_settings:
		open_settings()
	else:
		close_panel()

func close_panel() -> void:
	page = ""
	hide()
	closed.emit()
