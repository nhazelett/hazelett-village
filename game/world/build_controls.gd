extends Node3D

const Rules = preload("res://world/build_rules.gd")
const Placement = preload("res://world/build_placement.gd")
const Timber = preload("res://world/build_mesh.gd")
const Fence = preload("res://world/fence_line.gd")
const Supports = preload("res://world/build_supports.gd")
const Cursor = preload("res://world/build_cursor.gd")
const GROUPS := {
	"Cabin": ["floor", "wall", "doorway", "door", "window", "stairs"],
	"Roof": ["roof", "flat_roof", "ridge", "pillar"],
	"Yard": ["fence", "gate", "garden_bed", "lantern"],
	"Home": ["bench", "wood_crate", "hanging_lantern"]
}
var category := "Cabin"
var tabs := HBoxContainer.new()
var grid := GridContainer.new()
var cursor := Cursor.new()
var placement_aim := Vector3.ZERO
var can_place := false
var line_start := Vector2.INF
var line_press := Vector2.INF
var line_view := MultiMeshInstance3D.new()
var support_view := Supports.new()
var support_signature := []
var aim_label := Label.new()
var outline := MeshInstance3D.new()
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
var item_yaw := 0.0
var was_stepped := false
var preview_rotation := 0.0
var support_target := ""
var face_normal := Vector3.UP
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
	hud.add_child(aim_label)
	aim_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	aim_label.offset_left = -230
	aim_label.offset_right = 230
	aim_label.offset_top = 19
	aim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim_label.add_theme_constant_override("outline_size", 5)
	aim_label.modulate = Color("#ffe2a0")
	aim_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_label.hide()
	var gold := ShaderMaterial.new()
	gold.shader = preload("res://world/target_outline.gdshader")
	outline.material_override = gold
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outline)
	outline.hide()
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
	title.text = "Build"
	title.add_theme_font_size_override("font_size", 24)
	content.add_child(title)
	content.add_child(tabs)
	var group := ButtonGroup.new()
	for section: String in GROUPS:
		var tab := Button.new()
		tab.text = section
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = section == category
		tab.pressed.connect(_show_section.bind(section))
		tabs.add_child(tab)
	grid.columns = 2
	content.add_child(grid)
	_show_section(category)
	var aim_help := Label.new()
	aim_help.text = "Number keys switch pieces\nHold right mouse to aim"
	aim_help.modulate = Color("#ddc8a0")
	content.add_child(aim_help)
	palette.reset_size()
	palette.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 10)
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
	add_child(line_view)
	line_view.multimesh = MultiMesh.new()
	line_view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	line_view.multimesh.mesh = Timber.standalone_mesh("fence")
	line_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(support_view)
	NetTransport.object_event.connect(func(_row): support_signature.clear())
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

func _show_section(section: String) -> void:
	category = section
	for old in grid.get_children():
		grid.remove_child(old)
		old.queue_free()
	for piece: String in GROUPS[section]:
		var entry: Dictionary = Rules.catalog.pieces[piece]
		var button := Button.new()
		button.text = "%d   %s\n%d wood" % [grid.get_child_count()+1, entry.label, entry.cost.wood]
		if entry.cost.stone:
			button.text += " + %d stone" % entry.cost.stone
		button.custom_minimum_size = Vector2(184, 58)
		button.pressed.connect(select.bind(piece))
		grid.add_child(button)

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

func clear_preview() -> void:
	cursor.reset()
	can_place = false
	line_start = Vector2.INF
	line_press = Vector2.INF
	line_view.hide()
	support_view.hide()

func close() -> void:
	clear_preview()
	active = false
	outline.hide()
	aim_label.hide()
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
	clear_preview()
	if piece != selected and not (selected in Rules.WALLS and piece in Rules.WALLS):
		turn = 0
		item_yaw = 0.0
	selected = piece
	ghost.hide()
	was_stepped = false
	aimed = false
	reticle.show()
	ghost.mesh = Timber.standalone_mesh(piece)
	palette.hide()
	_body().controls_enabled = true
	get_parent()._update_mouse()

func handle(event: InputEvent) -> bool:
	if palette.visible:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
			return true
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var player := _body()
			if player and player.orbit:
				player.orbit.rotate_view(event.screen_relative)
			return true
	if event is InputEventKey and event.pressed and not event.echo:
		if active and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_6:
			var index: int = event.physical_keycode - KEY_1
			if index < GROUPS[category].size():
				select(GROUPS[category][index])
			return true
		if event.physical_keycode == KEY_B:
			if palette.visible:
				close()
			else:
				active = true
				clear_preview()
				palette.show()
				reticle.show()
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
			if Rules.is_item(selected):
				rotate_item(1, event.shift_pressed)
			else:
				turn = (turn + 1) % 4
			return true
	if active and not palette.visible and selected=="fence" and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if aimed and not Input.is_action_pressed("build_pickup"):
			var post := Fence.flat(aim)
			if event.pressed:
				if line_start.is_finite():
					NetTransport.draw_fence(line_start,post)
					clear_preview()
				else:
					line_start = Fence.snap(post,NetTransport.registry,NetTransport.evening.data.index==2)
					line_press = post
			elif line_press.is_finite() and post.distance_to(line_press)>.30:
				NetTransport.draw_fence(line_start,post)
				clear_preview()
		if not event.pressed:
			line_press = Vector2.INF
		return true
	if active and not palette.visible and event is InputEventMouseButton and event.pressed:
		if not Rules.is_item(selected) and selected != "ridge" and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			turn = posmod(turn + (1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1),4)
			return true
		if Rules.is_item(selected) and selected != "fence" and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			rotate_item(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1, event.shift_pressed, event.factor)
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			if can_place and ghost.visible and not Input.is_action_pressed("build_pickup"):
				NetTransport.build("place", selected, placement_aim, preview_rotation,
					support_target if Rules.is_item(selected) else target, face_normal)
			return true
	return false

func rotate_item(sign_value: int, stepped: bool, amount := 1.0) -> void:
	if stepped:
		item_yaw = snappedf(item_yaw, PI / 12.0) + sign_value * PI / 12.0
	else:
		item_yaw += sign_value * maxf(amount, 0.1) * deg_to_rad(3.0)
	item_yaw = wrapf(item_yaw, -PI, PI)

func _warning(message: String) -> void:
	help.text = message
	_warning_until = Time.get_ticks_msec() + 600

func _physics_process(delta: float) -> void:
	can_place = false
	var player := _body()
	if player:
		player.door_target = ""
	if not player or not NetTransport.registry or not player.orbit or not get_parent().get_node("HUD").visible or (not palette.visible and not player.controls_enabled):
		cursor.reset()
		aimed = false
		line_view.hide()
		support_view.hide()
		ghost.hide()
		outline.hide()
		aim_label.hide()
		reticle.hide()
		help.hide()
		held_time = 0
		return
	var camera: Camera3D = player.orbit.camera
	var center := camera.get_viewport().get_visible_rect().size / 2
	var from := camera.project_ray_origin(center)
	var ray := camera.project_ray_normal(center)
	var query := PhysicsRayQueryParameters3D.create(from, from + ray * (Rules.REACH + 6), 1, [player.get_rid()])
	var holding := Input.is_action_pressed("build_pickup") and get_window().has_focus()
	if active and not palette.visible and selected == "door" and not holding:
		query.collision_mask |= Cursor.DOOR_SOCKET
		query.collide_with_areas = true
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	target = ""
	support_target = ""
	aimed = not hit.is_empty()
	if aimed:
		aim = hit.position
		face_normal = -ray if hit.normal == Vector3.ZERO else hit.normal
		var id := Placement.surface_id(hit.collider)
		support_target = id
		if NetTransport.registry.objects.get(id, {}).get("kind") == "building":
			target = id
	var anchor: Dictionary = NetTransport.registry.objects.get(target, {})
	var reachable := not anchor.is_empty() and Rules.point(anchor).distance_to(player.position) <= Rules.REACH
	var reclaimable: bool = reachable and NetTransport.registry.changes.get(target,{}).get("op") == "add"
	reticle.visible = active or holding or reachable
	outline.visible = reachable
	aim_label.visible = reachable and (not active or palette.visible or holding)
	if reachable:
		var objects := get_parent().get_node("World/Objects")
		outline.mesh = objects.aimed_mesh(target)
		outline.global_transform = objects.get_node(NodePath(target)).global_transform
		aim_label.text = reclaim_label(anchor, reclaimable)
		if active and not palette.visible and not holding and anchor.piece in Rules.WALLS and selected not in Rules.WALLS:
			aim_label.visible = true
			aim_label.text = "Partition" if Supports.partition(anchor, NetTransport.registry) else Cursor.face_label(anchor, from)
		if held_time > 0:
			aim_label.text += "  %d%%" % roundi(100 * held_time / .65)
	# Local host removal can free the aimed physics body synchronously.
	_update_reclaim(target if reclaimable else "", holding, delta)
	if reachable and not NetTransport.registry.objects.has(target):
		outline.hide()
		aim_label.hide()
		target = ""
		support_target = ""
		aimed = false
	if palette.visible:
		return
	player.door_target = target if anchor.get("piece") in ["door", "gate"] and Rules.point(anchor).distance_to(player.position) < 3.2 else ""
	if anchor.get("piece") == "doorway":
		for id: String in NetTransport.registry.nearby(aim):
			var door: Dictionary = NetTransport.registry.objects[id]
			if door.get("piece") == "door" and Rules.point(door).distance_to(Rules.point(anchor)) < 0.02 and Rules.point(door).distance_to(player.position) < 3.2:
				player.door_target = id
				break
	if holding:
		player.door_target = ""
	if active and player.door_target != "":
		var door: Dictionary = NetTransport.registry.objects[player.door_target]
		aim_label.text = "E  %s %s" % ["Close" if door.open else "Open", door.piece]
		aim_label.show()
	if not active:
		if Time.get_ticks_msec() < _warning_until:
			help.show()
			return
		help.visible = not player.door_target.is_empty()
		if help.visible:
			var entry: Dictionary = NetTransport.registry.objects[player.door_target]
			help.text = "E  %s %s" % ["Close" if entry.open else "Open", entry.piece]
		return
	help.show()
	ghost.visible = aimed and not holding
	if not aimed:
		cursor.reset()
		line_view.hide()
		support_view.hide()
		help.text = "Aim at the ground or a piece  ·  B  Pieces  ·  Esc  Finish"
		held_time = 0
		return
	var item := Rules.is_item(selected)
	var stepped := item and Input.is_key_pressed(KEY_SHIFT)
	if was_stepped and not stepped:
		item_yaw = snappedf(item_yaw, PI / 12.0)
	was_stepped = stepped
	if item and Input.is_physical_key_pressed(KEY_R):
		item_yaw = wrapf(item_yaw + delta * PI / 2.0, -PI, PI)
	preview_rotation = item_yaw if item else float(turn)
	if stepped:
		preview_rotation = snappedf(item_yaw, PI / 12.0)
	var positions := []
	for body in get_parent().get_node("World/Players").get_children():
		positions.append(body.position)
	if selected=="fence":
		ghost.hide()
		support_view.hide()
		if not line_start.is_finite():
			line_view.hide()
			if Time.get_ticks_msec()>=_warning_until:
				help.text = "Click the first post, or hold and drag a fence line"
			return
		var plans := Fence.plans(line_start,Fence.flat(aim),NetTransport.registry,NetTransport.evening.data.index==2)
		var issue := Fence.check(plans,NetTransport.registry,NetTransport.gathering,player.position,positions,player.stable_id)
		preview_fence(plans,issue)
		line_view.visible = not holding
		return
	placement_aim = cursor.placement(selected, aim, target, anchor)
	var edge_wall: bool = selected in Rules.WALLS and anchor.get("piece") == "floor"
	if edge_wall:
		# Aim selects the edge. Flip only the facing, keeping the same socket.
		preview_rotation = float(Rules.FLIP_WALL) if turn % 2 else 0.0
	var replacing := ""
	var plan: Dictionary
	if selected=="gate" and anchor.get("piece")=="fence":
		plan = Fence.upgrade(anchor)
		replacing = target
	else:
		plan = NetTransport.placement_plan(selected,placement_aim,preview_rotation,support_target if item else target,
			face_normal,get_world_3d().direct_space_state)
	var reason := Rules.validate(plan, NetTransport.registry, NetTransport.gathering, player.position, positions, NetTransport.road_permit(plan),player.stable_id,replacing)
	can_place = ghost.visible and reason.is_empty()
	ghost.position = Rules.point(plan)
	ghost.basis = Rules.visual_basis(plan)
	ghost.material_override = valid_mat if reason.is_empty() else invalid_mat
	preview_supports(plan,ghost.material_override)
	support_view.visible = ghost.visible
	if Time.get_ticks_msec() >= _warning_until:
		var caption: String = Rules.catalog.pieces[selected].label if reason.is_empty() else reason
		if selected in Rules.WALLS and reason.is_empty():
			if Supports.partition(plan,NetTransport.registry):
				caption += "   ·   Partition"
			else:
				caption += "   ·   %s facing you" % Cursor.face_label(plan, from)
		elif selected == "doorway" and anchor.get("piece") == "doorway":
			caption = "Press 4 for a door, then aim through the opening"
		if reason=="" and NetTransport.lantern_snap(selected,aim).is_finite():
			caption = "Hang on the road hook" if selected == "hanging_lantern" else "Post lantern beside the road marker"
		if replacing!="" and reason=="":
			caption = "Replace fence with gate (fence refunded)"
		if held_time > 0:
			caption = "Picking up %s   %d%%" % [Rules.catalog.pieces[anchor.piece].label, mini(100, roundi(100 * held_time / 0.65))]
		if edge_wall:
			caption += "   ·   R / wheel  Flip"
		elif selected != "ridge" and replacing.is_empty():
			caption += "   ·   R / wheel  Rotate" + ("   ·   Shift  15°" if item else "")
		var action := "Click  Place" if can_place else str(Rules.catalog.pieces[selected].label)
		help.text = "%s\n%s   ·   1–%d  %s   ·   B  Pieces   ·   Hold F  Pick up   ·   Esc  Finish" % [caption, action, GROUPS[category].size(), category]


func preview_supports(plan: Dictionary, ink: Material) -> void:
	var signature := [plan.piece,plan.pos,plan.yaw,plan.level,ink]
	if signature!=support_signature:
		support_signature = signature
		support_view.material_override = ink
		support_view.update_piece("preview",plan,NetTransport.registry)
		support_view.flush()
		for batch: MultiMeshInstance3D in support_view.batches.values():
			batch.material_override = ink

func preview_fence(plans: Array,reason: String) -> void:
	if line_view.multimesh.instance_count!=plans.size():
		line_view.multimesh.instance_count = plans.size()
	for i in plans.size():
		line_view.multimesh.set_instance_transform(i,Transform3D(Rules.visual_basis(plans[i]),Rules.point(plans[i])))
	line_view.material_override = valid_mat if reason.is_empty() else invalid_mat
	line_view.show()
	if Time.get_ticks_msec()>=_warning_until:
		var cost: Dictionary = Rules.catalog.pieces.fence.cost
		help.text = "%d fence pieces   %d wood" % [plans.size(),plans.size()*int(cost.wood)]
		if cost.stone:
			help.text += " + %d stone" % (plans.size()*int(cost.stone))
		help.text += "\n"+("Release or click to place" if reason=="" else reason)

static func reclaim_label(record: Dictionary, reclaimable: bool) -> String:
	var label: String = "Roof panel" if record.piece == "roof" else Rules.catalog.pieces[record.piece].label
	if not reclaimable:
		return label + "  ·  Fixed"
	var amounts := PackedStringArray()
	for material: String in ["wood","stone"]:
		var n := int(record.paid.get(material,0))
		if n:
			amounts.append("%d %s" % [n,material])
	return "%s  ·  Refund %s" % [label,", ".join(amounts) if not amounts.is_empty() else "0"]

func _update_reclaim(id: String, holding: bool, delta: float) -> void:
	if not holding:
		pickup_consumed = false
	if pickup_id != id or not holding:
		held_time = 0
	pickup_id = id
	if holding and not id.is_empty() and not pickup_consumed:
		held_time += delta
		if held_time >= .65:
			NetTransport.build("remove","",aim,0,id)
			pickup_consumed = true
			held_time = 0
