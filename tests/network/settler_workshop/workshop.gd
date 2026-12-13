extends Control
## A standalone fitting room for sixteen private rigs. This scene never loads player cards or village saves.
const Portrait = preload("portrait.gd")
const DEFAULTS := [
	["Rowan",0,1,2,0,1,2,0,3,5,2,180,1,1,1,0],
	["Silas",1,0,7,1,3,1,1,6,0,1,190,0,1,1,3],
	["Ellis",2,0,6,0,4,1,0,0,2,0,175,0,1,1,1],
	["Nell",2,1,3,0,0,2,3,5,6,2,165,1,1,1,2],
	["Ada",0,0,0,0,5,1,1,1,0,1,177,0,1,1,0],
	["June",1,0,1,0,2,2,2,0,2,3,172,1,1,1,5]]
const BODY_KEYS := ["name","face","hair","hair_dye","beard","skin","coat","eyes","dye","trim","style","height","freckles","boots","legs","bottom"]
const GEAR_KEYS := ["hat","scarf","pack","hat_dye","scarf_dye","pack_dye"]
const OPTIONS := {"ancestry":["Human","Delver"],"whiskers":["Cropped","Bushy","Long"],"plaits":["None","Twin plaits"],"hat":["None","Frontier hat","Kerchief"],"scarf":["None","Trail scarf"],"pack":["None","Rucksack"],"legs":["Original shorts","Work trousers"],"boots":["Barefoot","Leather boots"],"face":["Classic","Defined","Full"],"beard":["Clean shaven","Full beard"],"freckles":["Clear","Freckles"],"style":["Easygoing","Confident","Cheerful","Reserved"]}
const PAL := {"hat_dye":Portrait.FELT,"scarf_dye":Portrait.DYES,"pack_dye":Portrait.LEATHER,"bottom":Portrait.PANTS,"skin":Portrait.TONES,"hair_dye":Portrait.LOCKS,"eyes":Portrait.EYES,"dye":Portrait.DYES,"trim":Portrait.EDGE}
const CLOTHES := ["coat","legs","boots","dye","trim","bottom"]
const FORGE := [3,1,1,1,0,1]
var card_file := "user://SettlerWorkshop-v5.json"
var kin_file := "user://SettlerWorkshop-v4.json"
var build_file := "user://SettlerWorkshop-v3.json"
var gear_file := "user://SettlerWorkshop-v2.json"
var lineup: Array[Portrait] = []
var folder: String
var legacy_file := "user://SettlerWorkshop-v1.json"
var turning := false
var turn_button: Button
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
	folder = OS.get_environment("HV_CHARACTERS")
	if folder=="": folder = OS.get_executable_path().get_base_dir().path_join("Characters")
	for i in 6: cards.append(_default(i))
	if job=="":
		_read_cards()
	else:
		card_file = "user://SettlerWorkshop-test-clothes.json"
		kin_file = "user://SettlerWorkshop-test-kin.json"
		build_file = "user://SettlerWorkshop-test-build.json"
		gear_file = "user://SettlerWorkshop-test-gear.json"
		legacy_file = "user://SettlerWorkshop-test-legacy.json"
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text("H A Z E L E T T    V I L L A G E",365,266,550,28,15,GOLD,false,true)
	var loading := _text("Opening the workshop…",338,308,604,65,32,MILK,true,true)
	_sheet(464,403,352,4,INK)
	var progress := ColorRect.new()
	progress.color = GOLD
	progress.position = Vector2(464,403)
	overlay.add_child(progress)
	for i in 6:
		await get_tree().process_frame
		var actor := Portrait.new()
		actor.visible = false
		add_child(actor)
		actor.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		move_child(actor,1)
		actor.size = Vector2(412,300)
		if not actor.setup(folder.path_join("Workshop_%s.glb"%("M" if i<3 else "F")),i):
			loading.add_theme_font_size_override("font_size",20)
			loading.text = "Check the two Workshop models in the Characters folder."
			push_error("Workshop model could not be fitted")
			if job!="": get_tree().quit(1)
			return
		actors.append(actor)
		actor.dress(cards[i])
		if actor.fit_error!="":
			loading.text = actor.fit_error
			loading.add_theme_font_size_override("font_size",21)
			push_error(actor.fit_error)
			if job!="": get_tree().quit(1)
			return
		loading.text = "Fitting settlers     %d / 6" % (i+1)
		progress.size = Vector2(352.*(i+1)/6.,4)
	active = true
	playing = job==""
	_layout()
	if job!="":
		DirAccess.make_dir_recursive_absolute(out)
		call_deferred("_proof")


func _default(i: int) -> Dictionary:
	var item := {}
	for j in BODY_KEYS.size(): item[BODY_KEYS[j]] = DEFAULTS[i][j]
	# A new settler always starts bareheaded. Colors do not equip items.
	item.merge({"ancestry":0,"delver_height":132,"whiskers":2,"plaits":1,"build":0,"hat":0,"scarf":0,"pack":0,"hat_dye":0,"scarf_dye":item.trim,"pack_dye":0})
	item.spare = FORGE.duplicate()
	return item


func _change_kin(card: Dictionary, ancestry: int) -> void:
	if card.ancestry==ancestry: return
	var old := []
	for j in CLOTHES.size():
		var key: String = CLOTHES[j]
		old.append(card[key])
		card[key] = card.spare[j]
	card.spare = old
	card.ancestry = ancestry


func _starter() -> void:
	var original := _default(at)
	_change_kin(original,cards[at].ancestry)
	for key in CLOTHES: cards[at][key] = original[key]
	actors[at].dress(cards[at])
	_dirty()
	_camera(2)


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
	if not active or compare_faces or (not playing and not turning): return
	if playing: clock += delta
	if turning: yaw = wrapf(yaw+.74*delta,-PI,PI)
	_pose()


func _pose() -> void:
	if not lineup.is_empty():
		for look in lineup:
			look.pose(clock,mode,2,yaw,pitch,zoom,expression)
		return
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
	if key=="coat": return actors[at].settings.outfits + ["Forge vest"]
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
	if cards[at][key]==value: return
	var target: int = value if key=="build" else cards[at].build
	target += 4*(value if key=="ancestry" else cards[at].ancestry)
	if key in ["build","ancestry"] and not actors[at].can_fit(target):
		status = actors[at].fit_error
		_layout()
		return
	if key=="ancestry": _change_kin(cards[at],value)
	else: cards[at][key] = value
	if key=="ancestry":
		frame = 2
		zoom = 1.
		yaw = .16
	if key in ["hat","pack","scarf"]:
		# Inspect the piece immediately, including after removing it.
		turning = false
		frame = 0 if key=="hat" else 1
		yaw = PI-.32 if key=="pack" else .24
		pitch = .07
		zoom = 1.
	actors[at].dress(cards[at])
	_dirty()
	_layout()


func _dirty() -> void:
	dirty = true
	status = "Changes stay here until you save."
	if is_instance_valid(note): note.text = status


func _compare(enable: bool) -> void:
	turning = false
	compare_faces = enable
	expression = 1 if enable else 0
	for i in 6:
		var preview: Dictionary = cards[i].duplicate()
		if enable:
			# Same frame, lighting, dyes, pose and expression for all three
			# shapes. None of these changes touch the editable cards.
			for k in ["ancestry","build","hat","pack","scarf","hair","beard","freckles","hair_dye","eyes","style","dye","trim"]:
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
	if not lineup.is_empty(): _clear_lineup()
	if compare_faces: _compare(false)
	at = posmod(i,6)
	if gallery:
		tab = 0 if frame==0 else 1
	turning = false
	gallery = false
	yaw = .12
	expression = 0
	zoom = 1.
	pitch = .04
	_layout()


func _gallery() -> void:
	turning = false
	gallery = true
	yaw = 0.
	zoom = 1.
	pitch = .04
	expression = 0
	_layout()


func _panel(n: int) -> void:
	tab = n
	frame = [0,2,1,2][tab]
	if tab!=2 and absf(yaw)>2.1: yaw = .14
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
		actor.visible = lineup.is_empty() and (gallery or at==i)
		actor.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if actor.visible else SubViewport.UPDATE_DISABLED
		if gallery:
			actor.position = Vector2(20+(i%3)*416,78+floorf(i/3.)*318)
			actor.size = Vector2(816,540)
			actor.scale = Vector2(.5,.5)
		elif i==at:
			actor.position = Vector2(384,70)
			actor.size = Vector2(1344,870)
			actor.scale = Vector2.ONE/1.5
	_text("H A Z E L E T T    V I L L A G E",22,5,271,20,12,GOLD)
	_text("Settler Workshop",21,21,248,41,26,MILK,true)
	if not lineup.is_empty():
		_lineup_ui()
		_pose()
		return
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
		_text(OPTIONS.face[cards[i].face] if compare_faces else "%s   ·   %d cm" % [OPTIONS.ancestry[cards[i].ancestry],_cm(cards[i])],x+214,y+271,155,36,14,TEAL,false,true)
		_text("›",x+378,y+267,25,40,24,GOLD,true,true)
		var open := _button("",x,y,408,309,_choose.bind(i))
		open.tooltip_text = ("Edit " + str(cards[i].name)) if job=="" else ""
		open.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
		open.add_theme_stylebox_override("hover",_box(Color.TRANSPARENT,GOLD if job=="" else Color.TRANSPARENT,0))
		open.add_theme_stylebox_override("pressed",_box(Color(1.,1.,1.,.07),GOLD,0))


func _cm(card: Dictionary) -> int:
	return card.delver_height if card.ancestry==1 else card.height


func _edit_ui() -> void:
	_button("Side by side",403,132,193,35,_show_lineup.bind(true))
	var dwarf: bool = cards[at].ancestry==1
	for j in 2:
		_button(OPTIONS.ancestry[j],403+j*99,88,94,36,_set_choice.bind("ancestry",j),j==cards[at].ancestry).tooltip_text = "Each ancestry remembers its clothes"
	_sheet(0,70,384,650,Color("#f2e3c5"))
	_sheet(0,70,384,3,GOLD)
	_button("‹    All six",24,90,110,35,_gallery,false,true)
	var brief: bool = tab==0 and cards[at].hat!=0
	var summary: String = Portrait.BUILDS[cards[at].build]
	if not brief: summary = ("Male" if at<3 else "Female")+"    ·    "+summary
	_button(summary+"   ›",144,90,110 if brief else 215,35,_panel.bind(3),false,true).tooltip_text = "Change build and height"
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
	for i in 4:
		var b := _button(["Features","Clothes","Accessories","Body"][i],[20,105,184,289][i],201,[81,75,101,75][i],38,_panel.bind(i),tab==i,true)
		b.add_theme_font_size_override("font_size",14)
	_sheet(24,252,335,1,Color("#c4b18e"))
	match tab:
		0:
			_row("face","Face",269)
			_row("hair","Hair",313)
			if at<3: _row("whiskers" if dwarf else "beard","Beard",357)
			elif dwarf: _row("plaits","Braids",357)
			_row("freckles","Detail",401 if at<3 or dwarf else 357)
			_swatches("skin","Skin",456)
			_swatches("hair_dye","Hair",502)
			_swatches("eyes","Eyes",548)
			if cards[at].hat!=0:
				_button("Show hair",263,90,96,35,_set_choice.bind("hat",0),false,true)
		1:
			_button("Delver starter" if dwarf else "Human starter",403,176,193,35,_starter)
			_row("coat","Top",269)
			_row("legs","Legs",318)
			_row("boots","Feet",367)
			_swatches("dye","Fabric",435)
			if cards[at].coat!=0: _swatches("trim","Trim",484)
			if cards[at].legs==1: _swatches("bottom","Legs",533)
			else: _text("Shorts use the fabric color.",25,531,338,28,14,INK)
		2:
			_gear_row("hat","Head",267)
			_swatches("hat_dye","Hat color",308)
			_sheet(24,353,335,1,Color("#d3c5a6"))
			_gear_row("scarf","Neck",365)
			_swatches("scarf_dye","Scarf",406)
			_sheet(24,451,335,1,Color("#d3c5a6"))
			_gear_row("pack","Back",463)
			_swatches("pack_dye","Leather",504)
			_button("Remove all accessories",24,548,335,36,_strip_gear,false,true)
		3:
			_text("BUILD",26,262,80,26,13,INK)
			for i in 4:
				var b := _button(Portrait.BUILDS[i],24+84*i,290,80,35,_set_choice.bind("build",i),cards[at].build==i,true)
				b.add_theme_font_size_override("font_size",14)
			_button("Compare all four",24,334,332,36,_show_lineup,false,true).tooltip_text = "See this outfit and movement on every build"
			var cm := _text("Height     %d cm" % _cm(cards[at]),26,381,332,30,17,INK)
			var height := HSlider.new()
			overlay.add_child(height)
			height.position = Vector2(26,410)
			height.size = Vector2(327,26)
			height.min_value = 117 if dwarf else 155
			height.max_value = 147 if dwarf else 195
			height.step = 1
			height.value = _cm(cards[at])
			height.add_theme_stylebox_override("slider",_box(Color("#ae9a78"),Color.TRANSPARENT,3))
			height.value_changed.connect(func(v):
				cards[at]["delver_height" if dwarf else "height"]=int(v)
				cm.text="Height     %d cm" % v
				_dirty()
				_pose())
			_text("117" if dwarf else "155",26,435,100,24,13,INK)
			_text("147" if dwarf else "195",326,435,40,24,13,INK)
			_row("style","Bearing",465)
			_text("EXPRESSION",26,510,330,25,13,INK)
			for j in 4:
				_button(["Auto","Neutral","Smile","Blink"][j],24+84*j,539,80,36,_expression.bind(j),j==expression,true)
	_sheet(24,597,335,1,Color("#c4b18e"))
	_button("Restore preset",24,616,151,44,_restore,false,true)
	_button("Save all six",185,616,174,44,_save,true,true)
	note = _text(status if status!="" else "Changes apply only in this workshop.",20,670,344,28,14,INK,false,true)
	_button("Front",405,665,86,35,_turn_to.bind(0.))
	_button("Side",499,665,84,35,_turn_to.bind(PI*.5))
	_button("Back",591,665,84,35,_turn_to.bind(PI))
	turn_button = _button("Stop turn" if turning else "Auto turn",685,665,104,35,_toggle_turn,turning)
	_text("Drag to turn   ·   Scroll to zoom",953,665,303,35,15,MILK,false,true)


func _clear_lineup() -> void:
	for look in lineup:
		look.visible = false
		look.queue_free()
	lineup.clear()


func _show_lineup(pair:=false) -> void:
	if not lineup.is_empty(): return
	var original: Portrait = actors[at]
	for build in (2 if pair else 4):
		if not original.can_fit(cards[at].build+4*build if pair else build+4*cards[at].ancestry):
			status = original.fit_error
			_layout()
			return
	# These previews have independent poses and dyes. Keep the actual card
	# out of the comparison until the player chooses a build.
	for build in (2 if pair else 4):
		var look := Portrait.new()
		add_child(look)
		move_child(look,1)
		look.shared_scale = pair
		look.position = Vector2(16+(628 if pair else 314)*build,80)
		look.size = Vector2(930 if pair else 459,741)
		look.scale = Vector2.ONE/1.5
		lineup.append(look)
		if not look.setup(folder.path_join("Workshop_%s.glb"%("M" if at<3 else "F")),at):
			status = "Check the Characters folder."
			_clear_lineup()
			_layout()
			return
		var preview: Dictionary = cards[at].duplicate()
		if pair: _change_kin(preview,build)
		else: preview.build = build
		look.dress(preview)
	yaw = .08
	pitch = .035
	zoom = 1.
	frame = 2
	turning = false
	_layout()


func _finish_lineup(build: int = -1) -> void:
	var key := "ancestry" if lineup.size()==2 else "build"
	_clear_lineup()
	turning = false
	if build>=0 and build!=cards[at][key]:
		_set_choice(key,build)
	else:
		_layout()


func _lineup_ui() -> void:
	_button("‹   Return",272,18,100,36,_finish_lineup)
	for j in 3:
		var angle: float = [0.,PI*.5,PI][j]
		_button(["Front","Side","Back"][j],392+101*j,18,96,36,_turn_to.bind(angle))
		_button(["Stand","Walk","Run"][j],731+93*j,18,88,36,_motion.bind(j),j==mode)
	play_button = _button("Pause" if playing else "Play",1030,18,92,36,_toggle)
	_button("×",1212,18,48,36,_exit).tooltip_text = "Close the workshop"
	_button("?",1156,18,48,36,_help).tooltip_text = "Help"
	var pair := lineup.size()==2
	var width := 620 if pair else 306
	for i in lineup.size():
		var x := 16+(width+8)*i
		var selected: bool = i==(cards[at].ancestry if pair else cards[at].build)
		_sheet(x,574,width,49,GOLD if selected else Color("#203635"))
		var label: String = "%s    ·    %d cm" % [OPTIONS.ancestry[i],_cm(lineup[i].data)] if pair else Portrait.BUILDS[i]
		_text(label,x+16,576,width-126,44,22,BASE if selected else MILK,true)
		_text("Current" if selected else "Choose   ›",x+width-112,575,107,46,15,BASE if selected else TEAL,false,true)
		var pick := _button("",x,574,width,49,_finish_lineup.bind(i))
		pick.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
		pick.add_theme_stylebox_override("hover",_box(Color(1.,1.,1.,.10),GOLD,0))
		pick.add_theme_stylebox_override("pressed",_box(Color(1.,1.,1.,.16),GOLD,0))
	_text("%s    ·    %d cm" % [cards[at].name,_cm(cards[at])],28,643,382,49,23,MILK,true)
	_text("Same build and scale   ·   Drag to turn both" if pair else "Drag to turn all four. Click a name to choose a build.",412,646,540,44,16,TEAL,false,true)
	turn_button = _button("Stop turn" if turning else "Auto turn",1096,646,159,43,_toggle_turn,turning)


func _gear_row(key: String,title: String,y: int) -> void:
	_text(title,26,y,76,34,15,INK)
	var choices: Array = OPTIONS[key]
	for i in choices.size():
		var x: int = [106,174,278][i] if key=="hat" else 106+i*128
		var width: int = [64,100,81][i] if key=="hat" else 124
		var b := _button(choices[i],x,y,width,34,_set_choice.bind(key,i),cards[at][key]==i,true)
		b.add_theme_font_size_override("font_size",14)


func _strip_gear() -> void:
	var card: Dictionary = cards[at]
	if not (card.hat or card.scarf or card.pack): return
	for key in ["hat","scarf","pack"]: card[key] = 0
	actors[at].dress(card)
	turning = false
	frame = 1
	yaw = .12
	zoom = 1.
	_dirty()
	_layout()


func _toggle_turn() -> void:
	turning = not turning
	_layout()


func _turn_to(angle: float) -> void:
	if turning: _toggle_turn()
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
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		if active: _exit()
		else: get_tree().quit()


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
	dialog.dialog_text = "Faces only shows six heads in matching light. Choose an angle or expression.\nSelect Styled to return, or click a portrait to edit it.\nThe first row uses male bodies and the second uses female bodies.\n\nHuman / Delver    Switch ancestry and keep both heights and outfits.\nFeatures    Face shape, hair and colors\nClothes      Change the outfit and dyes\nAccessories    Headwear, scarf and rucksack\nBody          Build, height, bearing and expression\nCompare all four shows the same person and outfit in motion.\n\nDrag to turn. Scroll to zoom. Auto turn works while paused.\nEsc returns to all six. Ctrl + S saves all six locally.\n\nThese portraits are separate from your village saves."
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
				if not lineup.is_empty(): _finish_lineup()
				elif not gallery: _gallery()
				else: _exit()
			KEY_LEFT:
				if not gallery and lineup.is_empty(): _choose(at-1)
			KEY_RIGHT:
				if not gallery and lineup.is_empty(): _choose(at+1)
	if gallery or not event is InputEventMouse: return
	if not lineup.is_empty():
		if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT and event.position.y>79 and event.position.y<575:
			if turning: _toggle_turn()
			yaw += event.relative.x*.009
			_pose()
		return
	if event.position.x < 384 or event.position.y < 72 or event.position.y > 650: return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		if turning: _toggle_turn()
		yaw += event.relative.x*.009
		pitch = clampf(pitch+event.relative.y*.004,-.49,.59)
		_pose()
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		zoom = clampf(zoom*(1.1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else .91),.63,2.)
		_pose()


func _decode(raw: Variant) -> Array:
	if not raw is Dictionary or not raw.get("people") is Array or raw.people.size()!=6: return []
	# JSON numbers may be floats, while array membership is type-sensitive.
	if typeof(raw.get("version")) not in [TYPE_FLOAT,TYPE_INT]: return []
	if raw.version!=1 and raw.version!=2 and raw.version!=3 and raw.version!=4 and raw.version!=5: return []
	var legacy: bool = raw.version==1
	var valid := []
	for i in 6:
		var card: Variant = raw.people[i]
		if not card is Dictionary or not card.get("name") is String: return []
		var clean := _default(i)
		var title: String = card.name.strip_edges()
		if title.is_empty() or title.length()>16: return []
		clean.name = title
		var keys := BODY_KEYS.duplicate()
		if not legacy: keys.append_array(GEAR_KEYS)
		if raw.version>=3: keys.append("build")
		if raw.version>=4: keys.append_array(["ancestry","delver_height","plaits","whiskers"])
		for k in keys:
			if k=="name": continue
			var value: Variant = card.get(k)
			if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(value) or value!=int(value): return []
			var limits := {"delver_height":148,"build":Portrait.BUILDS.size(),"height":196,"coat":4 if raw.version==5 else 3,"hair":3 if legacy else 2,"beard":2 if i<3 else 1}
			var top: int = limits.get(k,0)
			if top==0: top = PAL[k].size() if k in PAL else OPTIONS[k].size()
			if value<(155 if k=="height" else (117 if k=="delver_height" else 0)) or value>=top: return []
			clean[k] = int(value)
		if legacy:
			# V1 saved a hat as hairstyle 2, including two supplied presets.
			# Start without headwear and leave the original V1 file intact.
			if clean.hair==2: clean.hair = 0
			clean.scarf = 1 if clean.coat==2 else 0
			clean.scarf_dye = clean.trim
		if raw.version==5:
			var spare: Variant = card.get("spare")
			if not spare is Array or spare.size()!=CLOTHES.size(): return []
			for j in CLOTHES.size():
				var value: Variant = spare[j]
				if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(value) or value!=int(value): return []
				if value<0 or value>=[4,2,2,Portrait.DYES.size(),Portrait.EDGE.size(),Portrait.PANTS.size()][j]: return []
				clean.spare[j] = int(value)
		elif clean.ancestry==1:
			# Existing Delvers keep their saved outfit. Restore their old shared look on Human too.
			for j in CLOTHES.size(): clean.spare[j] = clean[CLOTHES[j]]
		valid.append(clean)
	return valid


func _read_file(path: String) -> Array:
	# A malformed primary file must not prevent loading the previous copy.
	var parsed := JSON.new()
	if parsed.parse(FileAccess.get_file_as_string(path))!=OK: return []
	return _decode(parsed.data)


func _read_cards() -> void:
	for file in [card_file,card_file+".bak",kin_file,kin_file+".bak",build_file,build_file+".bak",gear_file,gear_file+".bak",legacy_file,legacy_file+".bak"]:
		if not FileAccess.file_exists(file): continue
		var valid := _read_file(file)
		if not valid.is_empty():
			cards = valid
			return


func _commit() -> bool:
	if cards.size()!=6: return false
	var payload := JSON.stringify({"version":5,"people":cards},"  ")
	var fresh := FileAccess.open(card_file+".new",FileAccess.WRITE)
	if not fresh: return false
	fresh.store_string(payload)
	fresh.flush()
	fresh.close()
	var read_back := _read_file(card_file+".new")
	if read_back!=cards: return false
	if FileAccess.file_exists(card_file) and not _read_file(card_file).is_empty():
		if DirAccess.rename_absolute(card_file,card_file+".bak")!=OK: return false
	# On failure the known-good backup stays readable, even if this save
	# was requested immediately after recovery from a corrupt primary.
	return DirAccess.rename_absolute(card_file+".new",card_file)==OK


func _save() -> void:
	if _commit():
		dirty = false
		status = "All six settlers saved on this computer."
	else:
		status = "Could not save. Check your free space."
	if is_instance_valid(note): note.text = status


func _proof() -> void:
	if job in ["spring","beards"]:
		await _spring_reel()
		return
	if job=="hair":
		await _hair_review()
		return
	if job=="kinfaces":
		await _kin_faces()
		return
	if job=="dvfilm":
		await _delver_film()
		return
	if job=="delvers":
		await _delvers()
		return
	if job=="cards":
		await _check_cards()
		return
	if job=="motion":
		await _build_reel()
		return
	if job=="builds":
		await _build_proof()
		return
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
	var v1 := initial.duplicate(true)
	for i in 6:
		v1[i].erase("build")
		if cards[i].hat!=0 or cards[i].scarf!=0 or cards[i].pack!=0: failures+=1
		for k in GEAR_KEYS: v1[i].erase(k)
		v1[i].hair = 2
		v1[i].coat = 2
	var migrated := _decode(JSON.parse_string(JSON.stringify({"version":1,"people":v1})))
	if migrated.size()!=6: failures+=1
	for item in migrated:
		if item.hat!=0 or item.hair!=0 or item.scarf!=1: failures+=1
	var pairs := 0
	var garments := 0
	const ITEMS := {"Pack":"pack","Scarf":"scarf","Trousers":"legs","Boots":"boots"}
	for i in 6:
		var actor: Portrait = actors[i]
		var test: Dictionary = cards[i].duplicate()
		for f in 3:
			for hair in 2:
				for hat in 3:
					for beard in (2 if i<3 else 1):
						test.face = f
						test.hair = hair
						test.hat = hat
						test.beard = beard
						actor.dress(test)
						for slot in 3:
							if actor.heads[slot].visible!=(f==slot): failures+=1
							if actor.parts["Hair1For%d"%slot].visible!=(slot==f and hair==1 and hat==0): failures+=1
							if actor.parts["HatHairFor%d"%slot].visible!=(slot==f and hair==1 and hat==1): failures+=1
							for j in [1,2]:
								if actor.parts["Hat%dFor%d"%[j,slot]].visible!=(f==slot and hat==j): failures+=1
							if i<3 and actor.parts["Beard%d"%slot].visible!=(slot==f and beard==1): failures+=1
						if test.hair!=hair: failures+=1
						pairs+=1
		for coat in 3:
			for flags in 16:
				test.coat = coat
				test.legs = flags&1
				test.boots = (flags>>1)&1
				test.pack = (flags>>2)&1
				test.scarf = (flags>>3)&1
				actor.dress(test)
				for j in 3:
					if actor.parts["Straps%d"%j].visible!=(j==coat and test.pack==1): failures+=1
					if j and actor.parts["Outfit%d"%j].visible!=(j==coat): failures+=1
				for key in ITEMS:
					var option: String = ITEMS[key]
					if actor.parts[key].visible!=(test[option]==1): failures+=1
				garments+=1
		actor.dress(cards[i])
	print("FITTINGS ",pairs," head combinations and ",garments," clothing combinations")
	_choose(0)
	_panel(2)
	var choice := overlay.get_children().filter(func(n): return n is Button and n.text=="Frontier hat")
	if choice.size()!=1:
		failures+=1
	else:
		choice[0].pressed.emit()
		if cards[0].hat!=1 or cards[0].hair!=1: failures+=1
		await _shot("headwear")
	_set_choice("pack",1)
	await _shot("gearback")
	_turn_to(.24)
	await _shot("gearfront")
	_set_choice("scarf",1)
	await _shot("gearlayers")
	_strip_gear()
	if cards!=initial: failures+=1
	_gallery()
	for i in 6:
		var card: Dictionary = cards[i]
		card.pack = 1
		card.scarf = int(i%2==0)
		card.hat = 1 if i<3 else 2
		card.hat_dye = i
		card.hair = 1
		actors[i].dress(card)
	frame = 1
	_layout()
	await _shot("fittings")
	yaw = PI
	_pose()
	await _shot("packs")
	yaw = PI*.5
	_pose()
	await _shot("gearSide")
	mode = 2
	clock = .54
	yaw = .47
	_pose()
	await _shot("gearRun")
	yaw = 2.65
	_pose()
	await _shot("gearRunBack")
	mode = 0
	frame = 0
	yaw = 0.
	_layout()
	await _shot("hats")
	for i in 6:
		cards[i].hat = 2 if i<3 else 1
		actors[i].dress(cards[i])
	_pose()
	await _shot("hats2")
	# Examine base, vest and shirt strap paths at both ends of the height slider.
	for i in 6:
		cards[i].hat = 0
		cards[i].coat = i%3
		cards[i].scarf = 0
		cards[i].height = 155 if i%2==0 else 195
		actors[i].dress(cards[i])
	frame = 1
	mode = 1
	clock = .32
	_layout()
	await _shot("allStraps")
	yaw = PI-.54
	_pose()
	await _shot("allStrapsBack")
	cards = initial.duplicate(true)
	mode = 0
	for i in 6: actors[i].dress(cards[i])
	print("After accessory tests ",failures)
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
			for j in _choices(k).size(): _change(k,1)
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
		_panel(3)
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
	_set_choice("hat",1)
	_set_choice("pack",1)
	_set_choice("scarf",1)
	_set_choice("pack_dye",2)
	_rename("Juniper")
	_change("face",1)
	_set_choice("dye",3)
	_set_choice("style",2)
	_save()
	print("Test card written ",not dirty)
	var check := cards.duplicate(true)
	if dirty: failures+=1
	cards.clear()
	_read_cards()
	if cards!=check:
		print("Incorrect round trip ",cards.size())
		failures+=1
		cards = check
	else: print("ROUND TRIP OK, including equipped accessories")
	for i in 6:
		at = i
		_restore()
	_save()
	if dirty: failures+=1
	if not _decode({"version":1,"people":[{},{}]}).is_empty(): failures+=1
	var broken := cards.duplicate(true)
	broken[3].hat = 3
	if not _decode({"version":2,"people":broken}).is_empty(): failures+=1
	broken = cards.duplicate(true)
	broken[1].coat = 500
	if not _decode({"version":2,"people":broken}).is_empty(): failures+=1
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
	# Deterministic preview using the same slots and dressing code as the editor.
	for shot in 8:
		match shot:
			0:
				_gallery()
			1:
				_choose(0)
				_panel(2)
				_camera(0)
			2:
				_camera(1)
				_set_choice("dye",0)
				_set_choice("trim",0)
			3:
				_motion(1)
				playing = false
			4:
				_choose(5)
				_motion(0)
				playing = false
				_panel(2)
				_set_choice("hat_dye",2)
				_set_choice("scarf_dye",5)
			5:
				_set_choice("pack",1)
				_set_choice("pack_dye",3)
				_motion(1)
				playing = false
			6,7:
				if shot==6:
					for j in 6:
						var look := _default(j)
						look.hat = [0,1,0,0,0,2][j]
						look.hat_dye = [0,0,1,2,4,2][j]
						look.scarf = [1,0,0,0,1,0][j]
						look.scarf_dye = [2,0,0,0,3,0][j]
						look.pack = [1,1,0,1,0,1][j]
						look.pack_dye = j
						cards[j] = look
						actors[j].dress(look)
					mode = 1
					frame = 1
					_gallery()
				else:
					mode = 2
					frame = 2
					_layout()
		for i in 90:
			clock = 1.28+shot*3.+i/30.
			var u := i/89.
			match shot:
				0: yaw = -.27+.54*smoothstep(0.,1.,u)
				1:
					if i==17: _set_choice("hat",1)
					if i==69: _set_choice("hat",0)
					yaw = .43*cos(u*PI)
				2:
					if i==18: _set_choice("pack",1)
					if i==58: _set_choice("scarf",1)
					yaw = -.25+.53*u
				3:
					yaw = .28+PI*smoothstep(0.,.91,u)
					zoom = 1.+.23*smoothstep(.41,1.,u)
				4:
					if i==18: _set_choice("scarf",1)
					if i==44: _set_choice("hat",2)
					yaw = -.37*cos(PI*u)
				5:
					yaw = PI+.57-1.38*u
					zoom = 1.14
				6: yaw = PI*(1.-smoothstep(0.,1.,u))
				7: yaw = .14+.98*smoothstep(0.,1.,u)
			play_button.text = "Pause"
			_pose()
			if i==0 or i in [17,18,44,58,69]:
				for j in 3: await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var photo := get_viewport().get_texture().get_image()
			if photo.save_jpg(out.path_join("take%04d.jpg" % (shot*90+i)),.97)!=OK:
				failures+=1
				break
	print("FILM COMPLETE ", failures," failures")
	get_tree().quit(failures)


func _build_proof() -> void:
	for slot in [0,3]:
		_choose(slot)
		_panel(3)
		_show_lineup()
		await _shot("compare%d"%slot)
		_turn_to(PI*.5)
		await _shot("side%d"%slot)
		_finish_lineup(2)
		_turn_to(.18)
		await _shot("large%d"%slot)
		_panel(2)
		_set_choice("pack",1)
		_set_choice("scarf",1)
		mode = 2
		clock = .46667
		_layout()
		await _shot("run%d"%slot)
		_turn_to(PI-.4)
		await _shot("pack%d"%slot)
		_set_choice("coat",1)
		_panel(3)
		mode = 0
		_show_lineup()
		await _shot("vest%d"%slot)
		_finish_lineup()
	print("BUILD VIEWS COMPLETE ",failures," failures")
	get_tree().quit(failures)


func _build_reel() -> void:
	# Fixed 24 fps. Keep the real controls, movement and camera in view.
	_choose(0)
	_set_choice("dye",0)
	_set_choice("trim",0)
	_panel(3)
	for shot in 5:
		match shot:
			0:
				_show_lineup()
			1:
				_finish_lineup(2)
				mode = 1
				_panel(3)
			2:
				mode = 2
				_panel(2)
				_set_choice("pack",1)
				_set_choice("scarf_dye",1)
				_set_choice("scarf",1)
			3:
				mode = 1
				_choose(3)
				_set_choice("coat",1)
				_set_choice("dye",1)
				_set_choice("trim",0)
				_panel(3)
				_show_lineup()
			4:
				_finish_lineup(1)
				mode = 0
				_panel(3)
		for tick in 72:
			var u := tick/71.
			clock = 1.25+shot*3.+tick/24.
			match shot:
				0: yaw = .03+1.5*smoothstep(.14,.95,u)
				1:
					if tick==24: _set_choice("build",1)
					if tick==48: _set_choice("build",3)
					yaw = .54-.82*u
				2: yaw = .14+2.90*smoothstep(.0,1.,u)
				3: yaw = .75-1.24*smoothstep(.0,1.,u)
				4:
					if tick==28: _set_choice("build",2)
					yaw = -.39+.93*u
					zoom = 1.+.03*sin(PI*u)
			play_button.text = "Pause"
			_pose()
			if tick==0 or tick in [24,28,48]:
				for wait in 2: await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			if get_viewport().get_texture().get_image().save_jpg(out.path_join("shot%04d.jpg"%(shot*72+tick)),.98)!=OK:
				failures+=1
				break
		print("Recorded shot ",shot+1," of 5")
	print("BUILD REEL COMPLETE ",failures," failures")
	get_tree().quit(failures)


func _check(ok: bool,context: String) -> void:
	if not ok:
		failures+=1
		push_error("Workshop check failed: "+context)


func _click(label: String) -> void:
	for button in overlay.get_children():
		if button is Button and button.text==label:
			button.pressed.emit()
			return
	_check(false,"Missing button "+label)


func _check_cards() -> void:
	# Read older files through the same disk and migration path as startup.
	var initial := cards.duplicate(true)
	var v1 := initial.duplicate(true)
	var v2 := initial.duplicate(true)
	for i in 6:
		_check(initial[i].hat==0 and initial[i].build==0,"bareheaded Lean default")
		v1[i].erase("build")
		v2[i].erase("build")
		for key in GEAR_KEYS: v1[i].erase(key)
		v1[i].hair = 2
		v1[i].coat = 2
		v2[i].hat = i%3
		v2[i].scarf = 1
		v2[i].pack = 1
		v2[i].height = 155+i*8
		v2[i].name = "Player %d" % i
	for path in [card_file,kin_file,build_file,gear_file,legacy_file]:
		for suffix in ["",".new",".bak"]:
			if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	for version in [1,2]:
		var path := legacy_file if version==1 else gear_file
		var file := FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify({"version":version,"people":v1 if version==1 else v2}))
		file.close()
		cards.clear()
		_read_cards()
		_check(cards.size()==6,"open v%d"%version)
		if cards.size()!=6:
			get_tree().quit(1)
			return
		for i in 6:
			if version==1:
				_check(cards[i].hat==0 and cards[i].hair==0 and cards[i].scarf==1,"v1 accessories")
			else:
				var imported: Dictionary = v2[i].duplicate()
				imported.build = 0
				_check(cards[i]==imported,"v2 exact migration")
	var old_v2 := FileAccess.get_file_as_string(gear_file)
	var samples := 0
	for slot in 6:
		_choose(slot)
		_click("Body")
		var before: Dictionary = cards[slot].duplicate()
		var actor: Portrait = actors[slot]
		for build in [2,1,3,0]:
			_click(Portrait.BUILDS[build])
			_check(actor.fit==build,"body changed")
			before.build = build
			_check(cards[slot]==before,"preserve all other values")
			for height in [155,195]:
				var sliders := overlay.get_children().filter(func(n): return n is HSlider)
				sliders.front().value = height
				_check(cards[slot].height==height and is_equal_approx(actor.person.scale.y,height/184.),"height independent")
				for action in 3:
					mode = action
					var clip := actor.player.get_animation(Portrait.MOTION[action])
					for tick in 24:
						clock = clip.length*tick/24.
						_pose()
						_check(actor.rig.get_bone_global_pose(actor.head).is_finite(),"head pose")
						_check(actor.parts.Pack.skin==actor.face.skin,"gear binds")
						_check(actor.parts["Straps%d"%before.coat].visible,"matching straps")
						samples+=1
			cards[slot].height = before.height
		var copy := cards.duplicate(true)
		_click("Compare all four")
		_check(lineup.size()==4 and cards==copy,"preview isolation")
		for j in lineup.size():
			_check(lineup[j].fit==j and lineup[j].data.height==before.height,"matching height")
			_check(lineup[j].face.mesh==actor.face.mesh,"matching face")
			_check(lineup[j].parts.Pack.visible,"pack retained")
		_click("‹   Return")
		_check(lineup.is_empty() and cards==copy,"cancel comparison")
		_click("Compare all four")
		var picks := overlay.get_children().filter(func(n): return n is Button and n.size.y==49)
		_check(picks.size()==4,"comparison choices")
		var choice := slot%3+1
		if picks.size()==4: picks[choice].pressed.emit()
		before.build = choice
		_check(cards[slot]==before and lineup.is_empty() and actor.fit==choice,"choose from lineup")
		await get_tree().process_frame
	var legacy_builds := cards.duplicate(true)
	for old in legacy_builds:
		for key in ["ancestry","delver_height","whiskers","plaits"]: old.erase(key)
	var v3 := FileAccess.open(build_file,FileAccess.WRITE)
	var original_v3 := JSON.stringify({"version":3,"people":legacy_builds})
	v3.store_string(original_v3)
	v3.close()
	var old_people := cards.duplicate(true)
	cards.clear()
	_read_cards()
	_check(cards==old_people,"import v3 builds as humans")
	var prior := cards.duplicate(true)
	for person in prior: person.erase("spare")
	prior[0].ancestry = 1
	var imported_v4 := _decode(JSON.parse_string(JSON.stringify({"version":4,"people":prior})))
	_check(imported_v4.size()==6,"v4 import")
	for field in CLOTHES: _check(imported_v4[0][field]==prior[0][field],"keep saved Delver outfit")
	for slot in 6:
		_choose(slot)
		_click("Body")
		var actor: Portrait = actors[slot]
		var human := cards.duplicate(true)
		_click("Side by side")
		_check(lineup.size()==2 and lineup[1].fit==lineup[0].fit+4,"matching ancestry pair")
		_click("‹   Return")
		_check(cards==human,"cancel ancestry pair")
		_click("Delver")
		_check(cards[slot].coat==3 and actor.parts.Outfit1.visible and actor.parts.Straps1.visible,"Forge vest and pack")
		_check(actor.face.get_blend_shape_value(actor.forms.Delver)==1.,"Delver face")
		_check(actor.locks.visible and cards[slot].hat==human[slot].hat,"Delver accessories")
		_click("Clothes")
		_set_choice("dye",4)
		_click("Human")
		_check(cards[slot].dye==human[slot].dye,"Human dye unchanged")
		_click("Delver")
		_check(cards[slot].dye==4,"remember Delver dye")
		_click("Delver starter")
		_check(cards[slot].dye==1 and cards[slot].coat==3,"reset wardrobe")
		_click("Body")
		var lock_key := "whiskers" if slot<3 else "plaits"
		_set_choice(lock_key,0)
		_check(actor.locks.visible==(slot<3),"male cropped beard or female braids off")
		if slot<3:
			for j in 3:
				_check(not actor.parts["Beard%d"%j].visible,"no second beard")
		if slot==0:
			var peaks := []
			for length in 3:
				_set_choice("whiskers",length)
				var peak := 0.
				for tick in 121:
					actor.pose(tick/60.,2,1,.0,.0,1.,0)
					var offset: Vector3 = actor.locks.mat.get_shader_parameter("swing")
					peak = maxf(peak,offset.length())
					_check(offset.is_finite() and offset.length()<=.0321,"bounded spring")
					for j in 3: _check(not actor.parts["Beard%d"%j].visible,"single beard")
				var paused: Vector3 = actor.locks.drift
				actor.pose(2.,2,1,.8,.0,1.,0)
				_check(actor.locks.drift==paused,"freeze spring when paused")
				actor.pose(2.,0,1,.8,.0,1.,0)
				_check(actor.locks.drift==Vector3.ZERO,"reset on motion change")
				peaks.append(peak)
			_check(peaks[2]>peaks[1] and peaks[1]>peaks[0] and peaks[2]>.001,"length response")
			print("RUN spring peaks in model metres ",peaks)
		_set_choice(lock_key,2 if slot<3 else 1)
		for build in 4:
			_click(Portrait.BUILDS[build])
			_check(actor.fit==4+build,"Delver rig")
			for height in [117,147]:
				var sliders := overlay.get_children().filter(func(n): return n is HSlider)
				sliders.front().value = height
				_check(cards[slot].delver_height==height and is_equal_approx(actor.person.scale.y,height/149.),"Delver height")
				for action in 3:
					mode = action
					var clip := actor.player.get_animation(Portrait.MOTION[action])
					for tick in 24:
						clock = clip.length*tick/24.
						_pose()
						_check(actor.rig.get_bone_global_pose(actor.head).is_finite(),"Delver pose")
						_check(actor.parts.Pack.skin==actor.face.skin and actor.locks.visible,"gear and braids")
						samples+=1
		_click("Compare all four")
		for j in 4: _check(lineup[j].fit==4+j,"Delver comparison")
		_finish_lineup(human[slot].build)
		_click("Human")
		for field in CLOTHES: _check(cards[slot][field]==human[slot][field],"restore Human clothes")
		_check(actor.face.get_blend_shape_value(actor.forms.Delver)==0.,"Human face")
		_check(_cm(cards[slot])==human[slot].height and not actor.locks.visible,"restore Human")
		if slot%3!=2: _click("Delver")
		await get_tree().process_frame
	_check(FileAccess.get_file_as_string(build_file)==original_v3,"v3 untouched")
	_click("Save all six")
	_check(not dirty,"save six")
	var expected := cards.duplicate(true)
	cards.clear()
	_read_cards()
	_check(cards==expected,"v5 disk round trip")
	_check(FileAccess.get_file_as_string(gear_file)==old_v2,"v2 unchanged")
	var invalid := expected.duplicate(true)
	for bad in [-1,4,1.25,"1",null]:
		invalid[1].build = bad
		_check(_decode({"version":3,"people":invalid}).is_empty(),"bad build")
	_check(_decode({"version":6,"people":expected}).is_empty(),"future version")
	for bad in [["ancestry",2],["whiskers",-1],["plaits",2],["delver_height",116],["delver_height",148]]:
		invalid = expected.duplicate(true)
		invalid[1][bad[0]] = bad[1]
		_check(_decode({"version":5,"people":invalid}).is_empty(),"invalid Delver field")
	if cards.size()==6:
		_gallery()
		_compare_toggle()
		_compare_toggle()
		for i in 6: _check(actors[i].fit==expected[i].build+4*expected[i].ancestry,"restore from faces view")
		_choose(1)
		_click("Restore preset")
		_check(cards[1]==initial[1],"restore slot")
		_save()
		var corrupt := FileAccess.open(card_file,FileAccess.WRITE)
		corrupt.store_string("broken save")
		corrupt.close()
		cards.clear()
		_read_cards()
		_check(cards==expected,"previous copy after corrupt save")
		_check(_commit() and _read_file(card_file+".bak")==expected,"keep good backup after recovery")
	print("BUILD CHECKS 6 slots x 2 ancestries x 4 builds x 2 heights x 3 actions x 24 ticks = ",samples," poses")
	print("SAVE CHECKS v1, v2, v3, v4, v5, backup, invalid data, preview isolation. Failures: ",failures)
	get_tree().quit(failures)


func _delvers() -> void:
	frame = 2
	mode = 0
	for child in overlay.get_children(): child.queue_free()
	_text("H A Z E L E T T    V I L L A G E     /     S E T T L E R    W O R K S H O P",28,14,860,28,14,GOLD)
	_text("Human and Delver",26,42,850,55,36,MILK,true)
	_text("Starter outfits     /     Same scale",840,50,402,42,20,TEAL,false,true)
	for i in 6:
		actors[i].visible = i in [0,1,3,4]
		actors[i].vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if actors[i].visible else SubViewport.UPDATE_DISABLED
	for j in 4:
		var i: int = [0,1,4,3][j]
		var look: Portrait = actors[i]
		var card := _default(0 if j<2 else 3)
		card.ancestry = 0
		card.hair_dye = 2 if j in [1,2] else 1
		card.dye = 0
		card.trim = 0
		card.build = 1 if j<2 else 0
		card.bottom = 0
		if j in [1,2]: _change_kin(card,1)
		var x := 20+311*j
		look.position = Vector2(x,108)
		look.size = Vector2(458,780)
		look.scale = Vector2.ONE/1.5
		look.shared_scale = true
		look.dress(card)
		look.sky.set_shader_parameter("glow",Color("76887c" if j>=2 else "927352"))
		look.sky.set_shader_parameter("edge",Color("142523" if j>=2 else "2f2019"))
		look.pose(1.5,0,2,.1 if j<2 else -.1,.03,1.,2)
		_sheet(x,628,305,59,Color("#203635"))
		_text(OPTIONS.ancestry[card.ancestry],x+18,632,160,48,25,MILK,true)
		_text("%d cm"%_cm(card),x+192,634,104,46,18,GOLD,false,true)
	await _shot("Delvers")
	for i in 6:
		actors[i].shared_scale = false
		actors[i].dress(cards[i])
	for i in [0,3]:
		_choose(i)
		_set_choice("ancestry",1)
		_set_choice("dye",1)
		_set_choice("trim",0)
		_set_choice("hair_dye",2)
		_panel(1)
		_show_lineup()
		await _shot("build%d"%i)
		mode = 2
		clock = .925
		yaw = .55
		_layout()
		await _shot("run%d"%i)
		mode = 0
		_finish_lineup(1)
		_panel(0)
		frame = 1
		_layout()
		await _shot("face%d"%i)
		mode = 1
		_set_choice("scarf",1)
		yaw = 1.22
		_pose()
		await _shot("side%d"%i)
		mode = 0
	get_tree().quit(failures)


func _delver_film() -> void:
	for shot in 5:
		if not lineup.is_empty(): _finish_lineup()
		mode = [1,0,1,0,2][shot]
		_choose(0 if shot<3 else 3)
		_set_choice("ancestry",1)
		_set_choice("dye",1)
		_set_choice("trim",0)
		_set_choice("hair_dye",2)
		_set_choice("build",1 if shot<3 else 0)
		_panel(0)
		if shot==0:
			_show_lineup(true)
		elif shot in [2,4]:
			_show_lineup()
		else:
			_camera(1)
		for tick in 72:
			var u := tick/71.
			clock = .8+tick/24.
			match shot:
				0: yaw = .03+1.38*smoothstep(.12,.97,u)
				1: yaw = .74-.98*u
				2: yaw = .14-.64*u
				3: yaw = -.67+1.06*u
				4: yaw = .56-.62*u
			play_button.text = "Pause"
			_pose()
			if tick==0:
				for wait in 3: await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var snap := get_viewport().get_texture().get_image()
			if snap.save_jpg(out.path_join("dv%04d.jpg"%(shot*72+tick)),.98)!=OK: failures+=1
			if tick==3 and snap.save_png(out.path_join("scene%d.png"%shot))!=OK: failures+=1
		print("Recorded Delver shot ",shot+1," of 5")
	get_tree().quit(failures)


func _kin_faces() -> void:
	for child in overlay.get_children(): child.queue_free()
	_text("H A Z E L E T T    V I L L A G E      /      S E T T L E R    W O R K S H O P",30,12,880,28,14,GOLD)
	_text("Human",24,45,608,48,30,MILK,true,true)
	_text("Delver",648,45,608,48,30,MILK,true,true)
	for i in 6:
		actors[i].visible = i%3!=2
		actors[i].vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if actors[i].visible else SubViewport.UPDATE_DISABLED
	for angle in 2:
		for i in [0,1,3,4]:
			var look: Portrait = actors[i]
			var card := _default(0 if i<3 else 3)
			_change_kin(card,i%3)
			card.whiskers = 0
			card.plaits = 0
			card.hair = 0
			card.hair_dye = 1
			card.coat = 2
			card.dye = 0
			card.trim = 0
			look.position = Vector2(24+622*(i%3),101+(304 if i>=3 else 0))
			look.size = Vector2(1220,592)
			look.scale = Vector2.ONE*.5
			look.dress(card)
			look.sky.set_shader_parameter("glow",Color("94775a"))
			look.sky.set_shader_parameter("edge",Color("222121"))
			look.pose(0.,0,0,.66 if angle else 0.,0.,1.06,1,true)
		await _shot("faces%d"%angle)
	get_tree().quit(failures)


func _hair_review() -> void:
	for child in overlay.get_children(): child.queue_free()
	_text("H A Z E L E T T    V I L L A G E     /     D E L V E R S",28,10,800,24,14,GOLD)
	_text("Beard and braids",26,34,800,50,32,MILK,true)
	for i in 6:
		actors[i].visible = i%3!=2
		actors[i].vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if actors[i].visible else SubViewport.UPDATE_DISABLED
	for shot in 4:
		for i in [0,1,3,4]:
			var look: Portrait = actors[i]
			var card := _default(0 if i<3 else 3)
			_change_kin(card,1)
			card.scarf = int(shot==1)
			card.build = [1,0,2,3][shot]
			card.hair_dye = 2
			card.face = [0,1,2,0][shot]
			card.pack = int(shot==1)
			look.position = Vector2(24+622*(i%3),92+(311 if i>=3 else 0))
			look.size = Vector2(1220,604)
			look.scale = Vector2.ONE*.5
			look.dress(card)
			look.sky.set_shader_parameter("glow",Color("94775a" if i<3 else "798d81"))
			look.sky.set_shader_parameter("edge",Color("222121"))
			look.pose(.51,2 if shot==2 else (1 if shot==1 else 0),1,.08 if i%3==0 else 1.32,.02,1.85,0)
			look.camera.position.y += .14
		await _shot("hair%d"%shot)
	get_tree().quit(failures)


func _spring_reel() -> void:
	for child in overlay.get_children(): child.queue_free()
	_text("H A Z E L E T T    V I L L A G E     /     D E L V E R S",30,12,880,30,14,GOLD)
	var title := _text("Long beard and cheek marks",27,40,1090,52,34,MILK,true)
	for i in 6:
		actors[i].visible = i==0 or i==3
		actors[i].vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if actors[i].visible else SubViewport.UPDATE_DISABLED
	for j in 2:
		var i := j*3
		var look: Portrait = actors[i]
		var card := _default(i)
		_change_kin(card,1)
		card.hair_dye = 2
		card.build = 1-j
		look.position = Vector2(24+620*j,105)
		look.size = Vector2(612,580)
		look.scale = Vector2.ONE
		look.dress(card)
	for shot in 3:
		title.text = ["Long beard and cheek marks","Walking   /   Long beard","Running   /   Bushy beard"][shot]
		if shot==2:
			var card: Dictionary = actors[0].data.duplicate(true)
			card.whiskers = 1
			actors[0].dress(card)
		for tick in (48 if job=="spring" else 2):
			var u := tick/47.
			for i in [0,3]:
				var look: Portrait = actors[i]
				var angle: float = [.04+.36*u,.40+.89*u,1.29-1.30*u][shot]
				look.pose(.21+shot*2.+tick/24.,shot,1,angle,.02,1.69 if shot==0 else 1.42,0)
				look.camera.position.y += .134 if shot==0 else .104
			if tick==0:
				for rep in 3: await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if tick==1: img.save_png(out.path_join("look%d.png"%shot))
			if job=="spring" and img.save_jpg(out.path_join("%04d.jpg"%(shot*48+tick)),.98)!=OK: failures+=1
	get_tree().quit(failures)
