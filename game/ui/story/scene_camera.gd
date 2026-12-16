extends CanvasLayer
## Local two-key shot for a conversation. Edits use the stock line's stable ID.
## No actor movement, dialogue clock or network state is stored in a shot.
const Style = preload("res://ui/village_theme.gd")
const RANGE := [["Angle",-65.0,65.0,1.0],["Distance",.62,1.70,.01],["Height",-.8,1.1,.01],["Aim up",-.65,.65,.01],["Aim right",-.9,.9,.01]]
const STILL := [0.0,1.0,0.0,0.0,0.0]
const GIFTS := {"wren.gift":[[-17.0,1.32,.05,-.33,.03],[1.0,.87,.02,-.11,0.0],3.25],
	"tobin.soot":[[-7.0,1.16,.08,-.03,0.0],[0.0,1.0,0.0,0.0,0.0],3.7]}
var key := ""
var file := ""
var saved := {}
var draft := {}
var age := 0.0
var at_end := false
var editing := false
var running := false
var scrubbing := false
var old_mouse := Input.MOUSE_MODE_VISIBLE
var panel: PanelContainer
var invite: Label
var caption: Label
var start_button: Button
var end_button: Button
var values := []
var sliders := []
var owner_talk
var loaded_rev := ""

static func default_shot(id: String) -> Dictionary:
	var pair: Array = GIFTS.get(id,[STILL,STILL,3.0])
	return {"start":pair[0].duplicate(),"end":pair[1].duplicate(),"duration":pair[2]}

static func valid(s) -> bool:
	if not s is Dictionary or not (s.get("duration") is float or s.get("duration") is int):
		return false
	if not is_finite(s.duration) or s.duration<.5 or s.duration>9:
		return false
	for field in ["start","end"]:
		if not s.get(field) is Array or s[field].size()!=RANGE.size():
			return false
		for i in RANGE.size():
			var n = s[field][i]
			if not (n is float or n is int) or not is_finite(n) or n<RANGE[i][1] or n>RANGE[i][2]:
				return false
	return true

static func compose(base: Transform3D,focus: Vector3,s: Dictionary,seconds: float) -> Transform3D:
	if s.is_empty():
		return base
	var t := smoothstep(0.0,float(s.duration),seconds)
	var frame := PackedFloat32Array()
	for i in RANGE.size():
		frame.append(lerpf(s.start[i],s.end[i],t))
	var offset := (base.origin-focus).rotated(Vector3.UP,deg_to_rad(frame[0]))
	var eye := focus+offset*frame[1]+Vector3.UP*frame[2]
	var aim := focus+Vector3.UP*frame[3]+base.basis.x*frame[4]
	if Vector2(aim.x-eye.x,aim.z-eye.z).length_squared()<.04:
		return base
	return Transform3D(Basis.looking_at(aim-eye,Vector3.UP),eye)

func setup(talk) -> void:
	owner_talk = talk
	layer = 88
	invite = Label.new()
	invite.text = "F3   Camera     /     F4   Dialogue"
	invite.add_theme_color_override("font_color",Style.CREAM)
	invite.add_theme_font_size_override("font_size",16)
	invite.add_theme_stylebox_override("normal",Style.box(Color("172923db")))
	add_child(invite)
	invite.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	invite.position += Vector2(-14,14)
	invite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	invite.hide()

func cue(id: String) -> void:
	if editing:
		close_editor(false)
	key = id
	age = 0
	saved = {}
	invite.visible = key!=""
	if key.is_empty():
		return
	var folder := OS.get_environment("HV_CAMERA_FOLDER")
	if not folder.is_absolute_path():
		folder = ProjectSettings.globalize_path("user://CameraDrafts")
	file = folder.path_join(key.validate_filename()+".json")
	load_shot()

func load_shot() -> void:
	saved = default_shot(key) if GIFTS.has(key) else {}
	loaded_rev = ""
	if FileAccess.file_exists(file):
		var raw := FileAccess.get_file_as_string(file)
		loaded_rev = raw.sha256_text()
		var data = JSON.parse_string(raw)
		if data is Dictionary and data.get("schema")==1 and data.get("line")==key and valid(data.get("shot")):
			saved = data.shot

func store_shot() -> bool:
	if key=="" or not valid(draft) or DirAccess.make_dir_recursive_absolute(file.get_base_dir())!=OK:
		return false
	var rev := FileAccess.get_file_as_string(file).sha256_text() if FileAccess.file_exists(file) else ""
	if rev!=loaded_rev:
		caption.text = "Changed elsewhere. Cancel and reopen."
		return false
	var tmp := file+"."+str(OS.get_process_id())+".writing"
	var f := FileAccess.open(tmp,FileAccess.WRITE)
	if not f:
		return false
	f.store_string(JSON.stringify({"schema":1,"event":"camera_saved","line":key,"shot":draft},"  "))
	f.flush()
	var ok := f.get_error()==OK
	f.close()
	if not ok:
		return false
	if rev!="":
		var backup := file+".previous"
		if DirAccess.copy_absolute(file,backup)!=OK:
			return false
	if DirAccess.rename_absolute(tmp,file)!=OK:
		return false
	load_shot()
	return true

func frame(base: Transform3D,target: Vector3,delta: float) -> Transform3D:
	if editing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if running:
			age += delta
			if age>=float(draft.duration)+.65:
				select(true)
				panel.show()
		return compose(base,target,draft,age)
	age += delta
	return compose(base,target,saved,age)

func open_editor() -> void:
	if key=="" or editing:
		return
	if not panel:
		build()
	load_shot()
	draft = saved.duplicate(true) if not saved.is_empty() else default_shot(key)
	old_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	editing = true
	invite.hide()
	panel.show()
	owner_talk.card.hide()
	select(false)

func close_editor(keep: bool) -> void:
	if not editing:
		return
	if keep and not store_shot():
		if not caption.text.begins_with("Changed"):
			caption.text = "Save failed. This shot is still open."
		return
	editing = false
	running = false
	panel.hide()
	invite.visible = key!=""
	owner_talk.card.visible = owner_talk.active
	Input.mouse_mode = old_mouse
	age = 0

func stop() -> void:
	close_editor(false)
	key = ""
	invite.hide()
	saved.clear()

func select(last: bool) -> void:
	running = false
	at_end = last
	start_button.button_pressed = not last
	end_button.button_pressed = last
	caption.text = owner_talk.speaker.text+"    /    "+("End" if last else "Start")
	scrubbing = true
	for i in sliders.size():
		var n: float = draft.duration if i==RANGE.size() else draft["end" if last else "start"][i]
		sliders[i].value = n
		values[i].text = display(i,n)
	scrubbing = false
	age = float(draft.duration) if last else 0.0

func display(i: int,n: float) -> String:
	if i==0:
		return "%d°"%int(n)
	if i==1:
		return "%d%%"%roundi(n*100)
	return "%.2f"%n+(" s" if i==RANGE.size() else " m")

func adjust(value: float,index: int) -> void:
	if scrubbing or not editing:
		return
	if index==RANGE.size():
		draft.duration = value
	else:
		draft["end" if at_end else "start"][index] = value
	values[index].text = display(index,value)
	age = float(draft.duration) if at_end else 0

func play() -> void:
	age = 0
	running = true
	panel.hide()

func handle(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.keycode if event.keycode else event.physical_keycode
		if code==KEY_F3 and not event.alt_pressed and key!="":
			if editing:
				close_editor(false)
			else:
				open_editor()
			return true
		if editing and code==KEY_ESCAPE:
			if running:
				select(true)
				panel.show()
			else:
				close_editor(false)
			return true
	return false

func label(parent: Control,text: String,size: int) -> Label:
	var item := Label.new()
	item.text = text
	item.modulate = Style.CREAM
	item.add_theme_font_size_override("font_size",size)
	parent.add_child(item)
	return item

func button(parent: Control,text: String,fn: Callable,primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	Style.button(b,primary)
	b.add_theme_font_size_override("font_size",16)
	b.pressed.connect(fn)
	return b

func build() -> void:
	panel = PanelContainer.new()
	add_child(panel)
	panel.add_theme_stylebox_override("panel",Style.box(Color("152820f7"),Color("957c52")))
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = 12
	panel.offset_left = -282
	panel.offset_right = -12
	var col := VBoxContainer.new()
	panel.add_child(col)
	col.add_theme_constant_override("separation",7)
	var title := label(col,"Scene Camera",29)
	title.add_theme_font_override("font",Style.FACE)
	title.modulate = Style.GOLD
	caption = label(col,"",16)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tabs := HBoxContainer.new()
	col.add_child(tabs)
	start_button = button(tabs,"Start",select.bind(false))
	end_button = button(tabs,"End",select.bind(true))
	start_button.toggle_mode = true
	end_button.toggle_mode = true
	for i in RANGE.size()+1:
		var spec: Array = RANGE[i] if i<RANGE.size() else ["Seconds",.5,9.0,.25]
		var row := HBoxContainer.new()
		col.add_child(row)
		label(row,spec[0],15).custom_minimum_size.x = 62
		var slider := HSlider.new()
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.min_value = spec[1]
		slider.max_value = spec[2]
		slider.step = spec[3]
		slider.value_changed.connect(adjust.bind(i))
		row.add_child(slider)
		sliders.append(slider)
		var val := label(row,"",15)
		val.custom_minimum_size.x = 52
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		values.append(val)
	var tools := HBoxContainer.new()
	col.add_child(tools)
	button(tools,"Preview",play)
	button(tools,"Reset",func(): draft = default_shot(key); select(false))
	var finish := HBoxContainer.new()
	col.add_child(finish)
	button(finish,"Cancel",close_editor.bind(false))
	button(finish,"Save shot",close_editor.bind(true),true)
