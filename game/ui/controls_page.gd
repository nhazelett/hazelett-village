extends VBoxContainer
const Keys = preload("res://ui/bindings.gd")
const Style = preload("res://ui/village_theme.gd")
var names: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://ui/control_names.json"))
var table := {}
var listening := ""
var slot := 0
var active: Button
var question := ConfirmationDialog.new()
var pending := 0

func _ready() -> void:
	add_child(question)
	question.title = "Swap controls?"
	question.ok_button_text = "Swap"
	question.confirmed.connect(func(): _commit(pending))
	question.canceled.connect(refresh)

func _button(row: Control, title: String, action: Callable) -> Button:
	var b := Button.new()
	Style.button(b)
	b.text = title
	row.add_child(b)
	b.pressed.connect(action)
	return b

func refresh() -> void:
	listening = ""
	table = Keys.snapshot()
	for child in get_children():
		if child!=question:
			remove_child(child)
			child.queue_free()
	var actions := HBoxContainer.new()
	add_child(actions)
	_button(actions,"Back",func(): back_requested.emit())
	_button(actions,"Back to defaults",func():
		table = Keys.defaults.duplicate(true)
		_save())
	for action: String in table:
		var row := HBoxContainer.new()
		add_child(row)
		var title := Label.new()
		row.add_child(title)
		title.text = names.get(action,action)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.modulate = Style.CREAM
		for i in table[action].size():
			var caption := Keys.caption(table[action][i])
			if action=="dodge_chord":
				caption = Keys.caption(table.run[0])+" + "+caption
			var button := _button(row,caption,_listen.bind(action,i,row,i+1))
			button.disabled = table[action][i] in Keys.RESERVED

	for note in ["Building  ·  1–6 select pieces, overriding weapon keys", "Downed  ·  Hold R to respawn", "With waystones  ·  Arrows, W/S or wheel choose a destination", "Reserved  ·  F6–F12"]:
		var fixed := Label.new()
		fixed.text = note
		fixed.modulate = Style.CREAM
		add_child(fixed)

signal back_requested

func _listen(action: String,i: int,row: Control,column: int) -> void:
	listening = action
	slot = i
	active = row.get_child(column)
	active.text = "Press a key…"

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or listening=="" or question.visible:
		return
	if not (event is InputEventKey or event is InputEventMouseButton) or not event.is_pressed() or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	var value := Keys.code(event)
	if value==KEY_ESCAPE or value==table[listening][slot]:
		refresh()
		return
	if value==0 or value in Keys.RESERVED:
		active.text = "Reserved · retry"
		return
	var other := Keys.conflict(table,value)
	if other!="":
		pending = value
		question.dialog_text = "%s is bound to %s. Swap with %s?"%[Keys.caption(value),names.get(other,other),names.get(listening,listening)]
		question.popup_centered()
	else:
		_commit(value)

func _commit(value: int) -> void:
	if listening!="":
		Keys.replace(table,listening,slot,value)
		_save()

func _save() -> void:
	Keys.apply(table)
	Preferences.config.set_value("controls",Preferences.card_key if Preferences.card_key!="" else "local",table.duplicate(true))
	Preferences.save()
	refresh()
