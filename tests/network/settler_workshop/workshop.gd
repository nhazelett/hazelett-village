extends Control
## A local study of two private rigs. This scene never loads player cards or village saves.
const Portrait = preload("portrait.gd")
const DEFAULTS := [
	["Rowan",0,1,2,0,1,2,0,3,5,2,180,1,1,1,0],
	["Silas",1,2,7,1,3,1,1,6,0,1,190,0,1,1,3],
	["Ellis",2,0,6,0,4,1,0,0,2,0,175,0,1,1,1],
	["Nell",2,1,3,0,0,2,3,5,6,2,165,1,1,1,2],
	["Ada",0,0,0,0,5,1,1,1,0,1,177,0,1,1,0],
	["June",1,2,1,0,2,2,2,0,2,3,172,1,1,1,5]]
const KEYS := ["name","face","hair","hair_dye","beard","skin","coat","eyes","dye","trim","style","height","freckles","boots","legs","bottom"]
const OPTIONS := {"legs":["Original shorts","Work trousers"],"boots":["Barefoot","Leather boots"],"face":["Classic","Defined","Full"],"beard":["Clean shaven","Full beard"],"freckles":["Clear","Freckles"],"style":["Easygoing","Confident","Cheerful","Reserved"]}
const PAL := {"bottom":Portrait.PANTS,"skin":Portrait.TONES,"hair_dye":Portrait.LOCKS,"eyes":Portrait.EYES,"dye":Portrait.DYES,"trim":Portrait.EDGE}
var card_file := "user://SettlerWorkshop-v1.json"
const BASE := Color("#112426")
const INK := Color("#1e3533")
const MILK := Color("#fbf0d7")
const GOLD := Color("#f0bf76")
const TEAL := Color("#a7d4c6")
var actors := []
var cards := []
var at := 0
var gallery := true
var clock := 1.24
var compare_faces := false
var mode := 0
var frame := 0
var yaw := -.035
var pitch := .04
var zoom := 1.
var expression := 0
var playing := true
var job := OS.get_environment("HV_WORKSHOP_JOB")
var out := OS.get_environment("HV_FRAMES")
var overlay := Control.new()
var backing := ColorRect.new()
var serif := SystemFont.new()
var sans := SystemFont.new()
var active := false
var failures := 0

func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_window().title = "Hazelett Village    /    Settler Workshop"
	get_window().min_size = Vector2i(960,540)
	get_window().content_scale_size = Vector2i(1280,720)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	serif.font_names = PackedStringArray(["Georgia","DejaVu Serif"])
	sans.font_names = PackedStringArray(["Segoe UI","DejaVu Sans"])
	backing.color = BASE
	add_child(backing)
	backing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var folder := OS.get_environment("HV_CHARACTERS")
	if folder=="": folder = OS.get_executable_path().get_base_dir().path_join("Characters")
	for i in 6: cards.append(_default(i))
	if job=="":
		_read_cards()
	else:
		card_file = "user://SettlerWorkshop-test.json"
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var loading := _text("Opening the workshop…",365,325,550,65,32,MILK,true,true)
	for i in 6:
		await get_tree().process_frame
		var actor := Portrait.new()
		add_child(actor)
		move_child(actor,1)
		actor.size = Vector2(412,300)
		if not actor.setup(folder.path_join("Workshop_%s.glb"%("M" if i<3 else "F")),i):
			loading.text = "Check the two models in the Characters folder."
			push_error("Workshop model could not be fitted")
			if job!="": get_tree().quit(1)
			return
		actors.append(actor)
		actor.dress(cards[i])
		loading.text = "Fitting settlers     %d / 6" % (i+1)
	active = true
	playing = job==""
	_layout()
	if job!="":
		DirAccess.make_dir_recursive_absolute(out)
		call_deferred("_proof")


func _default(i: int) -> Dictionary:
	var item := {}
	for j in KEYS.size(): item[KEYS[j]] = DEFAULTS[i][j]
	return item


func _text(s: String,x: float,y: float,w: int,h: int,pt: int,ink: Color,book:=false,center:=false) -> Label:
	var label := Label.new()
	label.text = s
	label.clip_text = true
	label.add_theme_color_override("font_color",ink)
	label.add_theme_font_override("font",serif if book else sans)
	label.add_theme_font_size_override("font_size",pt)
	label.position = Vector2(x,y)
	label.size = Vector2(w,h)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if center: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(label)
	return label


func _process(delta: float) -> void:
	if not active or not playing or compare_faces: return
	clock += delta
	_pose()


func _pose() -> void:
	for i in actors.size():
		if not gallery and i!=at: continue
		var offset: float = [.18,-.06,-.22,.24,.0,-.23][i] if gallery and not compare_faces else 0.
		actors[i].pose(clock,mode,frame,yaw+offset,pitch,zoom,expression,compare_faces)


func _shot(tag: String) -> void:
	for j in 4: await RenderingServer.frame_post_draw
	var snap := get_viewport().get_texture().get_image()
	if snap.save_png(out.path_join(tag+".png"))!=OK: failures+=1
	print("CAPTURE ",tag)


var tab := 0
var name_box: LineEdit
var note: Label
var status := ""
var play_button: Button
var dirty := false

func _box(color: Color, border:=Color.TRANSPARENT,roundness:=7) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(roundness)
	style.set_border_width_all(1)
	style.border_color = border
	return style


func _button(s: String, x: int, y: int, w: int, h: int, action: Callable, chosen:=false, light:=false) -> Button:
	var b := Button.new()
	overlay.add_child(b)
	b.text = s
	b.position = Vector2(x,y)
	b.size = Vector2(w,h)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",sans)
	b.add_theme_font_size_override("font_size",15)
	var bg := (Color("#2c5c52") if chosen else Color("#f9edd3")) if light else (GOLD if chosen else Color("#223d3c"))
	var border := (Color("#bda985") if light else Color("#395557")) if not chosen else bg
	var fg := (MILK if chosen else INK) if light else (BASE if chosen else MILK)
	b.add_theme_stylebox_override("normal",_box(bg,border))
	b.add_theme_stylebox_override("hover",_box(bg.lightened(.07),Color("#d4a15d") if light else GOLD))
	b.add_theme_stylebox_override("pressed",_box(TEAL))
	b.add_theme_color_override("font_color",fg)
	b.add_theme_color_override("font_hover_color",fg)
	b.add_theme_color_override("font_pressed_color",BASE)
	b.pressed.connect(action)
	return b


func _sheet(x: int,y: int,w: int,h: int,color: Color) -> void:
	var r := ColorRect.new()
	r.color = color
	r.position = Vector2(x,y)
	r.size = Vector2(w,h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(r)


func _choices(key: String) -> Array:
	if key=="hair": return actors[at].settings.hair
	if key=="coat": return actors[at].settings.outfits
	return OPTIONS[key]


func _row(key: String, title: String, y: int) -> void:
	_text(title,26,y,102,34,15,INK)
	var value: int = cards[at][key]
	_button("‹",131,y,36,35,_change.bind(key,-1),false,true)
	_text(str(_choices(key)[value]),169,y,151,35,16,INK,true,true)
	_button("›",322,y,36,35,_change.bind(key,1),false,true)


func _swatches(key: String,title: String,y: int) -> void:
	_text(title,26,y,84,32,15,INK)
	var colors: Array = PAL[key]
	for i in colors.size():
		var active_swatch: bool = i==cards[at][key]
		var b := _button("",106+i*32,y+1,28,28,_set_choice.bind(key,i))
		var ring := _box(Color(colors[i]),Color("#fffbeb") if active_swatch else Color("#baa988"),14)
		if active_swatch:
			ring.set_border_width_all(3)
			ring.shadow_size = 2
			ring.shadow_color = Color("#213d36")
		b.add_theme_stylebox_override("normal",ring)
		b.add_theme_stylebox_override("hover",_box(Color(colors[i]),INK,14))
		b.tooltip_text = "%s %d" % [title,i+1]


func _change(key: String, amount: int) -> void:
	_set_choice(key,posmod(int(cards[at][key])+amount,_choices(key).size()))


func _set_choice(key: String, value: int) -> void:
	cards[at][key] = value
	actors[at].dress(cards[at])
	_dirty()
	_layout()


func _dirty() -> void:
	dirty = true
	status = "Changes stay here until you save."
	if is_instance_valid(note): note.text = status


func _compare(enable: bool) -> void:
	compare_faces = enable
	expression = 1 if enable else 0
	for i in 6:
		var preview: Dictionary = cards[i].duplicate()
		if enable:
			# Same frame, lighting, dyes, pose and expression for all three
			# shapes. None of these changes touch the editable cards.
			for k in ["hair","beard","freckles","hair_dye","eyes","style","dye","trim"]:
				preview[k] = 0
			preview.skin = 1
			preview.trim = 2
			preview.dye = 2
			preview.coat = 2
			preview.height = 180
		actors[i].dress(preview)


func _compare_toggle() -> void:
	_compare(not compare_faces)
	pitch = 0. if compare_faces else .04
	frame = 0
	mode = 0
	zoom = 1.
	yaw = 0.
	_layout()


func _camera(n: int) -> void:
	if compare_faces:
		yaw = [0.,.68,PI/2.][n]
		pitch = 0.
		_layout()
		return
	frame = n
	zoom = 1.
	pitch = .04
	_layout()


func _motion(n: int) -> void:
	if compare_faces:
		expression = n+1
		_layout()
		return
	mode = n
	playing = true
	_layout()


func _toggle() -> void:
	playing = not playing
	play_button.text = "Pause" if playing else "Play"


func _choose(i: int) -> void:
	if compare_faces: _compare(false)
	at = posmod(i,6)
	if gallery:
		tab = 0 if frame==0 else 1
	gallery = false
	yaw = .12
	expression = 0
	zoom = 1.
	pitch = .04
	_layout()


func _gallery() -> void:
	gallery = true
	yaw = 0.
	zoom = 1.
	pitch = .04
	expression = 0
	_layout()


func _panel(n: int) -> void:
	tab = n
	if tab==0: frame = 0
	if tab==1: frame = 2
	if tab==2: frame = 2
	zoom = 1.
	_layout()


func _layout() -> void:
	for child in overlay.get_children():
		overlay.remove_child(child)
		child.queue_free()
	name_box = null
	note = null
	for i in 6:
		var actor: Portrait = actors[i]
		actor.visible = gallery or at==i
		actor.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if actor.visible else SubViewport.UPDATE_DISABLED
		if gallery:
			actor.position = Vector2(20+(i%3)*416,78+floorf(i/3.)*318)
			actor.size = Vector2(816,540)
			actor.scale = Vector2(.5,.5)
		elif i==at:
			actor.position = Vector2(384,70)
			actor.size = Vector2(1344,975)
			actor.scale = Vector2.ONE/1.5
	_text("H A Z E L E T T    V I L L A G E",22,5,271,20,12,GOLD)
	_text("Settler Workshop",21,21,240,41,28,MILK,true)
	if gallery:
		_button("Styled" if compare_faces else "Faces only",272,18,100,36,_compare_toggle,compare_faces).tooltip_text = "Compare the face shapes with matching hair and colors"
	var angles := ["Front","¾ view","Profile"] if compare_faces else ["Portrait","Outfit","Full body"]
	var actions := ["Neutral","Smile","Blink"] if compare_faces else ["Stand","Walk","Run"]
	for j in 3:
		_button(angles[j],392+101*j,18,96,36,_camera.bind(j), (j==frame if not compare_faces else is_equal_approx(yaw,[0.,.68,PI/2.][j])))
		_button(actions[j],731+93*j,18,88,36,_motion.bind(j),j==expression-1 if compare_faces else mode==j)
	play_button = _button("Pause" if playing else "Play",1030,18,92,36,_toggle)
	play_button.visible = not compare_faces
	_button("×",1212,18,48,36,_exit).tooltip_text = "Close the workshop"
	_button("?",1156,18,48,36,_help).tooltip_text = "Help"
	if gallery:
		_gallery_ui()
	else:
		_edit_ui()
	_pose()


func _gallery_ui() -> void:
	for i in 6:
		var x := 20+(i%3)*416
		var y := 78+floori(i/3.)*318
		_sheet(x,y+270,408,39,Color("#203635"))
		_text(cards[i].name,x+15,y+269,202,39,22,MILK,true)
		_text(OPTIONS.face[cards[i].face] if compare_faces else OPTIONS.style[cards[i].style],x+214,y+271,155,36,14,TEAL,false,true)
		_text("›",x+378,y+267,25,40,24,GOLD,true,true)
		var open := _button("",x,y,408,309,_choose.bind(i))
		open.tooltip_text = ("Edit " + str(cards[i].name)) if job=="" else ""
		open.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
		open.add_theme_stylebox_override("hover",_box(Color.TRANSPARENT,GOLD if job=="" else Color.TRANSPARENT,0))
		open.add_theme_stylebox_override("pressed",_box(Color(1.,1.,1.,.07),GOLD,0))


func _edit_ui() -> void:
	_sheet(0,70,384,650,Color("#f2e3c5"))
	_sheet(0,70,384,3,GOLD)
	_button("‹    All six",24,90,110,35,_gallery,false,true)
	_text(("MALE" if at<3 else "FEMALE")+"   /   LEAN",151,90,205,35,14,INK,false,true)
	_button("‹",24,140,39,44,_choose.bind(at-1),false,true)
	_button("›",320,140,39,44,_choose.bind(at+1),false,true)
	name_box = LineEdit.new()
	overlay.add_child(name_box)
	name_box.text = cards[at].name
	name_box.max_length = 16
	name_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_box.position = Vector2(70,136)
	name_box.size = Vector2(241,50)
	name_box.add_theme_font_override("font",serif)
	name_box.add_theme_font_size_override("font_size",25)
	name_box.add_theme_color_override("font_color",INK)
	name_box.add_theme_color_override("caret_color",INK)
	name_box.add_theme_stylebox_override("normal",_box(Color("#f9eed7")))
	name_box.add_theme_stylebox_override("focus",_box(MILK,INK))
	name_box.tooltip_text = "Type a name"
	name_box.text_changed.connect(_rename)
	name_box.text_submitted.connect(func(_s): name_box.release_focus())
	for i in 3:
		_button(["Features","Clothes","Movement"][i],24+113*i,201,109,38,_panel.bind(i),tab==i,true)
	_sheet(24,252,335,1,Color("#c4b18e"))
	match tab:
		0:
			_row("face","Face",269)
			_row("hair","Hair & hats",313)
			if at<3: _row("beard","Beard",357)
			_row("freckles","Detail",401 if at<3 else 357)
			_swatches("skin","Skin",456)
			_swatches("hair_dye","Hair",502)
			_swatches("eyes","Eyes",548)
			if at>=3: _text("Select the kerchief under Hair & hats.",25,402,336,32,14,INK)
		1:
			_row("coat","Top",269)
			_row("legs","Legs",318)
			_row("boots","Feet",367)
			_swatches("dye","Fabric",435)
			if cards[at].coat!=0: _swatches("trim","Trim",484)
			if cards[at].legs==1: _swatches("bottom","Legs",533)
			else: _text("Shorts use the fabric color.",25,531,338,28,14,INK)
		2:
			_row("style","Bearing",272)
			var cm := _text("Height     %d cm" % cards[at].height,26,335,332,34,17,INK)
			var height := HSlider.new()
			overlay.add_child(height)
			height.position = Vector2(26,377)
			height.size = Vector2(327,26)
			height.min_value = 155
			height.max_value = 195
			height.step = 1
			height.value = cards[at].height
			height.add_theme_stylebox_override("slider",_box(Color("#ae9a78"),Color.TRANSPARENT,3))
			height.value_changed.connect(func(v):
				cards[at].height=int(v)
				cm.text="Height     %d cm" % v
				_dirty()
				_pose())
			_text("155",26,404,100,24,13,INK)
			_text("195",326,404,40,24,13,INK)
			_text("EXPRESSION",26,455,330,30,13,INK)
			for j in 4:
				_button(["Auto","Neutral","Smile","Blink"][j],24+84*j,490,80,36,_expression.bind(j),j==expression,true)
			_text("Auto follows the selected bearing.",26,537,335,26,14,INK)
	_sheet(24,597,335,1,Color("#c4b18e"))
	_button("Restore preset",24,616,151,44,_restore,false,true)
	_button("Save all six",185,616,174,44,_save,true,true)
	note = _text(status if status!="" else "Changes apply only in this workshop.",20,670,344,28,14,INK,false,true)
	_button("Front",405,665,86,35,_turn_to.bind(0.))
	_button("Side",499,665,84,35,_turn_to.bind(PI*.5))
	_button("Back",591,665,84,35,_turn_to.bind(PI))
	_text("Drag to turn   ·   Scroll to zoom",953,665,303,35,15,MILK,false,true)


func _turn_to(angle: float) -> void:
	yaw = angle
	pitch = .04
	zoom = 1.
	_pose()


func _rename(value: String) -> void:
	var clean := value.strip_edges()
	cards[at].name = clean if not clean.is_empty() else _default(at).name
	_dirty()


func _expression(choice: int) -> void:
	expression = choice
	_layout()


func _restore() -> void:
	cards[at] = _default(at)
	actors[at].dress(cards[at])
	_dirty()
	_layout()


func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and active:
		_exit()


func _exit() -> void:
	if not dirty:
		get_tree().quit()
		return
	var confirm := ConfirmationDialog.new()
	add_child(confirm)
	confirm.title = "Unsaved changes"
	confirm.dialog_text = "Save your six settlers before leaving the workshop?"
	confirm.get_ok_button().text = "Save and close"
	confirm.add_button("Discard changes",true,"discard")
	confirm.custom_action.connect(func(_key): get_tree().quit())
	confirm.confirmed.connect(func():
		_save()
		if not dirty: get_tree().quit()
		confirm.queue_free())
	confirm.canceled.connect(confirm.queue_free)
	confirm.popup_centered()


func _help() -> void:
	var dialog := AcceptDialog.new()
	add_child(dialog)
	dialog.title = "Settler Workshop"
	dialog.dialog_text = "Faces only shows six heads in matching light. Choose an angle or expression.\nSelect Styled to return, or click a portrait to edit it.\nThe first row uses the male Lean rig, the second uses female Lean.\n\nFeatures    Face shape, hair and colors\nClothes      Change the outfit and dyes\nMovement  Height, bearing and expression\n\nDrag to turn. Scroll to zoom. Press Space to pause or play.\nEsc returns to all six. Ctrl + S saves all six locally.\n\nThese portraits are separate from your village saves."
	dialog.confirmed.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.popup_centered()


func _input(event: InputEvent) -> void:
	if not active or job!="": return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.ctrl_pressed and event.keycode==KEY_S:
			_save()
			return
		if is_instance_valid(name_box) and name_box.has_focus():
			if event.keycode==KEY_ESCAPE: name_box.release_focus()
			return
		match event.keycode:
			KEY_SPACE:
				if not compare_faces: _toggle()
			KEY_ESCAPE:
				if not gallery: _gallery()
				else: _exit()
			KEY_LEFT:
				if not gallery: _choose(at-1)
			KEY_RIGHT:
				if not gallery: _choose(at+1)
	if gallery or not event is InputEventMouse: return
	if event.position.x < 384 or event.position.y < 72 or event.position.y > 660: return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		yaw += event.relative.x*.009
		pitch = clampf(pitch+event.relative.y*.004,-.49,.59)
		_pose()
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		zoom = clampf(zoom*(1.1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else .91),.63,2.)
		_pose()


func _decode(raw: Variant) -> Array:
	if not raw is Dictionary or raw.get("version")!=1 or not raw.get("people") is Array or raw.people.size()!=6: return []
	var valid := []
	for i in 6:
		var card: Variant = raw.people[i]
		if not card is Dictionary or not card.get("name") is String: return []
		var clean := _default(i)
		var title: String = card.name.strip_edges()
		if title.is_empty() or title.length()>16: return []
		clean.name = title
		for k in KEYS:
			if k=="name": continue
			var value: Variant = card.get(k)
			if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(value) or value!=int(value): return []
			var limits := {"height":196,"coat":3,"hair":3,"beard":2 if i<3 else 1}
			var top: int = limits.get(k,0)
			if top==0: top = PAL[k].size() if k in PAL else OPTIONS[k].size()
			if value<(155 if k=="height" else 0) or value>=top: return []
			clean[k] = int(value)
		valid.append(clean)
	return valid


func _read_cards() -> void:
	for file in [card_file,card_file+".bak"]:
		if not FileAccess.file_exists(file): continue
		var valid := _decode(JSON.parse_string(FileAccess.get_file_as_string(file)))
		if not valid.is_empty():
			cards = valid
			return


func _commit() -> bool:
	var payload := JSON.stringify({"version":1,"people":cards},"  ")
	var fresh := FileAccess.open(card_file+".new",FileAccess.WRITE)
	if not fresh: return false
	fresh.store_string(payload)
	fresh.flush()
	fresh.close()
	var read_back := _decode(JSON.parse_string(FileAccess.get_file_as_string(card_file+".new")))
	if read_back!=cards: return false
	if FileAccess.file_exists(card_file):
		if DirAccess.rename_absolute(card_file,card_file+".bak")!=OK: return false
	var ok := DirAccess.rename_absolute(card_file+".new",card_file)==OK
	if not ok and FileAccess.file_exists(card_file+".bak"):
		DirAccess.rename_absolute(card_file+".bak",card_file)
	return ok


func _save() -> void:
	if _commit():
		dirty = false
		status = "All six settlers saved on this computer."
	else:
		status = "Could not save. Check your free space."
	if is_instance_valid(note): note.text = status


func _proof() -> void:
	if job=="film":
		playing = false
		await _reel()
		return
	await _shot("gallery")
	# Exercise the actual gallery button, including the signal bound per slot.
	var tiles := overlay.get_children().filter(func(n): return n is Button and n.size.y>300.)
	if tiles.size()!=6:
		failures+=1
	else:
		tiles[3].pressed.emit()
		if gallery or at!=3: failures+=1
	_gallery()
	var initial := cards.duplicate(true)
	# Exercise all head, hair and beard pairings on each independent rig.
	var pairs := 0
	for i in 6:
		var actor: Portrait = actors[i]
		for f in 3:
			for hair in 3:
				for beard in (2 if i<3 else 1):
					var test: Dictionary = cards[i].duplicate()
					test.face = f
					test.hair = hair
					test.beard = beard
					actor.dress(test)
					for slot in 3:
						if actor.heads[slot].visible!=(f==slot): failures+=1
						for style in [1,2]:
							if actor.parts["Hair%dFor%d"%[style,slot]].visible!=(slot==f and style==hair): failures+=1
						if i<3 and actor.parts["Beard%d"%slot].visible!=(slot==f and beard==1): failures+=1
					pairs+=1
		actor.dress(cards[i])
	print("FITTINGS ",pairs," combinations")

	_compare_toggle()
	clock = 1.24
	_pose()
	await _shot("sculpts")
	_camera(1)
	await _shot("angles")
	_camera(2)
	await _shot("profiles")
	_camera(0)
	_motion(1)
	await _shot("sixsmiles")
	_motion(2)
	await _shot("sixblinks")
	_compare_toggle()
	if cards!=initial: failures+=1
	for i in 6:
		_choose(i)
		if i==0: await _shot("features")
		var before: Dictionary = cards[at].duplicate(true)
		for k in ["face","hair","coat"]:
			for j in 3: _change(k,1)
		for k in ["boots","legs","freckles"]:
			_change(k,1)
			_change(k,-1)
		if cards[i]!=before: failures+=1
		for height in [155,195]:
			cards[i].height = height
			_pose()
			if absf(actors[i].person.scale.y-height/184.)>.0001: failures+=1
		cards[i].height=before.height
		_panel(1)
		if i==3: await _shot("styles")
		_panel(2)
		if i==1: await _shot("motion")
		for f in 3:
			mode = f
			for step in 36:
				clock = step/30.
				_pose()
				var actor: Portrait = actors[at]
				if not actor.rig.get_bone_global_pose(actor.head).is_finite(): failures+=1
		_panel(0)
		mode = 0
		clock = 1.3
	_rename("Juniper")
	_change("face",1)
	_set_choice("dye",3)
	_set_choice("style",2)
	_save()
	var check := cards.duplicate(true)
	if dirty: failures+=1
	cards.clear()
	_read_cards()
	if cards!=check: failures+=1
	for i in 6:
		at = i
		_restore()
	_save()
	if dirty: failures+=1
	if not _decode({"version":1,"people":[{},{}]}).is_empty(): failures+=1
	var broken := cards.duplicate(true)
	broken[1].coat = 500
	if not _decode({"version":1,"people":broken}).is_empty(): failures+=1
	_gallery()
	expression = 3
	_pose()
	await _shot("blink")
	expression = 2
	_pose()
	await _shot("smile")
	expression = 0
	frame = 1
	_layout()
	await _shot("outfits")
	frame = 2
	_layout()
	await _shot("full")
	yaw = PI
	_pose()
	await _shot("rear")
	yaw = .54
	mode = 2
	clock = .62
	frame = 2
	_layout()
	await _shot("running")
	print("WORKSHOP COMPLETE 6 portraits, 648 motion samples, ",failures," failures")
	get_tree().quit(failures)


func _reel() -> void:
	# Fixed-rate portrait review. The first pass holds the head still in
	# the same light, then the four replacement faces play their own idles.
	_compare_toggle()
	for shot in 8:
		if shot in [2,3,4,5]:
			var id: int = [1,2,5,3][shot-2]
			_choose(id)
			_panel(0)
			_set_choice("hair",0)
			_set_choice("beard",0)
			_set_choice("skin",[2,3,1,1][shot-2])
			_set_choice("hair_dye",[0,6,1,0][shot-2])
			zoom = 1.02
		elif shot==6:
			_gallery()
		elif shot==7:
			_compare_toggle()
			_camera(1)
			_motion(1)
		for i in 90:
			var u := i/89.
			clock = 1.5+shot*3.0+i/30.
			if shot<=1:
				var t := (shot*90.+i)/179.
				yaw = 1.56*smoothstep(.07,.48,t)*(1.-smoothstep(.54,.97,t))
				for b in overlay.get_children():
					if b is Button and b.text in ["Front","¾ view","Profile"]:
						var active_angle := "Profile" if yaw>1.18 else ("Front" if yaw<.26 else "¾ view")
						b.add_theme_stylebox_override("normal",_box(GOLD if b.text==active_angle else INK))
						b.add_theme_color_override("font_color",BASE if b.text==active_angle else MILK)
			elif shot<6:
				yaw = (.69 if shot%2==0 else -.69)*cos(PI*u)
				# Include a natural blink in each solo shot.
				clock = 2.4-at*1.731+i/30.
			elif shot==6:
				yaw = .25*cos(PI*u)
			else:
				yaw = .68
			play_button.text = "Pause"
			_pose()
			if i==0:
				for j in 3: await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var photo := get_viewport().get_texture().get_image()
			if photo.save_jpg(out.path_join("take%04d.jpg" % (shot*90+i)),.97)!=OK:
				failures+=1
				break
		if shot in [2,3,4,5]: _restore()
	print("FILM COMPLETE ", failures," failures")
	get_tree().quit(failures)
