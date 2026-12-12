extends PanelContainer
const Look = preload("res://characters/appearance.gd")
const Study = preload("res://characters/body_study.gd")
const Style = preload("res://ui/village_theme.gd")
var look := {}
var shade := 1
var model: Study
var camera := Camera3D.new()
var stage := SubViewport.new()
var controls := VBoxContainer.new()
var pages := []
var tabs := []
var fields := {}
var zoom := false
var dirty := false
var idle := 0.
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_theme_stylebox_override("panel",Style.box(Style.INK,Color("95835e"),13))
	var column := VBoxContainer.new()
	add_child(column)
	var area := SubViewportContainer.new()
	column.add_child(area)
	area.size_flags_vertical = SIZE_EXPAND_FILL
	area.stretch = true
	area.add_child(stage)
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("cdbb9a")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("fff6e3")
	camera.environment.ambient_light_energy = .56
	var backdrop := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2(6.,4.)
	backdrop.mesh = plane
	backdrop.position = Vector3(0,1,-2)
	var art := ShaderMaterial.new()
	art.shader = preload("res://ui/portrait.gdshader")
	backdrop.material_override = art
	stage.add_child(backdrop)
	for direction in [Vector3(-30,35,0),Vector3(-30,165,0)]:
		var sun := DirectionalLight3D.new()
		stage.add_child(sun)
		sun.rotation_degrees = direction
		sun.light_energy = .86 if direction.y<90 else .55
		sun.light_color = Color("fff5e2") if direction.y<90 else Color("ffe1a5")
	area.gui_input.connect(func(e):
		if e is InputEventMouseMotion and e.button_mask&MOUSE_BUTTON_MASK_LEFT:
			_turn(e.relative.x*.014))
	stage.size_changed.connect(_frame)
	var tools := HBoxContainer.new()
	column.add_child(tools)
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	_button(tools,"‹",_turn.bind(-PI/4))
	_button(tools,"Zoom",func(): zoom = not zoom; _frame())
	_button(tools,"›",_turn.bind(PI/4))
	_button(tools,"Random",randomize_look)
	var row := HBoxContainer.new()
	controls.add_child(row)
	for title in ["Body","Face","Hair"]:
		var button := _button(row,title,_page.bind(pages.size()))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		tabs.append(button)
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation",6)
		controls.add_child(group)
		pages.append(group)
	_choice(0,"preset","Build preset",Look.Body.LINEUP.keys().map(func(k): return k.capitalize()))
	for key in Look.Body.LIMITS:
		var bar := HSlider.new()
		bar.min_value = Look.Body.LIMITS[key][0]
		bar.max_value = Look.Body.LIMITS[key][1]
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		var line := _row(0,key.capitalize())
		line.add_child(bar)
		var n := Label.new()
		n.custom_minimum_size.x = 62
		line.add_child(n)
		fields[key] = [bar,n]
		bar.value_changed.connect(func(value):
			look[key] = int(value)
			fields.preset[0].text = "Custom"
			_synced(key)
			dirty = true)
	_choice(1,"face","Face",Look.FACES)
	_choice(1,"brows","Brows",Look.BROWS)
	_swatches(1,"skin","Skin",Look.SKIN)
	_swatches(1,"eyes","Eyes",Look.EYES)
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


func _button(parent: Node, caption: String, action: Callable) -> Button:
	var b := Button.new()
	parent.add_child(b)
	Style.button(b)
	b.text = caption
	b.pressed.connect(action)
	return b


func _row(page: int, caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	pages[page].add_child(row)
	var label := Label.new()
	label.text = caption
	label.modulate = Style.CREAM
	label.custom_minimum_size = Vector2(108,28)
	row.add_child(label)
	return row


func _choice(page: int, key: String, caption: String, options: Array) -> void:
	var picker := OptionButton.new()
	_row(page,caption).add_child(picker)
	Style.button(picker)
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	for text in options:
		picker.add_item(text)
	fields[key] = [picker,options]
	picker.item_selected.connect(func(index):
		if key=="preset":
			look.merge(Look.Body.LINEUP.values()[index],true)
			_refresh()
		else:
			look[key] = Look.Wear.ids(key)[index] if key in Look.Wear.KINDS else index
		dirty = true)


func _swatches(page: int,key: String,caption: String,palette: Array) -> void:
	var row := _row(page,caption)
	fields[key] = []
	for i in palette.size():
		var b := Button.new()
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(21,32)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.accessibility_name = caption+" "+str(i+1)
		row.add_child(b)
		fields[key].append(b)
		b.pressed.connect(func():
			look[key] = i
			_synced(key)
			dirty = true)


func _synced(key: String) -> void:
	var field: Array = fields[key]
	if key=="preset":
		var i := Look.Body.LINEUP.values().find(Look.Body.clean(look))
		field[0].select(i)
		if i<0:
			field[0].text = "Custom"
	elif field[0] is HSlider:
		field[0].set_value_no_signal(look[key])
		field[1].text = str(look[key])+(" cm" if key=="height" else "")
	elif field[0] is OptionButton:
		field[0].select(Look.Wear.ids(key).find(look[key]) if key in Look.Wear.KINDS else look[key])
	else:
		for i in field.size():
			for state in ["normal","hover","pressed","focus"]:
				var selected := i==int(look[key])
				var style := Style.box(Color(Look.OPTIONS[key][i]),Style.CREAM if selected or state=="hover" else Style.INK,7)
				style.set_content_margin_all(1)
				style.set_border_width_all(3 if selected else 1)
				field[i].add_theme_stylebox_override(state,style)


func begin(value: Dictionary, color_index: int) -> void:
	look = Look.clean(value)
	shade = color_index
	if not is_instance_valid(model):
		model = Study.new()
		stage.add_child(model)
	model.rotation.y = -.22
	_refresh()
	_page(0)
	idle = 0.


func _refresh() -> void:
	for key in fields:
		_synced(key)
	dirty = true


func _page(which: int) -> void:
	for i in tabs.size():
		Style.button(tabs[i],i==which)
		pages[i].visible = i==which
	zoom = which!=0
	_frame()


func _turn(amount: float) -> void:
	model.rotation.y += amount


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
	var low := bottom*scale_y if zoom else -.075
	var high := top*scale_y+.05
	var width := (radius+.027)*2.*scale_y if zoom else 1.36
	camera.size = maxf(high-low,width*stage.size.y/maxf(1.,stage.size.x))
	camera.position = Vector3(0,(low+high)*.5,6.)


func randomize_look() -> void:
	look = Look.roll(rng)
	model.rotation.y = -.22
	_refresh()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not model:
		return
	var reframe := dirty
	if dirty:
		model.actor.set_shape(look)
		model.actor.tint_clothing(preload("res://network/player_slots.gd").color_for(shade))
		dirty = false
	idle += delta
	model.sk.reset_bone_poses()
	var anim: AnimationPlayer = model.actor.animation
	if anim.assigned_animation!=&"Idle":
		anim.play(&"Idle",0.)
	anim.seek(fmod(idle,anim.current_animation_length),true)
	model.actor.adapt.apply()
	if reframe:
		_frame()
