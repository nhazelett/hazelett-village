extends Control
## Parchment compass strip along the top of the screen. Shows N/E/S/W for the
## way the camera faces, a gold pin and distance for what you are following,
## the Hearth, and a dot for each family member. Reads ui/wayfinder.gd.
const Way = preload("res://ui/wayfinding.gd")
const FACE = preload("res://ui/fonts/Caveat.ttf")
const INK := Color("#4a321e")
const PAPER := Color("#ecdcb8")
const GOLD := Color("#e8a828")
const SPAN := 100.0      # degrees either side of straight ahead
const WIDTH := 640.0
const HEIGHT := 40.0

var finder
var hud: Control   # the game HUD; the strip shows only while it does

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	custom_minimum_size = Vector2(WIDTH, HEIGHT + 34)
	size = custom_minimum_size
	position = Vector2(-WIDTH * .5, 8)

func _process(_delta: float) -> void:
	var talking: bool = finder != null and is_instance_valid(finder.evening_view) and finder.evening_view.talk.active
	visible = finder != null and finder.active and hud != null and hud.visible and not talking and get_viewport().get_camera_3d() != null
	if visible:
		# The parent is a plain Node, so anchors do nothing: centre by hand.
		position = Vector2(roundf((get_viewport().get_visible_rect().size.x - WIDTH) * .5), 8)
		queue_redraw()

## Bearing the camera looks along, degrees (0 north, 90 east).
func heading() -> float:
	var camera := get_viewport().get_camera_3d()
	var forward := -camera.global_transform.basis.z
	return Way.bearing(Vector2.ZERO, Vector2(forward.x, forward.z))

func _x_for(bearing: float, facing: float) -> float:
	var delta := fposmod(bearing - facing + 540.0, 360.0) - 180.0
	return INF if absf(delta) > SPAN else WIDTH * .5 + delta * (WIDTH * .5 - 18.0) / SPAN

func _draw() -> void:
	if finder == null or get_viewport().get_camera_3d() == null:
		return
	var facing := heading()
	var bar := Rect2(Vector2.ZERO, Vector2(WIDTH, HEIGHT))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PAPER, .88)
	style.border_color = Color("#78583a")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	draw_style_box(style, bar)
	for b in range(0, 360, 15):
		var x := _x_for(b, facing)
		if x == INF:
			continue
		if b % 90 == 0:
			_centered("NESW"[b / 90], Vector2(x, HEIGHT * .5), 28, INK)
		elif b % 45 == 0:
			draw_line(Vector2(x, 12), Vector2(x, HEIGHT - 12), Color(INK, .8), 2.0)
		else:
			draw_line(Vector2(x, 16), Vector2(x, HEIGHT - 16), Color(INK, .5), 1.0)
	var me: Vector2 = finder.me_at
	# The Hearth.
	if me.length() > 12.0:
		var hx := _x_for(Way.bearing(me, Vector2.ZERO), facing)
		if hx != INF:
			var at := Vector2(hx, HEIGHT * .5)
			draw_circle(at, 10, Color("#faecc8"))
			draw_arc(at, 10, 0, TAU, 20, INK, 2.0)
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(-5, 5), at + Vector2(5, 5)]), Color("#d66028"))
	for body: Dictionary in finder.family:
		if body.me or me.distance_to(body.at) < 4.0:
			continue
		var fx := _x_for(Way.bearing(me, body.at), facing)
		if fx != INF:
			draw_circle(Vector2(fx, HEIGHT * .5), 6, body.color)
			draw_arc(Vector2(fx, HEIGHT * .5), 6, 0, TAU, 16, INK, 1.5)
	var goal: Dictionary = finder.followed
	if goal.is_empty():
		return
	var bearing := Way.bearing(me, goal.at)
	var words := "%s · %s" % [goal.title, Way.direction_words(me, goal.at)]
	var gx := _x_for(bearing, facing)
	if gx == INF:
		# Behind you: point at the nearer end of the strip.
		var delta := fposmod(bearing - facing + 540.0, 360.0) - 180.0
		gx = 14.0 if delta < 0 else WIDTH - 14.0
		words = ("< " if delta < 0 else "") + words + (" >" if delta >= 0 else "")
	var at := Vector2(gx, HEIGHT * .5)
	draw_circle(at, 12, GOLD)
	draw_arc(at, 12, 0, TAU, 24, INK, 2.0)
	_centered("!", at, 24, INK)
	draw_colored_polygon(PackedVector2Array([Vector2(gx - 7, HEIGHT), Vector2(gx + 7, HEIGHT), Vector2(gx, HEIGHT + 8)]), GOLD)
	var label_x := clampf(gx, 150.0, WIDTH - 150.0)
	var spot := Vector2(label_x, HEIGHT + 22)
	for o in [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(0, -1.5), Vector2(0, 1.5)]:
		_centered(words, spot + o, 24, Color("#3c2818"))
	_centered(words, spot, 24, Color("#fff4d6"))

func _centered(words: String, at: Vector2, font_size: int, color: Color) -> void:
	var box := FACE.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(FACE, at + Vector2(-box.x * .5, font_size * .32), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
