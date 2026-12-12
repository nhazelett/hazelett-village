extends CanvasLayer
## Story scenes shot like a show (Nick, 2026-12-11): every new line cuts to a
## closeup of whoever is talking, black letterbox bars frame the picture and
## the words sit in a subtitle card at the bottom. Space (or Enter / a click)
## moves to the next line. All of this is local presentation: the host clock
## still decides what happens in the world.

const Speech = preload("res://characters/speech.gd")
const Framing = preload("res://world/evening/scene_framing.gd")
const NAMES := {"bramble":"Old Bramble","clem":"Clem Dooley","mayor":"Mayor Barnaby Hale"}
const BAR := 0.095 # each letterbox bar, as a share of the screen height
const PUSH := 2.2 # degrees the lens slowly closes in during one line
## How high a face is above the feet, standing and seated.
const FACE := {"stand":1.56,"seat":1.14,"mayor":1.62}

var on := false
var top := ColorRect.new()
var bottom := ColorRect.new()
var card := PanelContainer.new()
var speaker := Label.new()
var words := RichTextLabel.new()
var hint := Label.new()
var skip_hint := ""
var shot := {} # the current shot: eye, aim, fov
var shot_kind := ""
var _line_age := 0.0
var _line_length := 1.0
var _bars := 0.0

func _init() -> void:
	layer = 6
	for bar: ColorRect in [top,bottom]:
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.custom_minimum_size = Vector2(820,0)
	card.offset_left = -410
	card.offset_right = 410
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1d1a15e6")
	style.border_color = Color("#bba06d")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel",style)
	var v := VBoxContainer.new()
	card.add_child(v)
	v.add_child(speaker)
	speaker.modulate = Color("#f0cf91")
	speaker.add_theme_font_size_override("font_size",21)
	v.add_child(words)
	words.fit_content = true
	words.scroll_active = false
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_font_size_override("normal_font_size",25)
	words.add_theme_font_size_override("italics_font_size",23)
	words.modulate = Color("#fff5df")
	v.add_child(hint)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.modulate = Color("#c5b890")
	hint.add_theme_font_size_override("font_size",16)
	card.hide()
	_place_bars()

## Letterbox in or out. Scenes call this every frame.
func scene(active: bool, skippable := false) -> void:
	skip_hint = "X  ·  Skip scene" if skippable else ""
	if active == on:
		_refresh_hint()
		return
	on = active
	shot = {}
	shot_kind = ""
	if not on:
		card.hide()
	_refresh_hint()

## A new line of the scene. `who` "" (or "hint") is the narrator: no name.
func line(who: String, text: String, mood := "", gesture := "", addressee := "", shade := "", seconds := 3.0) -> void:
	var narrator := who in ["","hint"]
	speaker.text = "" if narrator else NAMES.get(who,who.capitalize())
	speaker.visible = not narrator
	words.clear()
	if narrator:
		words.push_italics()
		words.add_text(text)
		words.pop()
	else:
		var index := text.find(addressee) if not addressee.is_empty() and Color.html_is_valid(shade) else -1
		if index >= 0:
			words.add_text(text.left(index))
			words.push_color(Color.html(shade).lightened(.25))
			words.add_text(addressee)
			words.pop()
			words.add_text(text.substr(index+addressee.length()))
		else:
			words.add_text(text)
		Speech.say(get_tree() if is_inside_tree() else null, who, text, mood, gesture)
	_line_age = 0.0
	_line_length = maxf(1.0,seconds)
	shot = {}
	card.show()
	_refresh_hint()

## The wide scene framing is on screen (moving people, pointing, narrator).
func wide() -> void:
	shot = {}
	shot_kind = "wide"

func hide_words() -> void:
	card.hide()

func _refresh_hint() -> void:
	hint.text = "Space  ·  Next" + ("     " + skip_hint if skip_hint != "" else "")

func _place_bars() -> void:
	var height := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	var h := roundf(height*BAR*_bars)
	top.offset_top = 0
	top.offset_bottom = h
	bottom.offset_top = -h
	bottom.offset_bottom = 0
	card.offset_bottom = -maxf(18.0,h+10.0)
	top.visible = h > 0.5
	bottom.visible = h > 0.5

func _process(delta: float) -> void:
	_bars = move_toward(_bars,1.0 if on else 0.0,delta/.35)
	_place_bars()
	_line_age += delta

# --- Shots ---------------------------------------------------------------

## A closeup of a face, from in front and a little to one side, the way a show
## frames someone talking to another person standing at `toward`.
static func closeup(face: Vector3, toward: Vector3, side := 1.0) -> Dictionary:
	var look := _flat(toward-face)
	var right := look.cross(Vector3.UP).normalized()
	var eye := face + look*2.05 + right*side*.70 - Vector3.UP*.05
	# Chest-up, face on the upper third, a little look-room on their side.
	return {"eye":eye,"aim":face-Vector3.UP*.19+right*side*.08,"fov":32.0,"kind":"closeup"}

## Over the listener's shoulder onto the speaker's face.
static func over_shoulder(face: Vector3, listener_head: Vector3, side := 1.0) -> Dictionary:
	var look := _flat(face-listener_head)
	var right := look.cross(Vector3.UP).normalized()
	var eye := listener_head - look*1.25 + right*side*.62 + Vector3.UP*.18
	return {"eye":eye,"aim":face-Vector3.UP*.15,"fov":34.0,"kind":"over_shoulder"}

## Both people in frame, side on.
static func two_shot(a: Vector3, b: Vector3, side := 1.0) -> Dictionary:
	var mid := (a+b)*.5
	var across := _flat(b-a)
	var out := across.cross(Vector3.UP).normalized()*side
	var gap := Vector2(b.x-a.x,b.z-a.z).length()
	var eye := mid + out*(1.6+gap*1.05) + Vector3.UP*.18
	return {"eye":eye,"aim":mid-Vector3.UP*.12,"fov":40.0,"kind":"two_shot"}

## Where someone's face really is: their skeleton's Head bone (a little above
## it, between the eyes), or `height` above their feet if there is none.
static func face_of(body: Node3D, height := 1.56) -> Vector3:
	for sk: Skeleton3D in body.find_children("*","Skeleton3D",true,false):
		var head := sk.find_bone("Head")
		if head >= 0:
			return sk.global_transform*sk.get_bone_global_pose(head).origin+Vector3.UP*.09
	return body.global_position+Vector3.UP*height

static func _flat(v: Vector3) -> Vector3:
	v.y = 0
	return v.normalized() if v.length_squared() > .0001 else Vector3.FORWARD

## Put the camera on this line's shot. Builds the shot once per line from
## `make` (a Callable returning a list of shots, best first) and holds the
## first one with a clear view, closing in slowly. If every one is blocked it
## falls back to the wide scene framing.
func film(camera: Camera3D, make: Callable, fallback_target: Vector3, fallback_offset: Vector3) -> void:
	if shot.is_empty():
		shot = {"kind":"wide"}
		for option: Dictionary in make.call():
			if _clear(camera,option):
				shot = option
				break
		shot_kind = str(shot.kind)
	if shot.is_empty() or shot_kind == "wide":
		camera.fov = 44
		Framing.frame(camera,fallback_target,fallback_offset)
		return
	var progress := clampf(_line_age/_line_length,0,1)
	camera.fov = float(shot.fov) - PUSH*progress
	camera.global_position = shot.eye
	camera.look_at(shot.aim)

## True when nothing solid sits between the lens and the face.
static func _clear(camera: Camera3D, s: Dictionary) -> bool:
	if not camera.is_inside_tree():
		return true
	var space := camera.get_world_3d().direct_space_state
	var sight := PhysicsRayQueryParameters3D.create(s.aim,s.eye,5)
	sight.hit_from_inside = true
	if not space.intersect_ray(sight).is_empty():
		return false
	var e: Vector3 = s.eye
	return e.y > Framing.Ground.height_at(e.x,e.z)+.35

