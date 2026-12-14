extends ColorRect
## F5: inspect all silhouettes or make a copy of one to try in the village.
const Study = preload("res://characters/body_study.gd")
const Body = Study.Body
const Style = preload("res://ui/village_theme.gd")
signal finished(look: Dictionary)
var models: Array[Study] = []
var camera := Camera3D.new()
var stage := SubViewport.new()
var chosen := -1
var pose := 0
var controls := {}
var buttons := []
var turn := 0.
var current := {}
var pose_button := Button.new()
var use := Button.new()
var sliders := HBoxContainer.new()
var dirty := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Style.INK
	var stack := VBoxContainer.new()
	add_child(stack)
	stack.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,18)
	var top := _row(stack)
	var title := Label.new()
	title.text = "The fitting room"
	title.add_theme_font_override("font",Style.FACE)
	title.add_theme_font_size_override("font_size",40)
	title.modulate = Style.GOLD
	top.add_child(title)
	_button(top,"Lineup",func(): select(-1))
	_button(top,"Turn left",func(): rotate_models(-PI/2))
	_button(top,"Turn right",func(): rotate_models(PI/2))
	top.add_child(pose_button)
	Style.button(pose_button)
	pose_button.pressed.connect(func(): show_pose((pose+1)%Study.POSES.size()))
	var holder := SubViewportContainer.new()
	stack.add_child(holder)
	holder.size_flags_vertical = SIZE_EXPAND_FILL
	holder.stretch = true
	holder.add_child(stage)
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = Vector3(0,1.05,8)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("d6cfb9")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("fffaf1")
	camera.environment.ambient_light_energy = .76
	var sun := DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees = Vector3(-35,30,0)
	sun.light_energy = 1.15
	stage.size_changed.connect(_frame)
	holder.gui_input.connect(func(e):
		if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			rotate_models(e.relative.x*.012))
	var row := _row(stack)
	for id in Body.LINEUP:
		var model := Study.new()
		stage.add_child(model)
		model.actor.set_shape(Body.LINEUP[id])
		var index := models.size()
		models.append(model)
		var button := _button(row,id.capitalize(),select.bind(index))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		buttons.append(button)
	stack.add_child(sliders)
	# One body per sex (Nick): height is the only size control.
	for key in ["height"]:
		var group := VBoxContainer.new()
		group.size_flags_horizontal = SIZE_EXPAND_FILL
		sliders.add_child(group)
		var label := Label.new()
		group.add_child(label)
		var bar := HSlider.new()
		group.add_child(bar)
		bar.min_value = Body.LIMITS[key][0]
		bar.max_value = Body.LIMITS[key][1]
		controls[key] = [bar,label]
		bar.value_changed.connect(func(n):
			current[key] = int(n)
			_caption(key)
			dirty = true)
	var actions := _row(stack)
	_button(actions,"Back",func(): finished.emit({}))
	actions.add_child(use)
	Style.button(use,true)
	use.text = "Try in village"
	use.pressed.connect(func(): finished.emit(current))
	select(-1)
	show_pose(0)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation",10)
	parent.add_child(row)
	return row


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	parent.add_child(b)
	Style.button(b)
	b.pressed.connect(action)
	return b


func _caption(key: String) -> void:
	controls[key][1].text = key.capitalize()+"   "+str(current[key])+(" cm" if key=="height" else "")


func _frame() -> void:
	camera.size = maxf(2.45,(13.2 if chosen<0 else 3.3)*stage.size.y/maxf(1,stage.size.x))


func select(index: int) -> void:
	dirty = false
	chosen = index
	for i in models.size():
		var model := models[i]
		var shape: Dictionary = Body.LINEUP.values()[i]
		model.visible = chosen<0 or chosen==i
		model.position.x = (i-.5)*2.1 if chosen<0 else 0.
		Style.button(buttons[i],chosen==i)
		if model.actor.shape != shape:
			model.actor.set_shape(shape)
			model.show_pose(pose)
	sliders.visible = chosen>=0
	use.disabled = chosen<0
	if chosen>=0:
		current = Body.LINEUP.values()[chosen].duplicate()
		for key in controls:
			controls[key][0].set_value_no_signal(current[key])
			_caption(key)
	_frame()


func _process(_delta: float) -> void:
	if dirty:
		dirty = false
		models[chosen].actor.set_shape(current)
		models[chosen].show_pose(pose)


func show_pose(index: int) -> void:
	pose = index
	pose_button.text = Study.POSES[pose]+"   ›"
	for model in models:
		model.show_pose(pose)


func rotate_models(angle: float) -> void:
	turn += angle
	for model in models:
		model.rotation.y = turn
