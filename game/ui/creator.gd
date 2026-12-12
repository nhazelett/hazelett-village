extends ColorRect
const Look = preload("res://characters/appearance.gd")
const Study = preload("res://characters/body_study.gd")
const Art = preload("res://ui/porch/porch_art.gd")
const Shapes = preload("res://ui/porch/builds.gd")
const SLOT = preload("res://network/player_slots.gd")
var look := {}
var shade := 1
var model: Study
var camera := Camera3D.new()
var stage := SubViewport.new()
var area := SubViewportContainer.new()
var reflection := SubViewport.new()
var rear := Camera3D.new()
var glass := Art.new(Art.Kind.GLASS)
var image := TextureRect.new()
var sheen := Art.new(Art.Kind.SHEEN)
var step := Art.new(Art.Kind.STEP)
var tools := HBoxContainer.new()
var controls := VBoxContainer.new()
var pages := []
var tabs := []
var fields := {}
var figures := []
var sex_buttons := []
var keep_height := false
var saved_beard := ""
var saved_hair := ""
var zoom := false
var dirty := false
var idle := 0.
var rng := RandomNumberGenerator.new()
var zoom_button: Button
var back_button: Button
var previous := {}
var panel: Control
var backdrop := TextureRect.new()
var covered: Viewport
var was_disabled := false

func _ready() -> void:
	color = Color("341e16")
	mouse_filter = MOUSE_FILTER_STOP
	add_child(backdrop)
	backdrop.texture = Art.VALLEY
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	var light := ShaderMaterial.new()
	light.shader = preload("res://ui/porch/lamplight.gdshader")
	backdrop.material = light
	add_child(step)
	add_child(glass)
	add_child(image)
	add_child(sheen)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(area)
	area.stretch = true
	area.mouse_filter = MOUSE_FILTER_IGNORE
	area.add_child(stage)
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.add_child(camera)
	stage.add_child(reflection)
	reflection.world_3d = stage.world_3d
	reflection.transparent_bg = true
	reflection.msaa_3d = Viewport.MSAA_2X
	reflection.add_child(rear)
	image.texture = reflection.get_texture()
	rear.rotation.y = PI
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0,0,0,0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f1e8ff")
	env.ambient_light_energy = .61
	for lens in [camera,rear]:
		lens.environment = env
		lens.projection = Camera3D.PROJECTION_ORTHOGONAL
		lens.current = true
	for source in [[Vector3(-28,-42,0),"ffdeb3",1.12],[Vector3(-18,144,0),"ffd7b0",1.04],[Vector3(-32,54,0),"c4d9ff",.49]]:
		var light_node := DirectionalLight3D.new()
		stage.add_child(light_node)
		light_node.rotation_degrees = source[0]
		light_node.light_color = Color(source[1])
		light_node.light_energy = source[2]
	stage.size_changed.connect(_frame)
	add_child(tools)
	tools.add_theme_constant_override("separation",6)
	_button(tools,"‹",_turn.bind(-PI/4),true).accessibility_name = "Turn left"
	zoom_button = _button(tools,"Zoom in",_zoom,true)
	zoom_button.custom_minimum_size.x = 108
	_button(tools,"›",_turn.bind(PI/4),true).accessibility_name = "Turn right"
	back_button = _button(tools,"Undo",_undo,true)
	back_button.custom_minimum_size.x = 76
	back_button.hide()
	var row := HBoxContainer.new()
	controls.add_child(row)
	controls.add_theme_constant_override("separation",12)
	for title in ["Body","Face","Hair"]:
		var tab := _button(row,title,_page.bind(pages.size()))
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tabs.append(tab)
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation",10)
		controls.add_child(group)
		pages.append(group)
	var options := HBoxContainer.new()
	pages[0].add_child(options)
	for caption in ["Male","Female"]:
		var button := _button(options,caption,_sex.bind(caption=="Female"))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		sex_buttons.append(button)
	_choice(0,"preset","Build",Shapes.LABELS)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation",6)
	pages[0].add_child(strip)
	for i in Shapes.LABELS.size():
		var figure := Shapes.Figure.new(Shapes.frames()[i],Shapes.LABELS[i])
		strip.add_child(figure)
		figure.pressed.connect(_body.bind(i))
		figures.append(figure)
	var height := _row(0,"Height")
	var number := _label(height,"")
	number.size_flags_horizontal = SIZE_EXPAND_FILL
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var slider := HSlider.new()
	slider.accessibility_name = "Height"
	slider.custom_minimum_size.y = 28
	slider.min_value = Look.Body.LIMITS.height[0]
	slider.max_value = Look.Body.LIMITS.height[1]
	slider.tick_count = 9
	slider.add_theme_stylebox_override("slider",Art.box(Color("995930"),Art.INK,4,1))
	slider.add_theme_stylebox_override("grabber_area",Art.box(Art.PINE,Art.INK,4,1))
	slider.add_theme_stylebox_override("grabber_area_highlight",Art.box(Color("49735d"),Art.INK,4,1))
	pages[0].add_child(slider)
	fields.height = [slider,number]
	slider.value_changed.connect(func(value):
		keep_height = true
		look.height = int(value)
		_synced("height")
		dirty = true)
	_choice(1,"face","Face",Look.FACES)
	_choice(1,"brows","Brows",Look.BROWS)
	_swatches(1,"skin","Skin tone",Look.SKIN)
	_swatches(1,"eyes","Eye color",Look.EYES)
	for kind in Look.Wear.KINDS:
		var ids := Look.Wear.ids(kind)
		if ids.size()<=1:
			continue
		var names := []
		for id in ids:
			names.append("None" if id=="" else id.trim_prefix(kind+"_").capitalize())
		_choice(2,kind,kind.capitalize(),names)
		if kind in ["hair","beard"]:
			_swatches(2,kind+"_color",kind.capitalize()+" color",Look.HAIR)
	_page(0)
	resized.connect(_layout)
	visibility_changed.connect(_active)
	_active()

func _uncover() -> void:
	if is_instance_valid(covered):
		covered.disable_3d = was_disabled
	covered = null

func _exit_tree() -> void:
	_uncover()

func _active() -> void:
	var live := is_visible_in_tree()
	# The opaque porch completely covers the title or multiplayer camera.
	# Leave simulation and music running. Only the two small 3D views draw.
	if live and not covered:
		covered = get_viewport()
		was_disabled = covered.disable_3d
		covered.disable_3d = true
	elif not live:
		_uncover()
	set_process(live)
	reflection.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED

func _layout() -> void:
	if size.y < 1.0 or size.x < 1.0:
		return
	var scale_factor := minf(size.x/1280.,size.y/720.)
	var book := 384.*scale_factor
	var margin := 12.*scale_factor
	if panel:
		panel.position = Vector2(margin,(size.y-696*scale_factor)*.5)
		panel.scale = Vector2.ONE*scale_factor
	var edge := book+margin
	backdrop.position = Vector2(maxf(0,edge-34.*scale_factor),0)
	backdrop.size = Vector2(size.x-backdrop.position.x,size.y)
	var center := edge+(size.x-edge)*.372
	var mirror_h := 487.*scale_factor
	var mirror_w := 224.*scale_factor
	var mirror_x := size.x-158.*scale_factor
	glass.scale = Vector2.ONE*scale_factor
	glass.size = Vector2(224,487)
	glass.position = Vector2(mirror_x-mirror_w*.5,size.y*.818-mirror_h)
	image.position = glass.position + Vector2(17,17)*scale_factor
	image.size = Vector2(190,453)*scale_factor
	sheen.position = image.position
	sheen.size = image.size
	reflection.size = Vector2i(228,544)
	var width := (mirror_x-mirror_w*.5-center-5*scale_factor)*2.
	area.position = Vector2(center-width*.5,0).round()
	area.size = Vector2(width,size.y).round().max(Vector2(1,1))
	step.size = Vector2(320.,84.)*scale_factor
	step.position = Vector2(center,size.y*.851)-step.size*.5
	tools.scale = Vector2.ONE*scale_factor
	tools.size = tools.get_combined_minimum_size()
	tools.position = Vector2(center-tools.size.x*scale_factor*.5,size.y-55.*scale_factor)
	_frame()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		_turn(event.relative.x*.014)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and not zoom or event.button_index == MOUSE_BUTTON_WHEEL_DOWN and zoom:
			_zoom()

func _zoom() -> void:
	zoom = not zoom
	_frame()

func _button(parent: Node, caption: String, action: Callable, dark := false) -> Button:
	var b := Button.new()
	parent.add_child(b)
	Art.button(b,false,dark,24 if caption in ["‹","›"] else 18)
	b.custom_minimum_size = Vector2(42,41)
	b.text = caption
	b.pressed.connect(action)
	return b

func _label(parent: Node, caption: String) -> Label:
	var label := Label.new()
	Art.text_theme(label)
	label.text = caption
	parent.add_child(label)
	return label

func _row(page: int, caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	pages[page].add_child(row)
	var label := _label(row,caption)
	label.custom_minimum_size = Vector2(92,31)
	return row

func _cycle(picker: OptionButton, direction: int) -> void:
	var index := posmod(picker.selected+direction,picker.item_count)
	picker.select(index)
	picker.item_selected.emit(index)

func _choice(page: int, key: String, caption: String, options: Array) -> void:
	var picker := OptionButton.new()
	var row := _row(page,caption)
	row.add_theme_constant_override("separation",3)
	var left := _button(row,"‹",_cycle.bind(picker,-1))
	row.add_child(picker)
	Art.button(picker,false,false,16)
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	picker.alignment = HORIZONTAL_ALIGNMENT_CENTER
	picker.add_theme_icon_override("arrow",ImageTexture.create_from_image(Image.create(1,1,false,Image.FORMAT_RGBA8)))
	picker.accessibility_name = caption
	var right := _button(row,"›",_cycle.bind(picker,1))
	left.accessibility_name = "Previous "+caption
	right.accessibility_name = "Next "+caption
	left.custom_minimum_size.x = 33
	right.custom_minimum_size.x = 33
	for option in options:
		picker.add_item(option)
	fields[key] = [picker,options]
	picker.item_selected.connect(func(index):
		if key=="preset":
			_body(index)
		else:
			look[key] = _ids(key)[index] if key in Look.Wear.KINDS else index
			if key=="hair":
				saved_hair = ""
			dirty = true)

func _ids(kind: String) -> Array:
	if kind!="hair":
		return Look.Wear.ids(kind)
	var choices := Look.Wear.styles(look.frame>=50)
	# Preserve an older saved cut until a different one is chosen.
	if not choices.has(look.hair):
		choices.append(look.hair)
	return choices

func _sex(female: bool) -> void:
	if female==(look.frame>=50):
		_refresh()
		return
	var index := maxi(Shapes.selected(look),0)
	if female:
		saved_beard = look.beard
		look.beard = ""
		if saved_hair!="":
			look.hair = saved_hair
	else:
		look.beard = saved_beard
		if not Look.Wear.styles(false).has(look.hair):
			saved_hair = look.hair
			look.hair = "parted"
	look.frame = 100 if female else 0
	_body(index)

func _body(index: int) -> void:
	var height: int = look.height
	look.merge(Shapes.frames(look.frame>=50)[index],true)
	if keep_height:
		look.height = height
	_refresh()

func _swatches(page: int,key: String,caption: String,palette: Array) -> void:
	_label(pages[page],caption)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",4)
	pages[page].add_child(row)
	fields[key] = []
	for i in palette.size():
		var b := Button.new()
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(20,32)
		b.accessibility_name = caption+" "+str(i+1)
		b.tooltip_text = b.accessibility_name
		row.add_child(b)
		fields[key].append(b)
		b.pressed.connect(func():
			look[key] = i
			_synced(key)
			dirty = true)

func _synced(key: String) -> void:
	var field: Array = fields[key]
	if key=="preset":
		var which := Shapes.selected(look)
		field[0].select(which)
		if which<0:
			field[0].text = "Custom"
		for i in figures.size():
			figures[i].set_pressed_no_signal(i==which)
	elif key=="height":
		field[0].set_value_no_signal(look.height)
		field[1].text = "%d cm" % look.height
	elif field[0] is OptionButton:
		field[0].select(_ids(key).find(look[key]) if key in Look.Wear.KINDS else look[key])
	else:
		for i in field.size():
			Art.swatch(field[i],Color(Look.OPTIONS[key][i]),i==int(look[key]))

func begin(value: Dictionary, color_index: int) -> void:
	look = Look.clean(value)
	keep_height = Shapes.selected(look)<0 or look.height!=Shapes.frames(look.frame>=50)[Shapes.selected(look)].height
	saved_hair = ""
	saved_beard = ""
	shade = color_index
	if not is_instance_valid(model):
		model = Study.new()
		stage.add_child(model)
	model.rotation.y = .37
	previous.clear()
	back_button.hide()
	_refresh()
	_page(0)
	idle = 0.
	_layout()

func _refresh() -> void:
	var female: bool = look.frame>=50
	for i in 2:
		Art.button(sex_buttons[i],false,i==int(female))
	for i in figures.size():
		figures[i].shape = Shapes.frames(female)[i]
		figures[i].queue_redraw()
	var hair: OptionButton = fields.hair[0]
	hair.clear()
	for id: String in _ids("hair"):
		hair.add_item(id.trim_prefix("hair_").capitalize())
	var beard_row: Control = fields.beard[0].get_parent()
	var colors: Control = fields.beard_color[0].get_parent()
	beard_row.visible = not female
	colors.visible = not female
	pages[2].get_child(colors.get_index()-1).visible = not female
	for key in fields:
		_synced(key)
	dirty = true

func _page(which: int) -> void:
	for i in tabs.size():
		Art.button(tabs[i],false,i==which)
		pages[i].visible = i==which
	zoom = which!=0
	_frame()

func _turn(amount: float) -> void:
	if model:
		model.rotation.y += amount

func _undo() -> void:
	if not previous.is_empty():
		var swap := look
		look = previous
		previous = swap
		back_button.text = "Redo" if back_button.text=="Undo" else "Undo"
		_refresh()

func randomize_look() -> void:
	previous = look.duplicate()
	back_button.text = "Undo"
	back_button.show()
	look = Shapes.roll(rng)
	saved_hair = ""
	saved_beard = ""
	model.rotation.y = -.22
	_refresh()
	_layout()

func _frame() -> void:
	if not model:
		return
	# Work in the preview's own space. Include the whole crown and brim
	# through a full turn, independent of the angle when Zoom was clicked.
	var sk: Skeleton3D = model.sk
	var scale_y: float = model.actor.physique.size
	var head := sk.get_bone_global_pose(sk.find_bone("Head"))
	var top := head.origin.y+.26
	var bottom := head.origin.y-.178
	var radius := .148
	var socket := sk.get_node_or_null("Headwear") as Node3D
	if socket:
		for part: MeshInstance3D in socket.find_children("*","MeshInstance3D",true,false):
			var local := socket.global_transform.affine_inverse()*part.global_transform
			var bounds := part.get_aabb()
			for corner in 8:
				var point := head*(local*bounds.get_endpoint(corner))
				top = maxf(top,point.y)
				bottom = minf(bottom,point.y-.025)
				radius = maxf(radius,Vector2(point.x,point.z).length())
	# The boots meet the block at a stable height. Keep sight of the hair
	# during a full turn and leave room for the controls below the feet.
	var aspect := float(stage.size.x)/maxf(1.,stage.size.y)
	var high := top*scale_y
	var head_y := head.origin.y * scale_y
	var span := maxf(1.28, (radius+.04)*2.0*scale_y)
	var face_h := maxf(.91,(top-bottom)*scale_y+.18)
	var face_mid := head_y-.095*scale_y
	var full_h := maxf(2.48,maxf((high+.025)/.78,span/aspect))
	camera.size = maxf(face_h,span*.65/aspect) if zoom else full_h
	camera.position = Vector3(0,face_mid if zoom else camera.size*.351,6.)
	var glass_aspect := float(reflection.size.x)/reflection.size.y
	var full_back := maxf((high+.02)/.82,1.025/glass_aspect)
	rear.size = maxf(face_h+.12,(radius+.055)*2.*scale_y/glass_aspect) if zoom else full_back
	rear.position = Vector3(0,face_mid-.07 if zoom else rear.size*.402,-6.)
	step.visible = not zoom
	zoom_button.text = "Full view" if zoom else "Zoom in"
	tools.tooltip_text = "Drag to turn • Scroll to zoom"

# In a close-up the far side of the open collar and folded hems are
# visible. Keep the two-sided materials on this preview instance only.
func _dress() -> void:
	var view: MeshInstance3D = model.actor.mesh
	model.actor.tint_clothing(SLOT.color_for(shade))
	for i in view.mesh.get_surface_count():
		if view.mesh.surface_get_material(i).resource_name in ["Tunic","LeatherAndLinen"]:
			var cloth := view.get_active_material(i).duplicate() as StandardMaterial3D
			cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
			view.set_surface_override_material(i,cloth)

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not model:
		return
	var reframe := dirty
	if dirty:
		model.actor.set_shape(look)
		_dress()
		dirty = false
	idle += delta
	model.sk.reset_bone_poses()
	var anim: AnimationPlayer = model.actor.animation
	if anim.assigned_animation!=&"Idle":
		anim.play(&"Idle",0.)
	anim.seek(.1,true)
	model.actor.adapt.apply()
	_relax()
	# Raise the gaze without changing the game's locomotion clips.
	var bone := model.sk.find_bone("Head")
	var pose := model.sk.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.RIGHT,deg_to_rad(-7.))*pose.basis
	model.sk.set_bone_global_pose(bone,pose)
	if reframe:
		_frame()


# A quiet fitting-room stance. Solve both legs back onto fixed footprints
# after shifting the pelvis, so breathing never slides the boots.
func _relax() -> void:
	var sk := model.sk
	var breath := sin(idle * TAU / 4.8)
	var sway := sin(idle * TAU / 9.6)
	var hips := sk.find_bone("Hips")
	var center := sk.get_bone_global_pose(hips)
	var stance := .132 + .021 * float(look.build) / 100.
	center.origin += Vector3(.026 + .012*sway,  .016 + .002*breath, 0)
	sk.set_bone_global_pose(hips,center)
	for side: String in ["Left","Right"]:
		var ankle := sk.find_bone(side+"Foot")
		var foot := sk.get_bone_global_pose(ankle)
		var sign_x := signf(sk.get_bone_global_rest(ankle).origin.x)
		var point := Vector3(sign_x*stance,foot.origin.y-.016-.002*breath,.038*sign_x)
		model.actor.swing._two_bone(sk,side+"UpperLeg",side+"LowerLeg",side+"Foot",point,Vector3.BACK)
		foot.origin = sk.get_bone_global_pose(ankle).origin
		sk.set_bone_global_pose(ankle,foot)
		var lift := 7.5 + .052*float(look.belly) + .024*float(look.build) + breath*.55
		var arm := Vector3(sign_x*tan(deg_to_rad(lift)),-1.,-.062)
		model.actor.combo._aim(sk,side+"UpperArm",side+"LowerArm",arm.normalized())
		model.actor.combo._aim(sk,side+"LowerArm",side+"Hand",Vector3(sign_x*.025,-1.,.17+.02*sway).normalized())
		model.actor.swing._curl(sk,side,.46)
	model.actor.physique.guard.apply()
