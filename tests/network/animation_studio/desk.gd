extends Control
## Every measurement and marker uses the same 60 Hz review clock.
signal action(key: String, value: Variant)
const IVORY := Color("#f7f2df")
const GOLD := Color("#efc381")
const MINT := Color("#9fdaca")
const SUB := Color("#a3b7b6")
const PANEL := Color("#12242a")
const BASE := Color("#0c1b21")
const LINE := Color("#30444a")
const TILE := Color("#20363c")
const WIDTH := 264
const TOP := 68
const BOTTOM := 136
var refs := {}
var serif := SystemFont.new()
var ui := SystemFont.new()
var board := Control.new()
var strip := Control.new()
var input_note := LineEdit.new()
var scrubbing := false
var at := 0.0
var span := 1.0
var start := 0.0
var end := 1.0
var marker := Vector2(-1,-1)
var flags: Array = []
var skeleton_lines := PackedVector2Array()
var shots: Array = []


func box(col: Color, border := Color.TRANSPARENT, r := 5) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = col
	b.set_corner_radius_all(r)
	b.border_color = border
	b.set_border_width_all(1)
	b.content_margin_left = 8
	b.content_margin_right = 8
	return b


func _place(c: Control, key: String, x: int, y: int, w: int, h: int) -> Control:
	add_child(c)
	c.position = Vector2(x,y)
	c.size = Vector2(w,h)
	refs[key] = c
	return c


func label(key: String, s: String, x: int, y: int, w: int, px := 14, tint := SUB) -> Label:
	var l := Label.new()
	l.text = s
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(l,key,x,y,w,26)
	return l


func paint(b: Button, active: bool) -> void:
	b.add_theme_stylebox_override("normal",box(GOLD if active else TILE, GOLD if active else LINE))
	b.add_theme_stylebox_override("hover",box(Color("#ffda9e") if active else Color("#345156"),GOLD))
	b.add_theme_stylebox_override("pressed",box(MINT))
	b.add_theme_stylebox_override("focus",box(Color.TRANSPARENT,GOLD))
	b.add_theme_color_override("font_color",BASE if active else IVORY)
	b.add_theme_color_override("font_hover_color",BASE if active else IVORY)
	b.add_theme_color_override("font_pressed_color",BASE)


func button(key: String, s: String, x: int, y: int, w: int, tip := "", h := 34) -> Button:
	var b := Button.new()
	b.text = s
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.pressed.connect(func(): action.emit(key, null))
	_place(b,key,x,y,w,h)
	paint(b,false)
	return b


func menu(key: String, x: int, y: int, w: int) -> OptionButton:
	var b := OptionButton.new()
	b.get_popup().max_size = Vector2i(0,460)
	b.fit_to_longest_item = false
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE
	b.item_selected.connect(func(i): action.emit(key, i))
	_place(b,key,x,y,w,36)
	paint(b,false)
	return b


func options(key: String, items: Array, selected: int) -> void:
	var b: OptionButton = refs[key]
	b.clear()
	for s in items:
		b.add_item(s)
	b.select(selected)
	b.tooltip_text = b.text


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	serif.font_names = PackedStringArray(["Georgia","DejaVu Serif"])
	ui.font_names = PackedStringArray(["Segoe UI","DejaVu Sans"])
	theme = Theme.new()
	theme.default_font = ui
	theme.default_font_size = 15
	_place(board,"stage",WIDTH,TOP,1280-WIDTH,720-TOP-BOTTOM)
	board.gui_input.connect(_stage_input)
	board.draw.connect(_overlays)
	board.mouse_default_cursor_shape = Control.CURSOR_DRAG
	board.clip_contents = true
	label("brand","H A Z E L E T T    V I L L A G E",24,5,224,11,GOLD)
	label("title","Animation Studio",23,28,235,25,IVORY).add_theme_font_override("font",serif)
	button("solo","Solo",284,17,76)
	button("pair","Compare",366,17,99,"Match two characters or two takes of the same action")
	button("line","Lineup",471,17,84,"All eight settler builds")
	menu("light",784,16,132)
	options("light",["Daylight","Firelight","Moonlight"],0)
	button("files","Reports",934,17,94,"Open the local review folder")
	paint(button("capture","Save frame",1036,17,144,"Save a marked screenshot and its settings  •  Ctrl + S"),true)
	button("help","?",1192,17,32,"Shortcuts")
	button("exit","×",1230,17,32,"Close the studio")
	button("load","Open frame",649,17,122,"Reopen the settings of a saved frame")
	label("a","01    CHARACTER",20,81,223,12,GOLD)
	menu("actor",20,112,224)
	menu("clip",20,156,224)
	label("b","02    COMPARE WITH",20,202,224,12,GOLD)
	menu("other",20,233,224)
	menu("otherclip",20,277,224)
	label("height_label","Height",20,207,135)
	label("cm","",171,207,73,15,IVORY).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var slider := HSlider.new()
	slider.min_value = 135
	slider.max_value = 215
	slider.step = 1
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(v): action.emit("height",v))
	_place(slider,"height",21,239,220,25)
	label("prop_label","Fit preview",20,278,99)
	menu("prop",112,273,132)
	label("view","02    CAMERA",20,330,224,12,GOLD)
	button("front","Front",20,363,68)
	button("angle","¾ view",94,363,76)
	button("side","Side",176,363,68)
	button("face","Close up",20,404,109)
	button("reset","Reset",135,404,109,"Restore the full figure and native height")
	button("bones","Skeleton",20,445,109,"Show bone positions over the live mesh")
	button("mark","Mark spot",135,445,109,"Pause, then click on the preview")
	label("motion","03    MOTION CHECK",20,491,224,12,GOLD)
	button("audit","Check clip",15,525,91,"Sample this action at 60 fps and save the measurements")
	button("all","All",111,525,56,"Check every standard rig and clip, including both songs")
	button("next","Next",172,525,76,"Jump to the next flagged frame")
	label("notice","",286,74,958,15,IVORY)
	label("hint","Drag to turn     ·     Scroll to zoom     ·     Right drag to pan     ·     H hides controls",287,553,925,13,SUB)
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel",box(Color("#102328f7"),LINE,8))
	_place(bar,"acting_bar",286,527,970,49)
	label("acting_title","CLEM’S MOVEMENT",302,537,167,13,GOLD)
	menu("mood",464,533,148)
	label("gain_label","Strength",637,537,85,15,IVORY)
	var gain := HSlider.new()
	gain.min_value = 0
	gain.max_value = 100
	gain.step = 1
	gain.focus_mode = Control.FOCUS_NONE
	gain.tooltip_text = "Blend in the performance. Zero restores the original pose."
	gain.value_changed.connect(func(v): action.emit("gain",v))
	_place(gain,"gain",718,539,133,25)
	label("amount","",853,537,59,15,MINT).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button("cue","Replay cue",931,534,122,"Loop the 12 seconds from Bramble’s solo through Clem’s entrance at normal speed")
	button("acting","Compare original",1061,534,182,"See the same pose and clock with and without the movement profile")
	_place(strip,"timeline",24,594,1232,52)
	strip.draw.connect(_ruler)
	strip.gui_input.connect(_scrub)
	strip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button("prev","‹",24,658,42,"Previous frame   ←")
	paint(button("play","Pause",72,658,87,"Play or pause   Space"),true)
	button("step","›",165,658,42,"Next frame   →")
	menu("rate",222,657,98)
	options("rate",["0.25×","0.50×","0.75×","1.00×"],3)
	label("time","",337,662,258,16,IVORY)
	button("in","In",603,658,46,"Start the loop here   [")
	button("out","Out",654,658,55,"End the loop here   ]")
	button("clear","Full",714,658,55,"Clear the loop range")
	button("audio","Sound",781,658,77,"Listen to the musicians at normal speed")
	input_note.placeholder_text = "Note for this frame…"
	input_note.max_length = 300
	input_note.add_theme_stylebox_override("normal",box(TILE,LINE))
	input_note.add_theme_stylebox_override("focus",box(TILE,GOLD))
	input_note.text_submitted.connect(func(_s): input_note.release_focus())
	input_note.focus_entered.connect(func(): action.emit("pause",null))
	_place(input_note,"note",875,657,381,36)


func _draw() -> void:
	draw_rect(Rect2(0,0,1280,TOP),BASE)
	draw_rect(Rect2(0,TOP,WIDTH,720-TOP-BOTTOM),PANEL)
	draw_rect(Rect2(0,720-BOTTOM,1280,BOTTOM),BASE)
	draw_line(Vector2(0,TOP),Vector2(1280,TOP),LINE)
	draw_line(Vector2(0,584),Vector2(1280,584),LINE)
	draw_line(Vector2(20,323),Vector2(244,323),LINE)
	draw_line(Vector2(20,484),Vector2(244,484),LINE)


func _stage_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			action.emit("orbit",e.relative)
		elif e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			action.emit("pan",e.relative)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			action.emit("pick",e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			action.emit("zoom",1.12 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1./1.12)


func _overlays() -> void:
	if skeleton_lines.size() > 1:
		board.draw_multiline(skeleton_lines,Color("#90f5df"),1.6,true)
	if marker.x >= 0:
		board.draw_arc(marker,23,0,TAU,64,Color("#322214"),5,true)
		board.draw_arc(marker,23,0,TAU,64,GOLD,3,true)
		board.draw_circle(marker,3,GOLD)
	for shot: Dictionary in shots:
		var pos: Vector2 = shot.pos
		if refs.notice.text != "": pos.y += 22
		var w := ui.get_string_size(shot.text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
		board.draw_style_box(box(Color("#72512b") if shot.get("focus",false) else BASE),Rect2(pos.x-w*.5-11,pos.y-18,w+22,26))
		board.draw_string(ui,pos-Vector2(w*.5,0),shot.text,HORIZONTAL_ALIGNMENT_LEFT,-1,14,IVORY)


func _scrub(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		scrubbing = e.pressed
	if scrubbing and (e is InputEventMouseButton or e is InputEventMouseMotion):
		action.emit("seek", clampf(e.position.x / strip.size.x,0,1)*span)


func stamp(t: float) -> String:
	return "%02d:%05.2f" % [int(t)/60, fmod(t,60.)]


func _ruler() -> void:
	var w := strip.size.x
	strip.draw_rect(Rect2(0,29,w,5),LINE)
	strip.draw_rect(Rect2(w*start/span,29,w*(end-start)/span,5),Color("#508f86"))
	for i in 101:
		var x := w*i/100.
		var big := i%10 == 0
		strip.draw_line(Vector2(x,39),Vector2(x,52 if big else 44),SUB if big else LINE)
		if big:
			strip.draw_string(ui,Vector2(clampf(x-24,0,w-58),18),stamp(i*span/100.),HORIZONTAL_ALIGNMENT_LEFT,-1,12,SUB)
	for flag in flags:
		var x := w*float(flag.get("peak_time",flag.time))/span
		strip.draw_circle(Vector2(x,31),4,Color("#f38d6e"))
	var now := at/span*w
	strip.draw_rect(Rect2(now-2,22,4,30),GOLD)
	strip.draw_circle(Vector2(now,26),5,GOLD)


func update_clock(t: float, length: float, left: float, right: float) -> void:
	at = t
	span = length
	start = left
	end = right
	refs.time.text = "%s   /   %s     f %d" % [stamp(t), stamp(length), roundi(t * 60)]
	strip.queue_redraw()
