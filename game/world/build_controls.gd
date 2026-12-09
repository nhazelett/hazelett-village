extends Node3D

const Rules = preload("res://world/build_rules.gd")
const Timber = preload("res://world/build_mesh.gd")
var reticle := Label.new()
var palette := PanelContainer.new()
var help := Label.new()
var ghost := MeshInstance3D.new()
var boundary := MeshInstance3D.new()
var valid_mat := StandardMaterial3D.new()
var invalid_mat := StandardMaterial3D.new()
var active := false
var selected := "floor"
var turn := 0
var aim := Vector3.ZERO
var target := ""
var pickup_id := ""
var held_time := 0.0
var pickup_consumed := false
var aimed := false
var _warning_until := 0

func _ready() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var hud := Control.new()
	canvas.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(reticle)
	reticle.text = "+"
	reticle.add_theme_constant_override("outline_size", 3)
	reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	reticle.grow_vertical = Control.GROW_DIRECTION_BOTH
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle.hide()
	hud.add_child(palette)
	palette.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#2b2523ee")
	panel_style.border_color = Color("#92765c")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(6)
	palette.add_theme_stylebox_override("panel", panel_style)
	var margin := MarginContainer.new()
	for side in ["left","top","right","bottom"]:
		margin.add_theme_constant_override("margin_"+side, 14)
	palette.add_child(margin)
	var content := VBoxContainer.new()
	margin.add_child(content)
	var title := Label.new()
	title.text = "Build in the village"
	title.add_theme_font_size_override("font_size", 24)
	content.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 3
	content.add_child(grid)
	for piece: String in Rules.catalog.pieces:
		var entry: Dictionary = Rules.catalog.pieces[piece]
		var button := Button.new()
		button.text = "%s\n%d wood" % [entry.label, entry.cost.wood]
		if entry.cost.stone:
			button.text += " + %d stone" % entry.cost.stone
		button.custom_minimum_size = Vector2(155, 54)
		button.pressed.connect(select.bind(piece))
		grid.add_child(button)
	palette.reset_size()
	palette.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	palette.hide()
	hud.add_child(help)
	help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	help.offset_left = -375
	help.offset_right = 375
	help.offset_top = -88
	help.offset_bottom = -32
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.add_theme_constant_override("outline_size", 4)
	help.hide()
	add_child(ghost)
	add_child(boundary)
	for mat in [valid_mat, invalid_mat]:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	valid_mat.albedo_color = Color(0.40, 0.94, 0.63, 0.57)
	invalid_mat.albedo_color = Color(1.0, 0.28, 0.23, 0.63)
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.hide()
	_make_boundary()
	boundary.hide()
	NetTransport.build_hint.connect(_warning)

func _make_boundary() -> void:
	var mesh := ImmediateMesh.new()
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("#c2ab79")
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, ink)
	var zone: Dictionary = Rules.catalog.village
	var center := Vector2(zone.center[0], zone.center[1])
	for i in 128:
		for offset: float in [0.0, 0.42]:
			var p := center + Vector2.RIGHT.rotated(TAU * (i + offset) / 128) * float(zone.radius)
			mesh.surface_add_vertex(Vector3(p.x, Rules.Ground.height_at(p.x, p.y) + 0.14, p.y))
	for lot: Dictionary in zone.lots:
		var b: Array = lot.bounds
		var corners := [Vector2(b[0], b[1]), Vector2(b[2], b[1]), Vector2(b[2], b[3]), Vector2(b[0], b[3])]
		for i in 4:
			var a: Vector2 = corners[i]
			var end: Vector2 = corners[(i + 1)%4]
			var steps := ceili(a.distance_to(end))
			for j in steps:
				for offset: float in [0.0, 0.52]:
					var p := a.lerp(end, (j + offset) / steps)
					mesh.surface_add_vertex(Vector3(p.x, Rules.Ground.height_at(p.x, p.y) + 0.11, p.y))
	mesh.surface_end()
	boundary.mesh = mesh

func _body() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("local_player")

func close() -> void:
	active = false
	reticle.hide()
	palette.hide()
	help.hide()
	ghost.hide()
	boundary.hide()
	pickup_id = ""
	held_time = 0
	var player := _body()
	if player:
		player.building = false
		player.controls_enabled = not get_parent().get_node("Pause").visible
	get_parent()._update_mouse()

func select(piece: String) -> void:
	selected = piece
	turn = 0
	aimed = false
	reticle.show()
	ghost.mesh = Timber.mesh(piece)
	palette.hide()
	_body().controls_enabled = true
	get_parent()._update_mouse()

func handle(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_B:
			if palette.visible:
				close()
			else:
				active = true
				palette.show()
				reticle.hide()
				boundary.show()
				ghost.hide()
				help.hide()
				var player := _body()
				if not player:
					close()
					return true
				player.building = true
				player.controls_enabled = false
				player.cancel_gather()
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			return true
		if active and (event.physical_keycode == KEY_ESCAPE or event.is_action_pressed("ui_cancel")):
			close()
			return true
		if active and not palette.visible and event.physical_keycode == KEY_R:
			turn = (turn + 1)%4
			return true
	if active and not palette.visible and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if aimed:
			NetTransport.build("place", selected, aim, turn, target)
		return true
	return false

func _warning(message: String) -> void:
	help.text = message
	_warning_until = Time.get_ticks_msec() + 600

func _physics_process(delta: float) -> void:
	var player := _body()
	if not player or not NetTransport.registry or not player.orbit or not get_parent().get_node("HUD").visible:
		return
	if palette.visible or not player.controls_enabled:
		if not palette.visible:
			help.hide()
		held_time = 0
		return
	var camera: Camera3D = player.orbit.camera
	var center := camera.get_viewport().get_visible_rect().size / 2
	var from := camera.project_ray_origin(center)
	var ray := camera.project_ray_normal(center)
	var query := PhysicsRayQueryParameters3D.create(from, from + ray * (Rules.REACH + 6), 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	target = ""
	aimed = not hit.is_empty()
	if aimed:
		aim = hit.position
		var collider: Node = hit.collider
		var id: String = collider.get_meta("world_id","")
		if NetTransport.registry.objects.get(id, {}).get("kind") == "building":
			target = id
	var anchor: Dictionary = NetTransport.registry.objects.get(target, {})
	player.door_target = target if anchor.get("piece") == "door" and Rules.point(anchor).distance_to(player.position) < 3.2 else ""
	if not active and anchor.get("piece") == "doorway":
		for id: String in NetTransport.registry.nearby(aim):
			var door: Dictionary = NetTransport.registry.objects[id]
			if door.get("piece") == "door" and Rules.point(door).distance_to(Rules.point(anchor)) < 0.02 and Rules.point(door).distance_to(player.position) < 3.2:
				player.door_target = id
				break
	if not active:
		help.visible = not player.door_target.is_empty()
		if help.visible:
			help.text = "E  Close door" if NetTransport.registry.objects[player.door_target].open else "E  Open door"
		return
	help.show()
	ghost.visible = aimed
	if not aimed:
		help.text = "Aim at the ground or a piece  ·  B  Pieces  ·  Esc  Finish"
		held_time = 0
		return
	var plan := Rules.snap(selected, aim, turn, anchor)
	var positions := []
	for body in get_parent().get_node("World/Players").get_children():
		positions.append(body.position)
	var reason := Rules.validate(plan, NetTransport.registry, NetTransport.gathering, player.position, positions)
	ghost.position = Rules.point(plan)
	ghost.rotation.y = plan.yaw
	ghost.material_override = valid_mat if reason.is_empty() else invalid_mat
	var holding := Input.is_action_pressed("build_pickup") and get_window().has_focus()
	if not holding:
		pickup_consumed = false
	if pickup_id != target or not holding:
		held_time = 0
	pickup_id = target
	if not target.is_empty() and holding and not pickup_consumed:
		held_time += delta
		if held_time >= 0.65:
			NetTransport.build("remove","", aim, 0, target)
			pickup_consumed = true
			held_time = 0
	if Time.get_ticks_msec() >= _warning_until:
		var caption: String = Rules.catalog.pieces[selected].label if reason.is_empty() else reason
		if held_time > 0:
			caption = "Picking up %s   %d%%" % [Rules.catalog.pieces[anchor.piece].label, mini(100, roundi(100 * held_time / 0.65))]
		help.text = "%s   ·   Click  Place   ·   R  Rotate   ·   Hold F  Pick up   ·   B  Pieces   ·   Esc  Finish" % caption
