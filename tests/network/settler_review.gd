extends "res://art/gallery/cabin_gallery.gd"
## Private casting room. The eight external GLBs never enter the game project.
## Run the scene from a test copy with a Characters folder next to its executable.
const SkyDriver = preload("res://world/sky/sky_driver.gd")
const BUILDS := ["Lean", "Muscular", "Large", "Petite"]
const CLIPS := ["Idle-loop", "Walk-loop", "Run-loop"]
const LIGHT := ["Day", "Dusk", "Night"]
# Backward travel of the planted sole, in m/s, including exported root scale.
const WALK := [1.0284, 1.0297, 1.0272, .9214, 1.0354, 1.0277, 1.029, .9036]
const RUN := [4.344, 4.3479, 4.3455, 3.8919, 4.3426, 4.3481, 4.3423, 3.7775]
const MID := Vector3(-.35, 0, 3.20)
var sky_driver: SkyDriver
var actors: Array[Node3D] = []
var mixers: Array[AnimationPlayer] = []
var sizes: Array[float] = []
var dynamic_aim := 0.0
var failures := 0
const NORMAL_STRENGTH := .43
var view := 0 # all, men, women, individual
var chosen := 2
var clip := 0
var light := 0
var turn := .2
var zoom := 1.0
var frozen := false
var walking := false
var track_phase := 0.0
var loaded := false
var path_out := OS.get_environment("HV_FRAMES")
var mode := OS.get_environment("HV_REVIEW")
var start_ms := Time.get_ticks_msec()
var loading := Label.new()

func _ready() -> void:
	get_tree().auto_accept_quit = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DisplayServer.window_set_title("Hazelett Village  /  The Clearing")
	get_viewport().msaa_3d = Viewport.MSAA_4X
	add_child(camera)
	add_child(ui)
	title.free()
	switcher.free()
	ui.add_child(loading)
	loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading.add_theme_font_size_override("font_size", 23)
	loading.add_theme_constant_override("outline_size", 8)
	loading.text = "Opening the clearing…"
	await RenderingServer.frame_post_draw
	stage = Node3D.new()
	add_child(stage)
	_make_cabin()
	stage.get_child(3).set_process(false)
	for label: Label3D in stage.find_children("*", "Label3D", true, false):
		label.hide()
	var lighting := stage.get_node("ClearingLight")
	sky_driver = SkyDriver.new()
	add_child(sky_driver)
	sky_driver.setup(lighting.get_node("Environment").environment, lighting.get_node("LastLight"))
	_light(0)
	camera.make_current()
	_place_camera()
	var folder := OS.get_environment("HV_CHARACTERS")
	if folder.is_empty():
		folder = OS.get_executable_path().get_base_dir().path_join("Characters")
	for i in 8:
		var stem := "HV_%s_%s" % ["M" if i < 4 else "F", BUILDS[i % 4]]
		loading.text = "Meeting the settlers    %d / 8" % (i+1)
		await RenderingServer.frame_post_draw
		if not _load_actor(folder.path_join(stem + ".glb"), i):
			loading.text = "Could not open %s.glb\nKeep the Characters folder beside the preview.\nPress Esc to close." % stem
			if not mode.is_empty():
				get_tree().quit(1)
			return
	loading.queue_free()
	loaded = true
	_layout()
	_select_clip(0)
	print("LINEUP imported=8 ms=", Time.get_ticks_msec() - start_ms)
	_controls()
	if mode in ["check", "proof", "bench", "movie"] and not path_out.is_empty():
		_review.call_deferred()

func _load_actor(file: String, i: int) -> bool:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(file, state) != OK:
		return false
	var figure := document.generate_scene(state, 30.0, false, false) as Node3D
	if not figure:
		return false
	stage.add_child(figure)
	figure.hide()
	var players := figure.find_children("*", "AnimationPlayer", true, false)
	var rigs := figure.find_children("*", "Skeleton3D", true, false)
	var bodies := figure.find_children("*", "MeshInstance3D", true, false)
	if players.size() != 1 or rigs.size() != 1 or bodies.size() != 1:
		return false
	var player: AnimationPlayer = players.front()
	var rig: Skeleton3D = rigs.front()
	var body: MeshInstance3D = bodies.front()
	if rig.get_bone_count() != 65 or body.skin == null:
		return false
	for key in CLIPS:
		if not player.has_animation(key):
			return false
		var anim := player.get_animation(key)
		anim.loop_mode = Animation.LOOP_LINEAR
	var material := body.get_active_material(0) as BaseMaterial3D
	if not material or not material.albedo_texture:
		return false
	# Runtime glTF has no editor texture import. Supply mip levels where absent.
	for slot in ["albedo_texture", "normal_texture", "roughness_texture"]:
		var tex := material.get(slot) as Texture2D
		if not tex:
			continue
		var pixels := tex.get_image()
		if pixels and not pixels.has_mipmaps() and pixels.generate_mipmaps(slot == "normal_texture") == OK:
			var filtered := ImageTexture.create_from_image(pixels)
			if tex == material.metallic_texture:
				material.metallic_texture = filtered
			material.set(slot, filtered)
	material.normal_scale = NORMAL_STRENGTH
	material.metallic_specular = .28
	material.albedo_color = Color("#d5bcae")
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var native := rig.global_basis.get_scale().y
	print("CAST ", figure.name, " joints=", rig.get_bone_count(), " root=", native,
		" size=", material.albedo_texture.get_size(), " clips=", player.get_animation_list(),
		" lengths=", player.get_animation(CLIPS[1]).length, "/", player.get_animation(CLIPS[2]).length)
	actors.append(figure)
	mixers.append(player)
	sizes.append(1.0)
	return true

func _light(which: int) -> void:
	light = which
	var looks := [SkyDriver.look(104.0), SkyDriver.dusk_look(), SkyDriver.night_look(0.0)]
	sky_driver.apply(looks[light], -1.0, 0.0)

func _select_clip(which: int) -> void:
	clip = which
	for i in mixers.size():
		var player := mixers[i]
		player.play(CLIPS[clip], .14 if mode.is_empty() else 0.0)
		player.advance(0.0)
		if frozen:
			player.pause()
		player.active = actors[i].visible

func _layout() -> void:
	for i in actors.size():
		var actor := actors[i]
		actor.visible = view == 0 or (view == 1 and i < 4) or (view == 2 and i >= 4) or (view == 3 and i == chosen)
		mixers[i].active = actor.visible
		if not actor.visible:
			continue
		var shift := 0.0
		if view == 0:
			shift = (i - 3.5) * 1.06
		elif view < 3:
			shift = ((i % 4) - 1.5) * 1.04
		var at := MID + Vector3.RIGHT * shift
		actor.scale = Vector3.ONE * sizes[i]
		actor.rotation.y = turn
		_ground(actor, at)
	_place_camera()

func _ground(actor: Node3D, at: Vector3) -> void:
	at.y = Ground.height_at(at.x, at.z) - (.00345 if clip == 2 else .0005) * actor.scale.y
	actor.position = at

func _place_camera() -> void:
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var height: float
	if view == 0:
		height = maxf(2.8, 9.2 / aspect)
	elif view < 3:
		height = maxf(2.66, 4.82 / aspect)
	else:
		height = maxf(2.55, 1.7 / aspect)
	var pivot := MID
	if walking and not actors.is_empty():
		pivot = actors[chosen].position
	var height_ratio := 1.0
	if view == 3 and not sizes.is_empty():
		height_ratio = sizes[chosen] * _native_cm() / 184.0
		height *= maxf(1.0, height_ratio)
	pivot.y += lerpf(.90 if ui.visible else .94, 1.41, clampf((1.0 - zoom) * 1.5, 0, 1)) * height_ratio
	if ui.visible:
		height *= 1.12 if view == 3 else 1.14
	camera.fov = 22.0 if view == 0 else 28.0
	var reach := height * zoom / (2 * tan(deg_to_rad(camera.fov) * .5))
	camera.position = pivot + Vector3(0, .096, 1).normalized().rotated(Vector3.UP, dynamic_aim) * reach
	camera.look_at(pivot)

func _process(delta: float) -> void:
	if not loaded or not walking or frozen or mode == "movie":
		return
	_track(delta)

func _track(delta: float) -> void:
	# Traverse a ring around the lit hearth. Walk stays planted while run keeps its flight.
	var pace: float = RUN[chosen] if clip == 2 else WALK[chosen]
	var r := 2.58
	track_phase += delta * pace * sizes[chosen] / r
	var actor := actors[chosen]
	_ground(actor, Vector3(sin(track_phase) * r, 0, 4.86 + cos(track_phase) * r))
	actor.rotation.y = PI * .5 + track_phase
	_place_camera()

func _shot(tag: String, frames := 4) -> void:
	for j in frames:
		await RenderingServer.frame_post_draw
	var result := get_viewport().get_texture().get_image().save_png(path_out.path_join(tag + ".png"))
	if result != OK:
		failures += 1
		push_error("Capture failed: " + tag)
	print("SHOT ", tag)
var tabs: Array[Button] = []
var lights: Array[Button] = []
var movement: Array[Button] = []
var solo_bar: HBoxContainer
var caption: Label
var stature: HSlider
var measurement: Label
var pause_button: Button
var trail: Button
var hint: Label
var drag_length := 0.0
var drag_start := Vector2.ZERO
var dragging := false

func _box(color: String, corner: int, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(color)
	box.set_corner_radius_all(corner)
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box

func _row(top: bool) -> HBoxContainer:
	var panel := PanelContainer.new()
	ui.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP if top else Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_END if top else Control.GROW_DIRECTION_BEGIN
	panel.position.y += 15 if top else -15
	var bg := _box("#191d19ee", 12, 9)
	bg.set_border_width_all(1)
	bg.border_color = Color("#e2bd8150")
	bg.shadow_color = Color("#08090650")
	bg.shadow_size = 8
	panel.add_theme_stylebox_override("panel", bg)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	panel.add_child(row)
	return row

func _button(row: HBoxContainer, label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", Color("#faebcc"))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color("#302313"))
	b.add_theme_color_override("font_hover_pressed_color", Color("#302313"))
	b.add_theme_stylebox_override("normal", _box("#00000000", 7, 12))
	b.add_theme_stylebox_override("hover", _box("#565543", 7, 12))
	b.add_theme_stylebox_override("pressed", _box("#efc681", 7, 12))
	b.add_theme_stylebox_override("hover_pressed", _box("#ffdaa1", 7, 12))
	b.pressed.connect(action)
	row.add_child(b)
	return b

func _controls() -> void:
	solo_bar = HBoxContainer.new()
	caption = Label.new()
	stature = HSlider.new()
	measurement = Label.new()
	hint = Label.new()
	var upper := _row(true)
	for i in 4:
		tabs.append(_button(upper, ["All eight", "Male", "Female", "Solo"][i], _switch_view.bind(i)))
	upper.add_child(VSeparator.new())
	for i in 3:
		lights.append(_button(upper, LIGHT[i], _change_light.bind(i)))
	upper.add_child(VSeparator.new())
	_button(upper, "Reset", _reset)
	_button(upper, "Exit", _back)
	var lower := _row(false)
	lower.add_child(solo_bar)
	_button(solo_bar, "‹", _step.bind(-1))
	caption.custom_minimum_size.x = 151
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_color_override("font_color", Color("#ffdaa1"))
	solo_bar.add_child(caption)
	_button(solo_bar, "›", _step.bind(1))
	solo_bar.add_child(VSeparator.new())
	measurement.custom_minimum_size.x = 70
	measurement.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	solo_bar.add_child(measurement)
	stature.min_value = 145
	stature.max_value = 205
	stature.step = 1
	stature.custom_minimum_size.x = 108
	stature.focus_mode = Control.FOCUS_NONE
	stature.tooltip_text = "Reference height in centimetres"
	stature.value_changed.connect(_resize_actor)
	solo_bar.add_child(stature)
	solo_bar.add_child(VSeparator.new())
	for i in 3:
		movement.append(_button(lower, ["Stand", "Walk", "Run"][i], _change_clip.bind(i)))
	lower.add_child(VSeparator.new())
	trail = _button(lower, "Follow", _toggle_track)
	trail.tooltip_text = "Follow one settler across the clearing"
	pause_button = _button(lower, "Pause", _toggle_pause)
	hint.text = "Click a settler for solo view     /     Drag to turn     /     Scroll to zoom     /     H hides controls"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color("#fff2d9"))
	hint.add_theme_color_override("font_outline_color", Color("#21140fe0"))
	hint.add_theme_constant_override("outline_size", 5)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position.y -= 92
	get_viewport().size_changed.connect(_fit)
	_fit()
	_sync()

func _fit() -> void:
	var width := get_viewport().get_visible_rect().size.x
	var factor := clampf(width / 975.0, .45, 1.0)
	for item: Control in ui.get_children():
		if not item is PanelContainer and item != hint:
			continue
		item.pivot_offset = Vector2(item.size.x * .5, item.size.y if item.anchor_top > .5 else 0.0)
		item.scale = Vector2.ONE * factor
	_place_camera()

func _sync() -> void:
	for list in [tabs, lights, movement]:
		var selected := view if list == tabs else (light if list == lights else clip)
		for i in list.size():
			list[i].toggle_mode = true
			list[i].set_pressed_no_signal(i == selected)
	solo_bar.visible = view == 3
	trail.toggle_mode = true
	trail.set_pressed_no_signal(walking)
	pause_button.text = "Play" if frozen else "Pause"
	caption.text = ("Male" if chosen < 4 else "Female") + "  /  " + BUILDS[chosen % 4]
	stature.set_value_no_signal(roundf(sizes[chosen] * _native_cm()))
	measurement.text = "%d cm" % int(stature.value)
	hint.visible = view != 3
	_fit.call_deferred()

func _native_cm() -> float:
	return [184.0, 184.0, 184.0, 164.864, 184.0, 184.0, 184.0, 160.08][chosen]

func _resize_actor(value: float) -> void:
	sizes[chosen] = value / _native_cm()
	actors[chosen].scale = Vector3.ONE * sizes[chosen]
	measurement.text = "%d cm" % int(value)
	if walking:
		_track(0.0)
	else:
		_layout()

func _switch_view(next: int) -> void:
	walking = false
	dynamic_aim = 0
	zoom = 1
	view = next
	if next in [1, 2]:
		chosen = (next - 1) * 4 + chosen % 4
	_layout()
	_sync()

func _step(amount: int) -> void:
	chosen = posmod(chosen + amount, 8)
	view = 3
	_layout()
	if walking:
		_track(0.0)
	_sync()

func _change_light(next: int) -> void:
	_light(next)
	_sync()

func _change_clip(next: int) -> void:
	if next == 0 and walking:
		_switch_view(3)
	frozen = false
	_select_clip(next)
	_sync()

func _toggle_pause() -> void:
	frozen = not frozen
	for player in mixers:
		if frozen:
			player.pause()
		else:
			player.play()
	_sync()

func _toggle_track() -> void:
	if walking:
		_switch_view(3)
		return
	_switch_view(3)
	walking = true
	track_phase = -.94
	_change_clip(maxi(1, clip))
	_track(0)
	_sync()

func _reset() -> void:
	sizes.fill(1.0)
	turn = .23
	chosen = 2
	_switch_view(0)
	_change_clip(0)
	_change_light(0)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()
	if not loaded:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_H:
				ui.visible = not ui.visible
				_place_camera()
			KEY_SPACE: _toggle_pause()
			KEY_RIGHT: _step(1)
			KEY_LEFT: _step(-1)
			KEY_R: _reset()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				dragging = true
				drag_length = 0
				drag_start = event.position
			else:
				if dragging and drag_length < 5 and view < 3:
					_pick(drag_start)
				dragging = false
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom * (.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.11), .36, 1.35)
			_place_camera()
	if event is InputEventMouseMotion and dragging and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		drag_length += event.relative.length()
		if walking:
			dynamic_aim -= event.relative.x * .007
			_place_camera()
		else:
			turn += event.relative.x * .009
			_layout()

func _pick(point: Vector2) -> void:
	var nearest := -1
	var best := INF
	for i in actors.size():
		if not actors[i].visible:
			continue
		var foot := camera.unproject_position(actors[i].position)
		var top := camera.unproject_position(actors[i].position + Vector3.UP * 2.1)
		var distance := absf(point.x - foot.x)
		if point.y <= foot.y and point.y >= top.y and distance < (foot.y - top.y) * .26 and distance < best:
			best = distance
			nearest = i
	if nearest >= 0:
		chosen = nearest
		_switch_view(3)

func _back() -> void:
	get_tree().quit()

func _review() -> void:
	for voice: AudioStreamPlayer3D in stage.find_children("*", "AudioStreamPlayer3D", true, false):
		voice.stop()
	if mode == "bench":
		await _measure()
	elif mode == "movie":
		await _film()
	else:
		await _verify()
	print("REVIEW rigs=", actors.size(), " failures=", failures, " frames=", Engine.get_frames_drawn())
	get_tree().quit(int(failures != 0))

func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func _verify() -> void:
	await _shot("controls", 10)
	_switch_view(1)
	_change_clip(1)
	await _shot("men-ui", 12)
	_step(0)
	_change_light(1)
	_toggle_pause()
	await _shot("solo", 6)
	_toggle_pause()
	_step(5)
	stature.value = 145
	_toggle_track()
	await _shot("tiny", 12)
	stature.value = 205
	_change_clip(2)
	_change_light(2)
	await _shot("tall", 12)
	_reset()
	for i in 8:
		_switch_view(0)
		_pick(camera.unproject_position(actors[i].position + Vector3.UP))
		_expect(chosen == i and view == 3, "Could not select settler %d" % i)
		var rig: Skeleton3D = actors[i].find_children("*", "Skeleton3D", true, false)[0]
		_expect(is_equal_approx(rig.global_basis.get_scale().y, _native_cm()/184.0), "Unexpected native height")
		_toggle_track()
		for motion in [1, 2]:
			_change_clip(motion)
			var before := actors[i].position
			var phase := mixers[i].current_animation_position
			for j in 8:
				await RenderingServer.frame_post_draw
			_expect(before.distance_to(actors[i].position) > .001, "No forward travel")
			_expect(mixers[i].current_animation_position != phase, "No clip progress")
			_expect(actors[i].global_transform.is_finite(), "Non-finite placement")
			_expect(absf(actors[i].position.y - Ground.height_at(actors[i].position.x, actors[i].position.z)) < .005, "Incorrect ground placement")
	_reset()
	ui.hide()
	_toggle_pause()
	for j in 3:
		_light(j)
		for k in 3:
			view = k
			zoom = .94
			turn = .32
			_layout()
			await _shot("%s-%s" % [LIGHT[j], ["Eight", "Male", "Female"][k]])
	view = 3
	chosen = 2
	zoom = .86
	dynamic_aim = .4
	turn = .98
	_layout()
	for j in 3:
		_light(j)
		await _shot("Large-" + LIGHT[j])

func _measure() -> void:
	# Fixed wide camera and all eight models resident. Only visibility and playback change.
	ui.hide()
	_reset()
	_change_clip(1)
	var size := get_viewport().get_visible_rect().size
	for count in [1, 8, 8, 1]:
		for i in 8:
			actors[i].visible = count == 8 or i == 2
			mixers[i].active = actors[i].visible
		var times: Array[float] = []
		for j in 80:
			await RenderingServer.frame_post_draw
		var last := Time.get_ticks_usec()
		for j in 360:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			times.append((now-last)/1000.0)
			last = now
		times.sort()
		print("FRAME ", size, " actors=", count, " median_ms=", times[180], " p95_ms=", times[341],
			" draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" gpu=", RenderingServer.get_video_adapter_name())

func _film() -> void:
	ui.hide()
	var frame := 0
	# camera groups, body, motion, time of day, frames, starting / ending yaw, framing
	for take in [
		[0,2,0,0,64,.25,.25,.96],
		[1,2,1,0,104,.10,.77,.96],
		[2,6,1,0,104,.10,.77,.96],
		[3,2,1,1,136,-1.6,.0,.93],
		[3,7,2,0,112,-1.3,.0,.96],
		[1,2,2,2,72,.42,.42,.96],
		[2,6,2,2,72,.42,.42,.96],
		[0,2,0,1,56,-.18,-.18,.96]]:
		view = take[0]
		chosen = take[1]
		_select_clip(take[2])
		_light(take[3])
		zoom = take[7]
		walking = view == 3
		track_phase = take[5]
		for player in mixers:
			player.pause()
		for j in int(take[4]):
			var t := float(j) / float(take[4] - 1)
			if walking:
				dynamic_aim = .2 if chosen == 2 else -.12
				_layout()
				_track(0 if j == 0 else 1.0/30.0)
			else:
				dynamic_aim = 0.0
				turn = lerpf(take[5], take[6], smoothstep(0, 1, t))
				_layout()
			for i in 8:
				if actors[i].visible:
					var ap := mixers[i]
					ap.seek(fposmod(float(j)/30.0, ap.get_animation(CLIPS[clip]).length), true)
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			_expect(img.save_jpg(path_out.path_join("cast-%04d.jpg" % frame), .965) == OK, "Frame write failed")
			frame += 1
		print("FILM frames=", frame)
