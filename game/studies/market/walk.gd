extends Node3D
## A standalone preview. Never opens a world file or connects to a host.
const Layout = preload("res://studies/market/layout.gd")
const Check = preload("res://studies/market/walk_check.gd")
var layout := Layout.new()
var lens := Camera3D.new()
var ui := Label.new()
var traveller := CharacterBody3D.new()
var light := DirectionalLight3D.new()
var sky := Environment.new()
var age := 0.0
var revealed := false
var aerial := false
var evening := false
var yaw := PI
var pitch := -.07
var tour := Curve2D.new()
var enabled := false

func _ready() -> void:
	get_window().title = "Market Walk | Hazelett Village"
	add_child(layout)
	if not layout.build():
		get_tree().quit(2)
		return
	var surroundings := WorldEnvironment.new()
	surroundings.environment = sky
	sky.background_mode = Environment.BG_COLOR
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("d9def3")
	sky.fog_enabled = true
	sky.fog_density = .0025
	add_child(surroundings)
	light.rotation_degrees = Vector3(-34,38,0)
	light.light_color = Color("ffe1b0")
	light.shadow_enabled = true
	add_child(light)
	_time_of_day()
	var capsule := CapsuleShape3D.new()
	capsule.radius = Layout.Movement.RADIUS
	capsule.height = Layout.Movement.HALF_HEIGHT*2
	var hit := CollisionShape3D.new()
	hit.shape = capsule
	traveller.add_child(hit)
	traveller.collision_mask = 5
	traveller.collision_layer = 2
	traveller.floor_snap_length = .45
	add_child(traveller)
	add_child(lens)
	lens.current = true
	lens.fov = 67
	_home()
	for p: Vector2 in Layout.TOUR:
		tour.add_point(p)
	# Stroll the final metre back into position between demonstrations.
	tour.add_point(Layout.TOUR[0])
	var canvas := CanvasLayer.new()
	add_child(canvas)
	ui.position = Vector2(22,22)
	ui.add_theme_font_size_override("font_size",19)
	ui.add_theme_constant_override("outline_size",6)
	canvas.add_child(ui)
	ui.text = "The Hearth   /   Press Enter to reveal the Mayor's plan"
	if "--verify-walk" in OS.get_cmdline_user_args():
		await _verify()
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	enabled = true

func _verify() -> void:
	await get_tree().physics_frame
	await _frame("stones")
	if not layout.unveil():
		get_tree().quit(2)
		return
	ui.hide()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var errors := Check.new().run(layout)
	layout.drive(9)
	await _frame("hearth")
	lens.position = Vector3(-5,6,71)
	lens.look_at(Vector3(0,1.5,84))
	await _frame("bank")
	lens.position = Vector3(-1,2.3,68)
	lens.look_at(Vector3(0,5,106))
	await _frame("shops")
	_overview()
	await _frame("neighborhood")
	evening = true
	_time_of_day()
	lens.position = Vector3(14,12,39)
	lens.look_at(Vector3(-5,2,12))
	await _frame("ridge")
	lens.position = Vector3(0,5.2,90)
	lens.look_at(Vector3(0,2.5,5))
	await _frame("lanterns")
	get_tree().quit(0 if errors.is_empty() else 1)

func _frame(name_tag: String) -> void:
	var dir := OS.get_environment("HV_MARKET_FRAMES")
	if dir.is_empty() or DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(name_tag+".png"))

func _home() -> void:
	traveller.position = Vector3(0,Layout.DECK+.925,5)
	traveller.velocity = Vector3.ZERO
	yaw = PI
	pitch = -.07
	aerial = false
	_follow()

func _follow() -> void:
	lens.position = traveller.position+Vector3.UP*.72
	lens.rotation = Vector3(pitch,yaw,0)

func _overview() -> void:
	lens.position = Vector3(96,83,42)
	lens.look_at(Vector3(24,2,92))

func _time_of_day() -> void:
	layout.dusk(evening)
	light.light_energy = .23 if evening else 1.22
	sky.ambient_light_energy = .32 if evening else .68
	sky.background_color = Color("46446c") if evening else Color("edbf91")
	sky.fog_light_color = sky.background_color

func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion and not aerial:
		yaw -= event.relative.x*.0027
		pitch = clampf(pitch-event.relative.y*.0027,-1.1,1.15)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE: get_tree().quit()
			KEY_ENTER:
				if not revealed:
					revealed = layout.unveil()
					ui.text = "Market Street   /   WASD walk    Shift run    M overlook    L dusk    R Hearth    Esc exit"
			KEY_R: _home()
			KEY_L:
				evening = not evening
				_time_of_day()
			KEY_M:
				aerial = not aerial
				if aerial:
					_overview()

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	if revealed:
		age += delta
		var progress := fmod(age*2.15,tour.get_baked_length())
		var p := tour.sample_baked(progress)
		layout.mayor.position = Layout.walk_point(p)
		layout.drive(maxf(9,112-age*3.6))
	if aerial:
		return
	var input := Input.get_vector("walk_left","walk_right","walk_forward","walk_back")
	var velocity := Vector3(input.x,0,input.y).rotated(Vector3.UP,yaw)
	velocity *= Layout.Movement.RUN if Input.is_action_pressed("run") else Layout.Movement.WALK
	velocity.y = minf(traveller.velocity.y,0)-Layout.Movement.GRAVITY*delta
	traveller.velocity = velocity
	traveller.move_and_slide()
	if traveller.position.y < -20:
		_home()
	_follow()
