extends CanvasLayer
## M: the hand-drawn valley map. Parchment base from map_paper.gd, live icons on
## top: you and the family, the Hearth, quest givers wearing a gold "!", the
## Whisperwood trail and gate, waystones, homesteads and danger spots. The side
## panel lists what people are waiting on you for; click a row or an icon to
## follow it on the compass. Purely local: nothing is sent to the host.
const Paper = preload("res://ui/map_paper.gd")
const Ground = preload("res://world/ground.gd")
const Way = preload("res://ui/wayfinding.gd")
const Areas = preload("res://world/world_areas.gd")
const Registry = preload("res://world/world_registry.gd")
const FACE = preload("res://ui/fonts/AlegreyaSans-Medium.ttf")
const BOLD = preload("res://ui/fonts/AlegreyaSans-Bold.ttf")
const INK := Color("#4a321e")
const INK_SOFT := Color("#78583a")
const PAPER := Color("#ecdcb8")
const GOLD := Color("#e8a828")
const HALF := 320.0
const MAX_ZOOM := 6.0
const LABELS_PATH := "res://world/data/map_labels.json"

signal visibility_changed_by_user(open: bool)

var finder                      # ui/wayfinder.gd
var view := MapView.new()
var panel := PanelContainer.new()
var list := VBoxContainer.new()
var sectors_box := CheckBox.new()
var _texture: ImageTexture
var _task := -1
var _image: Image
var _signature := ""
static var land: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/land.json"))
static var landmarks: Array = land.get("landmarks", [])
static var labels: Array = (JSON.parse_string(FileAccess.get_file_as_string(LABELS_PATH)) as Dictionary).get("labels", [])

func _ready() -> void:
	layer = 30
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(.17, .13, .1, .88)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	view.owner_map = self
	view.clip_contents = true
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(view)
	_build_panel()
	get_viewport().size_changed.connect(_layout)
	_layout()

func _build_panel() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.border_color = INK_SOFT
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	style.content_margin_left = 22
	style.content_margin_right = 18
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	column.add_child(_text("The Valley", 36, INK, false, true))
	column.add_child(_text("M or Esc to close  ·  scroll to zoom  ·  drag to look around  ·  click to follow", 15, INK_SOFT, true))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	sectors_box.text = "Show sectors"
	sectors_box.add_theme_font_override("font", FACE)
	sectors_box.add_theme_font_size_override("font_size", 17)
	sectors_box.add_theme_color_override("font_color", INK)
	sectors_box.add_theme_color_override("font_hover_color", INK)
	sectors_box.add_theme_color_override("font_pressed_color", INK)
	sectors_box.toggled.connect(func(_on): view.queue_redraw())
	column.add_child(sectors_box)

func _text(words: String, size: int, color: Color, wrap := false, bold := false) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font", BOLD if bold else FACE)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 300
	return label

func _layout() -> void:
	var screen := get_viewport().get_visible_rect().size
	var side := clampf(screen.x * .28, 300.0, 440.0)
	var square := minf(screen.y - 48.0, screen.x - side - 72.0)
	view.position = Vector2(24, (screen.y - square) * .5)
	view.size = Vector2(square, square)
	panel.position = Vector2(view.position.x + square + 24, view.position.y)
	panel.size = Vector2(screen.x - panel.position.x - 24, square)

## Start painting the parchment in the background. Safe to call again.
func prepare() -> void:
	if _texture or _task != -1 or not NetTransport.registry:
		return
	# Nobody can see a map in a headless copy (CI, servers): skip the painting so
	# it never competes with joining players for CPU.
	if DisplayServer.get_name() == "headless":
		return
	_task = WorkerThreadPool.add_task(func(): _image = Paper.paint())

func _exit_tree() -> void:
	# Never leave the painter running while the game shuts down.
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

func _process(_delta: float) -> void:
	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_texture = ImageTexture.create_from_image(_image)
		_image = null
		view.queue_redraw()
	if visible:
		view.queue_redraw()

func open() -> void:
	prepare()
	visible = true
	if finder:
		finder.refresh()
		finder.changed.connect(_rebuild_list) if not finder.changed.is_connected(_rebuild_list) else null
	_signature = ""
	_rebuild_list()
	view.focus_on_me()
	visibility_changed_by_user.emit(true)

func close() -> void:
	visible = false
	visibility_changed_by_user.emit(false)

func toggle() -> void:
	if visible:
		close()
	else:
		open()

func ready_texture() -> Texture2D:
	return _texture

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("open_map"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		# Keep walking keys from leaking into the game while the map is up.
		get_viewport().set_input_as_handled()

func _rebuild_list() -> void:
	if not visible or not finder:
		return
	var signature := JSON.stringify([finder.goals.map(func(g): return [g.id, g.where]), finder.places.map(func(p): return [p.id, p.where]), finder.followed.get("id", ""), finder.chosen])
	if signature == _signature:
		return
	_signature = signature
	for child in list.get_children():
		child.queue_free()
	if not finder.followed.is_empty():
		list.add_child(_text("Following", 20, Color("#96641a"), false, true))
		list.add_child(_row(finder.followed, true))
	var waiting: Array = finder.goals.filter(func(g): return g.id != finder.followed.get("id", ""))
	if not waiting.is_empty():
		list.add_child(_text("Waiting for you", 20, Color("#96641a"), false, true))
		for goal: Dictionary in waiting:
			list.add_child(_row(goal, false))
	list.add_child(_text("Places", 20, Color("#96641a"), false, true))
	for place: Dictionary in finder.places:
		if place.id != finder.followed.get("id", ""):
			list.add_child(_row(place, false))
	list.add_child(_text("Key", 20, Color("#96641a"), false, true))
	list.add_child(_text("Gold !  someone has something for you\nGold ring  what you're following\nArrows  you and the family\nRed x  danger", 17, INK))

func _row(entry: Dictionary, followed: bool) -> Control:
	var button := Button.new()
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", FACE)
	button.add_theme_font_size_override("font_size", 19)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, INK)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(.95, .8, .47, .55) if followed else Color(0, 0, 0, 0)
	bg.border_color = Color("#c4881e") if followed else Color(0, 0, 0, 0)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(8)
	bg.content_margin_left = 8
	bg.content_margin_top = 4
	bg.content_margin_bottom = 4
	var hover := bg.duplicate()
	hover.bg_color = Color(.95, .8, .47, .35)
	button.add_theme_stylebox_override("normal", bg)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", bg)
	var where := str(entry.get("where", ""))
	if entry.has("at") and finder:
		where += "  ·  " + Way.direction_words(finder.me_at, entry.at)
	var mark := "! " if entry.get("kind", "") == "quest" else "· "
	button.text = "%s%s\n    %s" % [mark, entry.title, where]
	button.pressed.connect(func():
		if entry.has("at"):
			finder.follow(entry.id)
			view.look_at_point(entry.at)
		_signature = ""
		_rebuild_list())
	button.disabled = not entry.has("at") and not followed
	return button

class MapView extends Control:
	var owner_map
	var zoom := 1.0
	var center := Vector2.ZERO
	var _drag_from := Vector2.ZERO
	var _dragging := false
	var _moved := 0.0

	func scale_px() -> float:
		return size.x / (2.0 * HALF) * zoom

	func to_screen(p: Vector2) -> Vector2:
		return size * .5 + (p - center) * scale_px()

	func to_world(s: Vector2) -> Vector2:
		return center + (s - size * .5) / scale_px()

	func focus_on_me() -> void:
		zoom = 1.0
		center = Vector2.ZERO

	func look_at_point(p: Vector2) -> void:
		if zoom < 1.6:
			return
		center = p
		_clamp()

	func _clamp() -> void:
		var room := HALF - HALF / zoom
		center = center.clamp(Vector2(-room, -room), Vector2(room, room))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
				var before := to_world(event.position)
				zoom = clampf(zoom * (1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8), 1.0, MAX_ZOOM)
				center += before - to_world(event.position)
				_clamp()
				accept_event()
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					_dragging = true
					_moved = 0.0
					_drag_from = event.position
				else:
					_dragging = false
					if _moved < 6.0:
						_click(event.position)
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			_moved += event.relative.length()
			center -= event.relative / scale_px()
			_clamp()
			accept_event()

	func _click(at: Vector2) -> void:
		var finder = owner_map.finder
		if not finder:
			return
		var best := 22.0
		var pick := ""
		for entry: Dictionary in finder.goals + finder.places:
			if entry.has("at"):
				var d := to_screen(entry.at).distance_to(at)
				if d < best:
					best = d
					pick = entry.id
		if pick != "":
			finder.follow(pick)
			owner_map._signature = ""
			owner_map._rebuild_list()

	func _draw() -> void:
		var paper := owner_map.ready_texture() as Texture2D
		var full := Rect2(to_screen(Vector2(-HALF, -HALF)), Vector2.ONE * 2.0 * HALF * scale_px())
		if paper:
			draw_texture_rect(paper, full, false)
		else:
			draw_rect(Rect2(Vector2.ZERO, size), PAPER)
			draw_string(FACE, size * .5 - Vector2(120, 0), "Drawing the map...", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, INK)
		var s := scale_px()
		var k := clampf(sqrt(zoom), 1.0, 2.0)   # icons grow a little as you zoom in
		if owner_map.sectors_box.button_pressed:
			_draw_sectors()
		_draw_village(s)
		# Village green.
		draw_arc(to_screen(Vector2.ZERO), 64.0 * s, 0, TAU, 64, Color(INK, .35), 1.5)
		# Whisperwood trail, dashed.
		var trail := Areas.trail()
		var points := PackedVector2Array([to_screen(Vector2(0, 8)), to_screen(Vector2(-4, 40))])
		for p in trail:
			points.append(to_screen(p))
		_dashed(points, 8.0, 6.0, Color(INK, .9), 2.5)
		# Footpaths to the landmarks (land.json), dashed lighter than the trail.
		for seg: Vector4 in Ground.lane_segments():
			_dashed(PackedVector2Array([to_screen(Vector2(seg.x, seg.y)), to_screen(Vector2(seg.z, seg.w))]), 5.0, 4.0, Color("#8a5a2a", .85), 2.0)
		for zone: Dictionary in owner_map.land.get("zones", []):
			if zone.kind == "pond":
				_label(str(zone.name), to_screen(Vector2(zone.circle[0], zone.circle[1] + zone.circle[2] + 7.0)), int(13 * k), Color("#284a60"))
		# Lantern road east of the Hearth.
		var road := PackedVector2Array([to_screen(Vector2.ZERO)])
		for marker: Array in NetTransport.evening.road():
			road.append(to_screen(Vector2(marker[0], marker[1])))
		if road.size() > 1:
			draw_polyline(road, Color(INK, .75), 2.5, true)
		for row: Dictionary in owner_map.labels:
			var tint := Color(str(row.get("color", "#4a321e")))
			_label(str(row.text), to_screen(Vector2(row.at[0], row.at[1])), int(float(row.get("size", 20)) * .72 * clampf(zoom, 1.0, 1.6) * size.x / 1000.0 + 6.0), Color(tint, .85))
		for mark: Dictionary in owner_map.landmarks:
			var spot := to_screen(Vector2(mark.at[0], mark.at[1]))
			_landmark(str(mark.id), spot, k)
			_label(str(mark.name), spot + Vector2(0, -24) * k, int(15 * k), Color("#82281a"))
		var finder = owner_map.finder
		if not finder or not finder.active:
			return
		_draw_danger(k)
		_draw_homes(k)
		for place: Dictionary in finder.places:
			_icon(place.kind, to_screen(place.at), k)
		if finder.spots.has("bramble"):
			_person(to_screen(finder.spots.bramble), k, "Old Bramble")
		if finder.spots.has("mayor"):
			_person(to_screen(finder.spots.mayor), k, "the Mayor")
		for who: String in finder.givers:
			if finder.spots.has(who):
				_bang(to_screen(finder.spots[who]) + Vector2(10, -20) * k, k)
		for goal: Dictionary in finder.goals:
			if goal.has("at") and str(goal.get("giver", "")) == "":
				_bang(to_screen(goal.at) + Vector2(10, -20) * k, k * .8)
		if not finder.followed.is_empty():
			var at := to_screen(finder.followed.at)
			var pulse := 1.0 + .12 * sin(Time.get_ticks_msec() * .005)
			draw_arc(at, 20.0 * k * pulse, 0, TAU, 40, Color(GOLD, .95), 4.0)
			draw_arc(at, 28.0 * k * pulse, 0, TAU, 40, Color(GOLD, .45), 3.0)
			for body: Dictionary in finder.family:
				if body.me:
					_dashed(PackedVector2Array([to_screen(body.at), at]), 4.0, 7.0, Color(GOLD, .8), 2.0)
		for body: Dictionary in finder.family:
			_arrow(to_screen(body.at), body.facing, body.color, body.name, k * (1.25 if body.me else 1.0))
		_compass_rose(Vector2(size.x - 70, size.y - 80))
		_scale_bar(Vector2(30, size.y - 34))

	func _draw_sectors() -> void:
		var registry = NetTransport.registry
		if not registry:
			return
		var cell := float(Registry.CELL_METRES)
		var s := scale_px()
		for key: Vector2i in registry._cells:
			var sector: Dictionary = registry._cells[key]
			var corner := to_screen(Vector2(key) * cell - Vector2.ONE * cell * .5)
			draw_rect(Rect2(corner, Vector2.ONE * cell * s), Color(INK, .18), false, 1.0)
			if zoom >= 2.0:
				draw_string(FACE, corner + Vector2(4, 16), "%d %s" % [sector.number, sector.name], HORIZONTAL_ALIGNMENT_LEFT, cell * s - 6, 12, Color(INK, .7))
			elif zoom >= 1.3:
				draw_string(FACE, corner + Vector2(3, 14), str(sector.number), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(INK, .6))

	func _draw_danger(k: float) -> void:
		if not NetTransport.registry:
			return
		for zone: Dictionary in NetTransport.registry.critter_zones:
			if str(zone.get("area", "")) != "":
				var at := to_screen(Vector2(zone.center[0], zone.center[1]))
				var r := 6.0 * k
				draw_line(at - Vector2(r, r), at + Vector2(r, r), Color("#aa3228"), 3.0)
				draw_line(at - Vector2(r, -r), at + Vector2(r, -r), Color("#aa3228"), 3.0)

	## Where the village will grow (Nick, 12-13): a warm wash, a dashed edge and
	## every planned homestead lot, claimed or not.
	func _draw_village(s: float) -> void:
		var town: Dictionary = owner_map.land.get("village", {})
		if town.is_empty():
			return
		var middle := to_screen(Vector2(town.center[0], town.center[1]))
		var reach := float(town.radius) * s
		draw_circle(middle, reach, Color("#d9a75a", .16))
		var ring := PackedVector2Array()
		for i in 97:
			ring.append(middle + Vector2.RIGHT.rotated(TAU * i / 96.0) * reach)
		_dashed(ring, 10.0, 7.0, Color("#8a5a2a", .8), 2.0)
		for lot_ring: Dictionary in Way.Morning.catalog.bounds:
			for i in int(lot_ring.count):
				var center := (Vector2.RIGHT.rotated(TAU * i / float(lot_ring.count)) * float(lot_ring.radius)).round()
				var half := Vector2.ONE * float(lot_ring.side) * .5
				var corners := PackedVector2Array([center - half, center + Vector2(half.x, -half.y), center + half, center + Vector2(-half.x, half.y), center - half])
				for j in corners.size():
					corners[j] = to_screen(corners[j])
				_dashed(corners, 3.0, 4.0, Color(INK, .35), 1.0)
		var title_size := int(clampf(22.0 * sqrt(zoom), 18.0, 34.0) * size.x / 1000.0 + 4.0)
		_label(str(town.name), to_screen(Vector2(town.center[0], town.center[1] - 82.0)), title_size, Color("#6e3c18"))
		_label(str(town.note), to_screen(Vector2(town.center[0], town.center[1] - 82.0)) + Vector2(0, title_size * .95), int(title_size * .6), Color("#6e3c18", .9))

	func _draw_homes(k: float) -> void:
		var claims: Dictionary = NetTransport.evening.data.get("town", {}).get("claims", {})
		for owner_id: String in claims:
			var claim: Dictionary = claims[owner_id]
			var area: Rect2 = Way.Morning.rect(claim.rect)
			draw_rect(Rect2(to_screen(area.position), area.size * scale_px()), Color(INK, .5), false, 1.5)
			var c := to_screen(area.get_center())
			draw_rect(Rect2(c - Vector2(8, 3) * k, Vector2(16, 11) * k), Color("#cda069"))
			draw_rect(Rect2(c - Vector2(8, 3) * k, Vector2(16, 11) * k), INK, false, 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -2) * k, c + Vector2(0, -11) * k, c + Vector2(11, -2) * k]), Color("#965037"))
			_label(str(claim.get("name", "")) + "'s place", c + Vector2(0, 20) * k, int(12 * k), Color(INK, .9))

	func _icon(kind: String, at: Vector2, k: float) -> void:
		match kind:
			"hearth":
				draw_circle(at, 13 * k, Color("#faecc8"))
				draw_arc(at, 13 * k, 0, TAU, 32, INK, 2.0)
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -9) * k, at + Vector2(-6, 6) * k, at + Vector2(6, 6) * k]), Color("#d66028"))
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -3) * k, at + Vector2(-3, 6) * k, at + Vector2(3, 6) * k]), Color("#fac846"))
			"board":
				draw_rect(Rect2(at + Vector2(-9, -7) * k, Vector2(18, 12) * k), Color("#c49662"))
				draw_rect(Rect2(at + Vector2(-9, -7) * k, Vector2(18, 12) * k), INK, false, 2.0)
				draw_line(at + Vector2(-6, 5) * k, at + Vector2(-6, 11) * k, INK, 2.0)
				draw_line(at + Vector2(6, 5) * k, at + Vector2(6, 11) * k, INK, 2.0)
			"gate":
				draw_line(at + Vector2(-12, 0) * k, at + Vector2(-12, -16) * k, INK, 3.0)
				draw_line(at + Vector2(12, 0) * k, at + Vector2(12, -16) * k, INK, 3.0)
				draw_line(at + Vector2(-16, -16) * k, at + Vector2(16, -16) * k, INK, 3.0)
				_label("Whisperwood gate", at + Vector2(0, 16) * k, int(13 * k), INK)
			"stone", "stone_lit":
				var stone := PackedVector2Array([at + Vector2(-6, 8) * k, at + Vector2(-4, -9) * k, at + Vector2(4, -9) * k, at + Vector2(6, 8) * k])
				draw_colored_polygon(stone, Color("#968c7d"))
				draw_polyline(stone + PackedVector2Array([stone[0]]), INK, 1.5)
				if kind == "stone_lit":
					draw_circle(at + Vector2(0, -12) * k, 4.5 * k, Color("#78f0c8"))
			"home":
				pass  # drawn with the claims

	func _landmark(id: String, at: Vector2, k: float) -> void:
		var stone := Color("#a89a86")
		var wood := Color("#8d6a45")
		match id:
			"old-watchtower":
				var tower := PackedVector2Array([at + Vector2(-6, 10) * k, at + Vector2(-4, -12) * k, at + Vector2(4, -12) * k, at + Vector2(6, 10) * k])
				draw_colored_polygon(tower, stone)
				draw_polyline(tower + PackedVector2Array([tower[0]]), INK, 1.5)
				draw_line(at + Vector2(-7, -12) * k, at + Vector2(7, -12) * k, INK, 2.5)
				draw_line(at + Vector2(-2, -7) * k, at + Vector2(-2, -3) * k, INK, 2.0)
			"old-mill":
				draw_rect(Rect2(at + Vector2(-9, -4) * k, Vector2(14, 13) * k), wood)
				draw_rect(Rect2(at + Vector2(-9, -4) * k, Vector2(14, 13) * k), INK, false, 1.5)
				draw_colored_polygon(PackedVector2Array([at + Vector2(-11, -4) * k, at + Vector2(-2, -12) * k, at + Vector2(7, -4) * k]), Color("#5d5248"))
				draw_arc(at + Vector2(7, 5) * k, 6 * k, 0, TAU, 20, INK, 2.0)
				draw_line(at + Vector2(1, 5) * k, at + Vector2(13, 5) * k, INK, 1.2)
				draw_line(at + Vector2(7, -1) * k, at + Vector2(7, 11) * k, INK, 1.2)
			"old-well":
				draw_circle(at + Vector2(0, 4) * k, 7 * k, stone)
				draw_arc(at + Vector2(0, 4) * k, 7 * k, 0, TAU, 24, INK, 1.5)
				draw_circle(at + Vector2(0, 4) * k, 3.5 * k, Color("#3c5a6e"))
				draw_line(at + Vector2(-6, 2) * k, at + Vector2(-6, -9) * k, INK, 2.0)
				draw_line(at + Vector2(6, 2) * k, at + Vector2(6, -9) * k, INK, 2.0)
				draw_colored_polygon(PackedVector2Array([at + Vector2(-9, -8) * k, at + Vector2(0, -14) * k, at + Vector2(9, -8) * k]), Color("#5d5248"))
			"giant-oak":
				draw_rect(Rect2(at + Vector2(-2.5, -2) * k, Vector2(5, 12) * k), Color("#5a4330"))
				for blob: Vector3 in [Vector3(0, -9, 9), Vector3(-7, -4, 6.5), Vector3(7, -4, 6.5)]:
					draw_circle(at + Vector2(blob.x, blob.y) * k, blob.z * k, Color("#4f7a44"))
					draw_arc(at + Vector2(blob.x, blob.y) * k, blob.z * k, 0, TAU, 20, Color(INK, .8), 1.2)

	func _person(at: Vector2, k: float, who: String) -> void:
		draw_circle(at, 6 * k, Color("#966e46"))
		draw_arc(at, 6 * k, 0, TAU, 20, INK, 2.0)
		if zoom >= 1.8:
			_label(who, at + Vector2(0, 16) * k, int(12 * k), INK)

	func _bang(at: Vector2, k: float) -> void:
		draw_circle(at, 11 * k, GOLD)
		draw_arc(at, 11 * k, 0, TAU, 24, INK, 2.0)
		draw_string(BOLD, at + Vector2(-3, 7) * k, "!", HORIZONTAL_ALIGNMENT_LEFT, -1, int(19 * k), INK)

	func _arrow(at: Vector2, facing: float, color: Color, who: String, k: float) -> void:
		var shape := PackedVector2Array([Vector2(0, -13), Vector2(8, 9), Vector2(0, 4), Vector2(-8, 9)])
		var turned := PackedVector2Array()
		for p in shape:
			turned.append(at + p.rotated(facing) * k)
		draw_colored_polygon(turned, color)
		draw_polyline(turned + PackedVector2Array([turned[0]]), Color("#28190f"), 1.5)
		var font_size := int(15 * k)
		draw_string_outline(BOLD, at + Vector2(12, 14) * k, who, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color("#f5e8c8"))
		draw_string(BOLD, at + Vector2(12, 14) * k, who, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color.darkened(.3))

	func _label(words: String, at: Vector2, font_size: int, color: Color) -> void:
		# Bold letters on a paper-colored halo stay readable over hills and icons.
		var width := BOLD.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var spot := at - Vector2(width * .5, -font_size * .3)
		draw_string_outline(BOLD, spot, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(PAPER, .85))
		draw_string(BOLD, spot, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

	func _dashed(points: PackedVector2Array, dash: float, gap: float, color: Color, width: float) -> void:
		var on := true
		var left := dash
		for i in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			var length := a.distance_to(b)
			var t := 0.0
			while t < length:
				var step := minf(left, length - t)
				if on:
					draw_line(a.lerp(b, t / length), a.lerp(b, (t + step) / length), color, width)
				t += step
				left -= step
				if left <= 0.0:
					on = not on
					left = dash if on else gap

	func _compass_rose(at: Vector2) -> void:
		for i in 4:
			var angle := i * PI * .5
			var length := 40.0 if i == 0 else 28.0
			var tip := at + Vector2(0, -length).rotated(angle)
			var side := Vector2(7, 0).rotated(angle)
			draw_colored_polygon(PackedVector2Array([tip, at + side, at, at - side]), Color(INK, .85))
			_label("NESW"[i], at + Vector2(0, -length - 14).rotated(angle), 18, INK)
		draw_arc(at, 17, 0, TAU, 24, Color(INK, .85), 2.0)

	func _scale_bar(at: Vector2) -> void:
		var metres := 100.0 if zoom < 2.5 else 25.0
		var length := metres * scale_px()
		draw_line(at, at + Vector2(length, 0), INK, 3.0)
		for t in [0.0, .5, 1.0]:
			draw_line(at + Vector2(length * t, -5), at + Vector2(length * t, 5), INK, 2.0)
		_label("%d m" % int(metres), at + Vector2(length * .5, -16), 15, INK)
