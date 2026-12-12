extends Control
## Combo Studio timeline (Nick, 2026-12-12): one bar for the whole combo.
## Gold diamonds = hits (drag them to re-time the swing), small ticks = steps
## that don't hit. Under the bar: blue = wind-up, red = locked follow-through,
## green = dodge/block can cancel, grey = recovery. Drag the green edge to move
## the cancel point, the bar's end to change the recovery.

signal beat_moved(index: int, at: float)
signal cancel_moved(after: float)
signal recover_moved(recover: float)
signal beat_picked(index: int)

const Style = preload("res://ui/village_theme.gd")
const PAD := 10.0
const BAR_Y := 18.0
const BAR_H := 22.0
const BAND_H := 8.0
const GRAB := 9.0 # px

const WINDUP := Color("#5d86b8")
const LOCKED := Color("#b8574e")
const CANCEL := Color("#5fae6b")
const RECOVER := Color("#6b6f6a")
const OURS := Color("#e3b65b")

var combo: Dictionary = {}
var selected := 0
var playhead := -1.0
var _drag := "" # "beat", "cancel", "recover"
var _drag_index := -1


func _ready() -> void:
	custom_minimum_size = Vector2(0, 92)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Drag a gold hit to re-time it. Drag the green edge to set when dodge or block can cut the swing short. Drag the end of the bar for recovery."


func show_combo(item: Dictionary, chosen: int) -> void:
	combo = item
	selected = chosen
	custom_minimum_size.y = BAR_Y + BAR_H + BAND_H + 18.0
	queue_redraw()


func set_playhead(t: float) -> void:
	playhead = t
	queue_redraw()


## Seconds shown across the bar: the whole combo plus a little room to drag.
func span() -> float:
	return maxf(length() + 0.25, 1.0)


func length() -> float:
	var beats: Array = combo.get("beats", [])
	if beats.is_empty():
		return 0.5
	return float(beats[-1].at) + float(combo.get("recover", 0.45))


static func last_hit(item: Dictionary) -> float:
	var at := 0.0
	for b: Dictionary in item.get("beats", []):
		if bool(b.get("hit", false)):
			at = float(b.at)
	return at


## Seconds after the combo starts when dodge or block may cut it short.
## Default: just after the last hit lands.
static func cancel_point(item: Dictionary) -> float:
	if item.has("cancel_after"):
		return float(item.cancel_after)
	return last_hit(item) + 0.05


func _x(t: float) -> float:
	return PAD + (size.x - PAD * 2.0) * clampf(t / span(), 0.0, 1.0)


func _t(x: float) -> float:
	return clampf((x - PAD) / maxf(size.x - PAD * 2.0, 1.0), 0.0, 1.0) * span()


func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(PAD, BAR_Y, size.x - PAD * 2.0, BAR_H), Color("#131c18"))
	# Second marks.
	for tenth in int(span() * 10.0) + 1:
		var x := _x(tenth * 0.1)
		draw_line(Vector2(x, BAR_Y - 4), Vector2(x, BAR_Y), Style.MUTED, 1.0)
		if tenth % 5 == 0:
			draw_string(font, Vector2(x + 2, BAR_Y - 5), "%.1f" % (tenth * 0.1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Style.MUTED)
	var beats: Array = combo.get("beats", [])
	if beats.is_empty():
		return
	# Bands under the bar: wind-up, locked follow-through, cancel window, recovery.
	var first := float(beats[0].at)
	var cut := cancel_point(combo)
	var end := length()
	var band_y := BAR_Y + BAR_H + 2.0
	draw_rect(Rect2(_x(0.0), band_y, _x(first) - _x(0.0), BAND_H), WINDUP)
	draw_rect(Rect2(_x(first), band_y, _x(cut) - _x(first), BAND_H), LOCKED)
	draw_rect(Rect2(_x(cut), band_y, _x(end) - _x(cut), BAND_H), CANCEL)
	draw_rect(Rect2(_x(float(beats[-1].at)), band_y + BAND_H, _x(end) - _x(float(beats[-1].at)), 3.0), RECOVER)
	draw_line(Vector2(_x(cut), BAR_Y), Vector2(_x(cut), band_y + BAND_H), CANCEL, 2.0)
	draw_line(Vector2(_x(end), BAR_Y), Vector2(_x(end), BAR_Y + BAR_H), Style.CREAM, 2.0)
	# Beats.
	var previous_hit := -1.0
	for i in beats.size():
		var b: Dictionary = beats[i]
		var x := _x(float(b.at))
		var mid := BAR_Y + BAR_H * 0.5
		if bool(b.get("hit", false)):
			var r := 8.0 if i == selected else 6.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, mid - r), Vector2(x + r, mid), Vector2(x, mid + r), Vector2(x - r, mid)]), Style.GOLD if i == selected else OURS)
			if previous_hit >= 0.0:
				var gap := float(b.at) - previous_hit
				draw_string(font, Vector2((_x(previous_hit) + x) * 0.5 - 12, BAR_Y + BAR_H - 2), "%.2f" % gap, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Style.CREAM)
			previous_hit = float(b.at)
		else:
			draw_line(Vector2(x, mid - 6), Vector2(x, mid + 6), Style.CREAM if i == selected else Style.MUTED, 2.0)
	if playhead >= 0.0:
		draw_line(Vector2(_x(playhead), 4), Vector2(_x(playhead), size.y - 2), Color.WHITE, 1.5)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_start_drag(event.position)
		else:
			_drag = ""
		accept_event()
	elif event is InputEventMouseMotion and _drag != "":
		_move_drag(event.position.x)
		accept_event()


func _start_drag(at: Vector2) -> void:
	var beats: Array = combo.get("beats", [])
	if beats.is_empty():
		return
	var best := GRAB
	_drag = ""
	for i in beats.size():
		var d := absf(_x(float(beats[i].at)) - at.x)
		if d < best:
			best = d
			_drag = "beat"
			_drag_index = i
	if absf(_x(cancel_point(combo)) - at.x) < best and at.y > BAR_Y + BAR_H * 0.5:
		best = absf(_x(cancel_point(combo)) - at.x)
		_drag = "cancel"
	if absf(_x(length()) - at.x) < best:
		_drag = "recover"
	if _drag == "beat":
		selected = _drag_index
		beat_picked.emit(_drag_index)
	queue_redraw()


func _move_drag(x: float) -> void:
	var t := snappedf(_t(x), 0.01)
	var beats: Array = combo.get("beats", [])
	match _drag:
		"beat":
			beat_moved.emit(_drag_index, maxf(t, 0.02))
		"cancel":
			var first := float(beats[0].at)
			cancel_moved.emit(clampf(t, first, length()))
		"recover":
			recover_moved.emit(clampf(t - float(beats[-1].at), 0.05, 2.0))
	queue_redraw()
