extends CanvasLayer
## F4 edits the local wording only. Host state, speech cues and scene order stay intact.
const Book = preload("res://ui/story/script_book.gd")
const Style = preload("res://ui/village_theme.gd")
const DAY := ["All days","1   Bramble & Clem","2   Mayor Hale","3   Tobin","4   Wren"]
const SAMPLE := {"name":"Rowan","goal":"20","first_wood":"Mira","lamplighter":"Rowan"}
var book
var panel := PanelContainer.new()
var search := LineEdit.new()
var chapter := OptionButton.new()
var edits := Button.new()
var list := ItemList.new()
var heading := Label.new()
var context := Label.new()
var original := Label.new()
var field := TextEdit.new()
var meter := Label.new()
var sample := Label.new()
var before := Label.new()
var after := Label.new()
var preview_title := Label.new()
var status := Label.new()
var total := Label.new()
var previous: Button
var actions := HBoxContainer.new()
var last_id := ""
var selected := ""
var expected := ""
var past := ""
var dirty := false
var delay := 0.0
var refresh_in := 0.0
var changing := false
var old_pause := false
var prior_focus: WeakRef
var old_mouse := Input.MOUSE_MODE_VISIBLE
var body
var controlled := false
var targets := {}
var active := false
var last_export := ""


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	var path := OS.get_environment("HV_STORY_FOLDER")
	if not path.is_absolute_path():
		path = ProjectSettings.globalize_path("user://StoryDesk")
	book = Book.new(path.path_join("Revisions"))
	panel.hide()
	add_child(panel)
	build()
	if "--story-editor" in OS.get_cmdline_user_args():
		call_deferred("open")

func present(target: Node,words: String,info := {}) -> String:
	if not book:
		return words
	var row: Dictionary = book.identify(words) if info.is_empty() else info
	if not row.is_empty():
		last_id = row.id
		if target.is_inside_tree():
			targets[target.get_instance_id()] = weakref(target)
	return book.render(row,words)

func redraw() -> void:
	for key in targets.keys():
		var target = targets[key].get_ref()
		if not is_instance_valid(target):
			targets.erase(key)
		elif target.is_inside_tree():
			target.story_refresh()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.keycode if event.keycode else event.physical_keycode
	if key==KEY_F4 and not event.alt_pressed:
		get_viewport().set_input_as_handled()
		if active:
			close()
		else:
			open()
	elif active and key==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
	elif active and event.ctrl_pressed and key==KEY_S:
		get_viewport().set_input_as_handled()
		commit()
	elif active and event.ctrl_pressed and key==KEY_F:
		get_viewport().set_input_as_handled()
		search.grab_focus()
		search.select_all()

func open() -> void:
	if active:
		return
	book.refresh()
	body = get_tree().get_first_node_in_group("local_player")
	controlled = is_instance_valid(body) and body.controls_enabled
	if controlled:
		body.controls_enabled = false
	var focus := get_viewport().gui_get_focus_owner()
	prior_focus = weakref(focus) if focus else null
	get_viewport().gui_release_focus()
	old_pause = get_tree().paused
	old_mouse = Input.mouse_mode
	if NetTransport.state!=NetTransport.State.CLIENT and NetTransport._bodies.size()<=1:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	active = true
	panel.show()
	print("Story editor opened with %d lines."%book.pages.size())
	clear_filters()
	select_line(last_id if book.pages.has(last_id) else (selected if selected!="" else book.pages.keys()[0]))
	rebuild_list()
	if book.unreadable:
		note("Some older edits couldn't be read. Their files are untouched.",true)

func close() -> void:
	if not active or not commit():
		return
	get_viewport().gui_release_focus()
	panel.hide()
	active = false
	get_tree().paused = old_pause
	if prior_focus and is_instance_valid(prior_focus.get_ref()) and prior_focus.get_ref().is_visible_in_tree():
		prior_focus.get_ref().grab_focus()
	if is_instance_valid(body) and controlled:
		body.controls_enabled = true
	Input.mouse_mode = old_mouse
	redraw()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and active and dirty:
		commit()

func _process(dt: float) -> void:
	if not book:
		return
	refresh_in -= dt
	if refresh_in<=0:
		refresh_in = 1.8
		if book.refresh():
			if active and not dirty:
				select_line(selected)
				rebuild_list()
			redraw()
	if not active:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(body) and controlled:
		body.controls_enabled = false
	if delay>0:
		delay -= dt
		if delay<=0:
			commit()

func note(words: String,bad := false) -> void:
	status.text = words
	status.tooltip_text = words
	status.modulate = Color("ffb38a") if bad else Color("bcdac6")

func commit() -> bool:
	delay = 0
	if not dirty:
		return true
	var error: String = book.save(selected,field.text,expected)
	if error!="":
		note(error,true)
		return false
	dirty = false
	expected = book.revision(selected)
	past = book.latest.get(selected,{}).get("previous","")
	previous.disabled = past==""
	note("Saved on this laptop")
	rebuild_list()
	redraw()
	return true

func clear_filters() -> void:
	changing = true
	chapter.select(0)
	edits.button_pressed = false
	search.clear()
	changing = false

func rebuild_list(_value = null) -> void:
	if changing:
		return
	var changed := 0
	var pos := list.get_v_scroll_bar().value
	list.clear()
	var q := search.text.strip_edges().to_lower()
	for id in book.pages:
		var p: Dictionary = book.pages[id]
		var modified: bool = book.changed(id)
		if modified:
			changed += 1
		if chapter.selected>0 and p.day!=chapter.selected or edits.button_pressed and not modified:
			continue
		var words: String = book.text(id)
		if q!="" and q not in (p.scene+" "+p.speaker+" "+p.base+" "+words).to_lower():
			continue
		var label := "%s%d   %s   ·   "%["• " if modified else "",p.day,p.speaker.get_slice(" ",1) if p.speaker in ["Mayor Hale","Old Bramble"] else p.speaker.get_slice(" ",0)]
		var i := list.add_item(label+words)
		list.set_item_metadata(i,id)
		list.set_item_tooltip(i,str(p.scene)+"\n"+words)
		if modified:
			list.set_item_custom_fg_color(i,Style.GOLD)
		if id==selected:
			list.select(i)
	list.get_v_scroll_bar().value = pos
	if not list.get_selected_items().is_empty():
		list.call_deferred("ensure_current_is_visible")
	total.text = "%d lines   /   %d edited"%[list.item_count,changed]

func choose(index: int) -> void:
	if index<0 or index>=list.item_count:
		return
	var id: String = list.get_item_metadata(index)
	if not commit():
		rebuild_list()
		return
	select_line(id)
	rebuild_list()

func step(direction: int) -> void:
	if list.item_count==0:
		return
	var indices := list.get_selected_items()
	choose(posmod(indices[0]+direction,list.item_count) if not indices.is_empty() else 0)

func select_line(id: String) -> void:
	selected = id
	var p: Dictionary = book.pages[id]
	heading.text = p.speaker
	context.text = "DAY %d     /     %s"%[p.day,p.scene]+("     /     "+p.cue if p.cue!="" else "")
	original.text = "Original     "+p.base
	original.tooltip_text = p.base
	expected = book.revision(id)
	past = book.latest.get(id,{}).get("previous","")
	previous.disabled = past==""
	changing = true
	field.text = book.text(id)
	field.clear_undo_history()
	changing = false
	dirty = false
	delay = 0
	preview()
	note("Saved on this laptop" if book.changed(id) else "Original line")
	if book.latest.get(id,{}).get("original",p.base)!=p.base:
		past = expected
		previous.disabled = false
		note("Source changed. Use Previous to review your draft.",true)

func edit() -> void:
	if changing:
		return
	dirty = true
	delay = 1.25
	preview()
	var issue: String = book.problem(selected,field.text)
	note("Saving shortly…" if issue=="" else issue,issue!="")

func neighbor(id: String,step_by: int,label: Label) -> void:
	var ids: Array = book.pages.keys()
	var pos := ids.find(id)+step_by
	label.hide()
	if pos<0 or pos>=ids.size():
		return
	var other: Dictionary = book.pages[ids[pos]]
	if other.day!=book.pages[id].day or other.scene!=book.pages[id].scene:
		return
	var words: String = book.text(other.id).format(SAMPLE)
	label.text = ("Before    " if step_by<0 else "Next    ")+other.speaker+"    "+words
	label.tooltip_text = words
	label.show()

func preview() -> void:
	var line := field.text.strip_edges().format(SAMPLE)
	var length := maxf(2.0,line.length()/15.0)
	var window: float = book.pages[selected].seconds
	var long_line := window>0 and length>window+.45
	meter.text = "%d / %d   ·   %.1f s read"%[field.text.length(),Book.MAX_CHARS,length]
	if window>0:
		meter.text += "   ·   %.1f s scene"%window
	meter.modulate = Color("ffae75") if long_line else Style.MUTED
	meter.tooltip_text = "May run past the next speaker." if long_line else "Estimated reading time"
	sample.text = line
	preview_title.text = "PREVIEW    /    "+book.pages[selected].speaker+("    ·    Sample names" if "{" in field.text else "")
	neighbor(selected,-1,before)
	neighbor(selected,1,after)

func replace_line(s: String) -> void:
	field.text = s
	edit()
	field.grab_focus()

func restore_previous() -> void:
	if book.history.has(past) and book.history[past].has("text"):
		var row: Dictionary = book.history[past]
		replace_line(row.text)
		past = row.get("previous","")
		previous.disabled = past==""

func export_copy() -> void:
	if not commit():
		return
	if not book.pages.keys().any(func(id): return book.changed(id)):
		note("Edit a line first. There are no changes to export.")
		return
	last_export = book.export_draft()
	if last_export=="":
		note("Export failed. Your edits are still saved.",true)
	else:
		note("Exported a copy of your changes")
		OS.shell_open(last_export.get_base_dir())

func row(parent: Node,gap := 8) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box

func column(parent: Node,gap := 8) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box

func wide(control: Control) -> void:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func tag(parent: Node,label: Label,words: String,size: int,tint: Color,wrap := false) -> void:
	parent.add_child(label)
	label.text = words
	label.add_theme_font_size_override("font_size",size)
	label.modulate = tint
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		label.clip_text = true

func button(parent: Node,caption: String,callback: Callable,primary := false) -> Button:
	var b := Button.new()
	parent.add_child(b)
	b.text = caption
	Style.button(b,primary)
	b.add_theme_font_size_override("font_size",16)
	b.pressed.connect(callback)
	return b

func build() -> void:
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel",Style.box(Color("172923"),Color.TRANSPARENT,0))
	var outer := column(panel,9)
	var top := row(outer,9)
	var nameplate := Label.new()
	tag(top,nameplate,"Village Story Editor",32,Style.GOLD)
	nameplate.add_theme_font_override("font",Style.FACE)
	wide(nameplate)
	button(top,"Export changes",export_copy)
	button(top,"Back to game   F4",close,true)
	var content := row(outer,20)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := column(content)
	left.custom_minimum_size.x = 272
	left.add_child(search)
	search.placeholder_text = "Find a speaker or phrase"
	search.clear_button_enabled = true
	search.text_changed.connect(rebuild_list)
	var filters := row(left,6)
	filters.add_child(chapter)
	for day in DAY:
		chapter.add_item(day)
	Style.button(chapter)
	chapter.add_theme_font_size_override("font_size",16)
	wide(chapter)
	chapter.item_selected.connect(rebuild_list)
	filters.add_child(edits)
	edits.text = "Edited"
	edits.toggle_mode = true
	Style.button(edits)
	edits.add_theme_font_size_override("font_size",16)
	edits.toggled.connect(rebuild_list)
	left.add_child(list)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.allow_reselect = true
	list.fixed_column_width = 221
	list.max_text_lines = 1
	list.auto_height = false
	list.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	list.add_theme_stylebox_override("panel",Style.box(Color("10201c")))
	list.add_theme_stylebox_override("selected",Style.box(Color("365247")))
	list.add_theme_stylebox_override("selected_focus",Style.box(Color("365247")))
	list.add_theme_font_size_override("font_size",16)
	list.add_theme_constant_override("v_separation",11)
	list.add_theme_constant_override("line_separation",1)
	list.item_selected.connect(choose)
	tag(left,total,"",15,Style.MUTED)
	var right := column(content,6)
	wide(right)
	var title_row := row(right)
	tag(title_row,heading,"",28,Style.CREAM)
	wide(heading)
	button(title_row,"‹  Prev",step.bind(-1))
	button(title_row,"Next  ›",step.bind(1))
	tag(right,context,"",15,Style.GOLD)
	tag(right,original,"",17,Style.MUTED,true)
	original.max_lines_visible = 3
	var edit_title := row(right)
	var label := Label.new()
	tag(edit_title,label,"YOUR LINE",14,Style.GOLD)
	label.custom_minimum_size.x = 90
	tag(edit_title,meter,"",15,Style.MUTED)
	wide(meter)
	meter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(field)
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	field.custom_minimum_size.y = 86
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.size_flags_stretch_ratio = .78
	field.add_theme_font_size_override("font_size",22)
	field.add_theme_stylebox_override("normal",Style.box(Color("fbefd6")))
	field.add_theme_stylebox_override("focus",Style.box(Color.TRANSPARENT,Style.GOLD))
	field.add_theme_color_override("font_color",Style.INK)
	field.add_theme_color_override("caret_color",Style.INK)
	field.add_theme_color_override("font_selected_color",Color.WHITE)
	field.add_theme_color_override("selection_color",Color("48705e"))
	field.text_changed.connect(edit)
	var preview_box := PanelContainer.new()
	preview_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(preview_box)
	preview_box.add_theme_stylebox_override("panel",Style.box(Color("302c23"),Color("997f53")))
	var preview_text := column(preview_box,3)
	tag(preview_text,preview_title,"",14,Style.GOLD)
	tag(preview_text,before,"",16,Style.MUTED)
	before.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 48
	preview_text.add_child(scroll)
	tag(scroll,sample,"",20,Style.CREAM,true)
	wide(sample)
	tag(preview_text,after,"",16,Style.MUTED)
	after.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag(right,status,"",16,Style.MUTED,true)
	right.add_child(actions)
	previous = button(actions,"Earlier draft",restore_previous)
	previous.tooltip_text = "Bring back an earlier saved version"
	button(actions,"Original",func(): replace_line(book.pages[selected].base))
	button(actions,"Reload",func(): book.refresh(); select_line(selected); rebuild_list()).tooltip_text = "Discard unsaved typing and reload the last save"
	var stretch := Control.new()
	actions.add_child(stretch)
	wide(stretch)
	button(actions,"Save   Ctrl+S",commit,true)
