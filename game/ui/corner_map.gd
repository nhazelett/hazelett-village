extends Control
## Round parchment map in the bottom-right corner. It turns with the camera so
## "up" is always the way you look, like a hand-held map. Shows the family, quest
## pins and what you're following. N hides or shows it (saved per device).
const Way = preload("res://ui/wayfinding.gd")
const Paper = preload("res://ui/map_paper.gd")
const Ground = preload("res://world/ground.gd")
const BOLD = preload("res://ui/fonts/AlegreyaSans-Bold.ttf")
const INK := Color("#4a321e")
const GOLD := Color("#e8a828")
const RADIUS := 112.0
const METRES := 70.0     # world metres from centre to rim
const PREF_SECTION := "map"

var finder
var hud: Control
var source                  # ui/valley_map.gd: owns the painted parchment
var blocked := Callable()   # returns true while another panel needs the corner
var shown := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	size = Vector2.ONE * (RADIUS * 2.0 + 30.0)
	shown = bool(Preferences.config.get_value(PREF_SECTION, "corner_map", true))

func toggle() -> void:
	shown = not shown
	Preferences.config.set_value(PREF_SECTION, "corner_map", shown)
	Preferences.save()

func _process(_delta: float) -> void:
	var talking: bool = finder != null and is_instance_valid(finder.evening_view) and finder.evening_view.talk.active
	var busy: bool = blocked.is_valid() and blocked.call()
	visible = shown and finder != null and finder.active and hud != null and hud.visible and not talking and not busy \
		and get_viewport().get_camera_3d() != null and source != null and source.ready_texture() != null
	if visible:
		var screen := get_viewport().get_visible_rect().size
		position = screen - size - Vector2(14, 14)
		queue_redraw()

func _facing() -> float:
	var camera := get_viewport().get_camera_3d()
	var forward := -camera.global_transform.basis.z
	return deg_to_rad(Way.bearing(Vector2.ZERO, Vector2(forward.x, forward.z)))

## World (x, z) to a point on this control, map turned so the camera looks up.
func _spot(p: Vector2, me: Vector2, turn: float) -> Vector2:
	return size * .5 + ((p - me) * (RADIUS / METRES)).rotated(-turn)

func _draw() -> void:
	if not visible:
		return
	var c := size * .5
	var me: Vector2 = finder.me_at
	var turn := _facing()
	var paper: Texture2D = source.ready_texture()
	var mpp := Paper.metres_per_pixel()
	var ring := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 64:
		var a := TAU * i / 64.0
		var screen_offset := Vector2(cos(a), sin(a)) * RADIUS
		ring.append(c + screen_offset)
		# Which world point lands here once the map is turned.
		var world := me + screen_offset.rotated(turn) * (METRES / RADIUS)
		uvs.append(Paper.to_pixel(world) / float(Paper.SIZE))
	draw_polygon(ring, PackedColorArray([Color.WHITE]), uvs, paper)
	# Whisperwood trail through the window.
	var trail := Way.Areas.trail()
	var last := Vector2.INF
	var points := [Vector2(0, 8), Vector2(-4, 40)]
	for p in trail:
		points.append(p)
	for p: Vector2 in points:
		var s := _spot(p, me, turn)
		if last != Vector2.INF and (s.distance_to(c) < RADIUS or last.distance_to(c) < RADIUS):
			draw_line(_clip(last, c), _clip(s, c), Color(INK, .8), 2.0)
		last = s
	# Footpaths (land.json), lighter than the trail.
	for seg: Vector4 in Ground.lane_segments():
		var a := _spot(Vector2(seg.x, seg.y), me, turn)
		var b := _spot(Vector2(seg.z, seg.w), me, turn)
		if a.distance_to(c) < RADIUS or b.distance_to(c) < RADIUS:
			draw_line(_clip(a, c), _clip(b, c), Color("#8a5a2a", .75), 1.5)
	# Places and pins.
	for place: Dictionary in finder.places:
		if place.kind == "hearth":
			_pin(_spot(place.at, me, turn), c, Color("#faecc8"), "")
		elif place.kind in ["stone", "stone_lit", "gate"]:
			_pin(_spot(place.at, me, turn), c, Color("#78f0c8") if place.kind == "stone_lit" else Color("#968c7d"), "")
	for who: String in finder.givers:
		if finder.spots.has(who):
			_pin(_spot(finder.spots[who], me, turn), c, GOLD, "!")
	if not finder.followed.is_empty():
		var at := _spot(finder.followed.at, me, turn)
		if at.distance_to(c) <= RADIUS - 10.0:
			draw_arc(at, 12, 0, TAU, 28, GOLD, 3.5)
		else:
			# Off the edge: a gold wedge on the rim points the way.
			var dir := (at - c).normalized()
			var tip := c + dir * (RADIUS - 2.0)
			var side := dir.orthogonal() * 9.0
			draw_colored_polygon(PackedVector2Array([tip, tip - dir * 16.0 + side, tip - dir * 16.0 - side]), GOLD)
			draw_polyline(PackedVector2Array([tip, tip - dir * 16.0 + side, tip - dir * 16.0 - side, tip]), INK, 1.5)
	for body: Dictionary in finder.family:
		if body.me:
			continue
		var s := _spot(body.at, me, turn)
		if s.distance_to(c) < RADIUS - 6.0:
			draw_circle(s, 6, body.color)
			draw_arc(s, 6, 0, TAU, 16, INK, 1.5)
	# You, always in the middle, always pointing up the screen.
	var arrow := PackedVector2Array([c + Vector2(0, -11), c + Vector2(7, 8), c + Vector2(0, 4), c + Vector2(-7, 8)])
	var mine := Color("#2a5aaa")
	for body: Dictionary in finder.family:
		if body.me:
			mine = body.color
	draw_colored_polygon(arrow, mine)
	draw_polyline(arrow + PackedVector2Array([arrow[0]]), Color("#28190f"), 1.5)
	draw_arc(c, RADIUS, 0, TAU, 72, Color("#78583a"), 6.0)
	draw_arc(c, RADIUS + 3.0, 0, TAU, 72, Color("#3c2818"), 1.5)
	# North marker riding the rim.
	var north := c + Vector2(0, -RADIUS).rotated(-turn)
	draw_circle(north, 11, Color("#ecdcb8"))
	draw_arc(north, 11, 0, TAU, 20, INK, 1.5)
	var box := BOLD.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	draw_string(BOLD, north + Vector2(-box.x * .5, 5.5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)

func _clip(p: Vector2, c: Vector2) -> Vector2:
	var d := p - c
	return c + d.limit_length(RADIUS - 4.0)

func _pin(at: Vector2, c: Vector2, color: Color, mark: String) -> void:
	if at.distance_to(c) > RADIUS - 8.0:
		return
	draw_circle(at, 7 if mark == "" else 9, color)
	draw_arc(at, 7 if mark == "" else 9, 0, TAU, 18, INK, 1.5)
	if mark != "":
		draw_string(BOLD, at + Vector2(-2.5, 5.5), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
