extends Node
## A19 (Nick): pressing E on a villager steps into a focused conversation.
## The camera eases into an over-the-shoulder two-shot, the player stands still,
## the villager turns to face them and their lines appear in a dialogue card at
## the bottom of the screen. E (or click/Space) moves to the next line; when the
## last line is read, E steps back out. Esc leaves at any time.
## All of this is local presentation: the host still decides what is said.

const Speech = preload("res://characters/speech.gd")
const NAMES := {"bramble":"Old Bramble","clem":"Clem Dooley","mayor":"Mayor Barnaby Hale"}
const EASE := 0.45 # seconds for the camera to settle into the two-shot
const WAIT := 1.6 # seconds to wait for the host's first line before giving up

var portrait := Vector3.INF
var active := false
var who := ""
var lines := []
var shown := {} # the line on screen
var camera := Camera3D.new()
var card := PanelContainer.new()
var speaker := Label.new()
var words := RichTextLabel.new()
var hint := Label.new()
var _body: Node3D
var _from: Transform3D
var _ease := 0.0
var _waited := 0.0
var _controls_before := true
var _villager_at := Vector3.ZERO
var _villager_head := 1.55
var _hidden := [] # our own name tag and HUD panels, hidden while talking

func setup(hud: CanvasLayer, parent: Node3D) -> void:
	parent.add_child(camera)
	camera.current = false
	camera.fov = 48.0
	hud.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.custom_minimum_size = Vector2(760,0)
	card.offset_left = -380
	card.offset_right = 380
	card.offset_bottom = -34
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#2a261ef2")
	style.border_color = Color("#bba06d")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 14
	style.content_margin_bottom = 14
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
	words.modulate = Color("#fff5df")
	v.add_child(hint)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.modulate = Color("#c5b890")
	hint.add_theme_font_size_override("font_size",16)
	card.hide()

## Start a conversation with a villager standing (or sitting) at `at`.
func begin(id: String, body: Node3D, at: Vector3, seated := false) -> void:
	if active:
		end()
	active = true
	who = id
	lines.clear()
	shown = {}
	_body = body
	_villager_at = at
	_villager_head = 1.15 if seated else 1.55
	_controls_before = body.controls_enabled
	body.controls_enabled = false
	var current := body.get_viewport().get_camera_3d()
	_from = current.global_transform if current else camera.global_transform
	camera.global_transform = _from
	camera.make_current()
	for tag: Node in body.find_children("*","Label3D",true,false):
		if tag.visible:
			tag.hide()
			_hidden.append(tag)
	_ease = 0.0
	_waited = 0.0
	card.hide()

## A line the host sent for this villager while we are talking with them.
func say(entry: Dictionary) -> void:
	if not active:
		return
	if shown.is_empty():
		_show(entry)
	else:
		lines.append(entry)
		_refresh_hint()

## E / Space / click. Returns true when the conversation keeps going.
func advance() -> bool:
	if not active:
		return false
	if not lines.is_empty():
		_show(lines.pop_front())
		return true
	if shown.is_empty() and _waited < WAIT:
		return true # still waiting for the first line
	end()
	return false

func end() -> void:
	portrait = Vector3.INF
	if not active:
		return
	active = false
	card.hide()
	lines.clear()
	shown = {}
	if camera.current:
		camera.clear_current()
	for node in _hidden:
		if is_instance_valid(node):
			node.show()
	_hidden.clear()
	if is_instance_valid(_body):
		_body.controls_enabled = _controls_before
		if _body.orbit:
			_body.orbit.camera.make_current()
	_body = null
	who = ""

func _show(entry: Dictionary) -> void:
	shown = entry
	speaker.text = NAMES.get(str(entry.get("speaker",who)),str(entry.get("speaker",who)))
	words.clear()
	var text := str(entry.get("text",""))
	var name := str(entry.get("addressee",""))
	var shade := str(entry.get("color",""))
	var index := text.find(name) if not name.is_empty() and Color.html_is_valid(shade) else -1
	if index >= 0:
		words.add_text(text.left(index))
		words.push_color(Color.html(shade).lightened(.25))
		words.add_text(name)
		words.pop()
		words.add_text(text.substr(index+name.length()))
	else:
		words.add_text(text)
	card.show()
	_refresh_hint()
	Speech.say(get_tree() if is_inside_tree() else null, str(entry.get("speaker",who)), text, str(entry.get("mood","")), str(entry.get("gesture","")))

func _refresh_hint() -> void:
	hint.text = "E  ·  Next" if not lines.is_empty() else "E  ·  Goodbye"

## The two-shot: just behind and beside the player's right shoulder, looking at
## the villager's face, so both of you are in frame.
static func two_shot(player: Vector3, villager: Vector3, head := 1.55) -> Transform3D:
	var face := villager + Vector3.UP*head
	var me := player + Vector3.UP*1.55
	var flat := Vector3(face.x-me.x,0,face.z-me.z)
	if flat.length_squared() < 0.01:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	var right := flat.cross(Vector3.UP).normalized()
	var eye := me - flat*1.9 + right*1.2 + Vector3.UP*0.3
	var aim := face.lerp(me, 0.22)
	return Transform3D(Basis.looking_at(aim-eye, Vector3.UP), eye)

func villager_moved(at: Vector3, seated: bool) -> void:
	_villager_at = at
	_villager_head = 1.15 if seated else 1.55

func _process(delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_body):
		end()
		return
	_waited += delta
	# The orbit camera re-shows our name tag every physics frame; in a
	# close-up it would cover the villager.
	var tag := _body.get_node_or_null("Name") as Node3D
	if tag:
		tag.visible = false
	if shown.is_empty() and _waited >= WAIT:
		end() # the host had nothing to say (for example, a cooldown)
		return
	_ease = minf(_ease + delta/EASE, 1.0)
	var goal := two_shot(_body.global_position, _villager_at, _villager_head)
	if portrait.is_finite():
		if who=="Tobin":
			for guest in NetTransport._bodies.values():
				var guest_tag = guest.get_node_or_null("Name")
				if guest_tag and guest_tag.visible:
					guest_tag.hide()
					if guest_tag not in _hidden:
						_hidden.append(guest_tag)
		goal = Transform3D(Basis.looking_at(Vector3(-.38,-.14,-2.14),Vector3.UP),portrait+Vector3(.38,.14,2.14))
	var t := _ease*_ease*(3.0-2.0*_ease)
	camera.global_transform = _from.interpolate_with(goal, t)
	# The player turns to face whoever they are talking to.
	var look := _villager_at - _body.global_position
	if look.length_squared() > 0.01:
		# Player bodies face -Z (player.gd).
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(-look.x, -look.z), minf(1.0, delta*8.0))
