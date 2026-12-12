extends VBoxContainer

const Style = preload("res://ui/village_theme.gd")
const Vitals = preload("res://world/vitals.gd")
const Feel = preload("res://world/feel.gd")

var session
var health := ProgressBar.new()
var stamina := ProgressBar.new()
var progress := ProgressBar.new()
var help := Label.new()
var prompt := PanelContainer.new()
var _flash_left := 0.0
var toast := Label.new()
var _toast_left := 0.0
var _health_ink: StyleBoxFlat
var _stamina_ink: StyleBoxFlat

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = 16
	add_theme_constant_override("separation",5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.add_theme_stylebox_override("panel",Style.box(Color("#203029ef"),Color("#687767")))
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(prompt)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.add_child(content)
	help.add_theme_color_override("font_color",Style.CREAM)
	content.add_child(help)
	content.add_child(progress)
	progress.add_theme_stylebox_override("fill",Style.box(Style.GOLD,Color.TRANSPARENT,3))
	_setup_bar(progress,1.0,"Action progress")
	add_child(health)
	_setup_bar(health,Vitals.maximum_health(),"Health")
	_health_ink = Style.box(Color("#ba655e"),Color.TRANSPARENT,3)
	health.add_theme_stylebox_override("fill",_health_ink)
	add_child(stamina)
	_setup_bar(stamina,Vitals.maximum_stamina(),"Stamina")
	_stamina_ink = Style.box(Color("#c5ae68"),Color.TRANSPARENT,3)
	stamina.add_theme_stylebox_override("fill",_stamina_ink)
	health.modulate.a = 0.0
	stamina.modulate.a = 0.0
	NetTransport.combat.stamina_denied.connect(_flash)
	NetTransport.combat.red_box_found.connect(_red_box_found)
	# Big centred line for rare moments like a red box.
	toast.top_level = true
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toast.offset_top = 120
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_size_override("font_size",34)
	toast.add_theme_color_override("font_color",Color("#ff6a55"))
	toast.add_theme_color_override("font_outline_color",Color("#1b0d0b"))
	toast.add_theme_constant_override("outline_size",8)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.visible = false
	add_child(toast)

func _setup_bar(bar: ProgressBar, maximum: float, accessible: String) -> void:
	var track := Style.box(Color("#1b2622ec"),Color("#796e54"),3)
	track.content_margin_top = 0
	track.content_margin_bottom = 0
	bar.add_theme_stylebox_override("background",track)
	bar.custom_minimum_size = Vector2(184,8)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.show_percentage = false
	bar.accessibility_name = accessible
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.max_value = maximum
	bar.step = 0.0

func _flash() -> void:
	_flash_left = float(Feel.get_value("vitals_hud","flash_seconds"))

func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		toast.modulate.a = clampf(_toast_left/0.8,0.0,1.0)
		toast.visible = _toast_left > 0.0
	if not session:
		return
	var own = get_tree().get_first_node_in_group("local_player")
	visible = own != null and session.get_node("HUD").visible
	if not visible:
		return
	var hint := session.hint as Control
	offset_bottom = -14.0-(hint.size.y+10.0 if hint.visible else 0.0)
	var combat = NetTransport.combat
	var vitals: Vitals = combat.local_vitals()
	health.value = vitals.health
	stamina.value = vitals.stamina
	_flash_left = maxf(0.0,_flash_left-delta)
	var fade := delta/float(Feel.get_value("vitals_hud","fade_seconds"))
	health.modulate.a = move_toward(health.modulate.a,float(vitals.health<health.max_value),fade)
	stamina.modulate.a = move_toward(stamina.modulate.a,float(vitals.stamina<stamina.max_value or _flash_left>0),fade)
	_stamina_ink.bg_color = Color("#dc8d6d") if _flash_left>0 else Color("#c5ae68")
	stamina.self_modulate = Color("#ffb594") if _flash_left>0 else Color.WHITE
	var held := ""
	var words := ""
	if own.downed:
		held = "respawn"
		words = "Hold R to respawn"
		if combat.destinations().size()>1:
			words += "   ·   ↑ ↓ / W S / wheel"
			for index: int in combat.destinations():
				var title: String = "Hearth" if index==0 else combat.Stones.rows[index-1].name
				words += "\n"+("› " if index==combat.selected else "   ")+title
		for peer: int in NetTransport._bodies:
			if peer!=own.peer_id and not combat.is_down(peer):
				words += "\nA friend can hold E to help you up"
				break
	else:
		var friend: int = combat.nearby_friend(own)
		if friend!=0:
			held = "help"
			words = "Hold E to help up "+NetTransport._bodies[friend].player_name
		elif not combat.nearby_red_box(own).is_empty():
			words = "Press E to grab the red box!"
		elif not combat.nearby_bag(own).is_empty():
			words = "Press E to recover your satchel"
		elif combat.nearby_stone(own)!="":
			words = "Press E to light the waystone"
		elif not NetTransport.critters.nearby_loot(own.position).is_empty():
			words = "Press E to collect critter loot"
	help.text = words
	prompt.visible = not words.is_empty()
	progress.visible = not held.is_empty() and combat.hold_elapsed>0.0
	if progress.visible:
		progress.value = combat.hold_elapsed/float(Feel.get_value("health",held+"_seconds"))

func _red_box_found(finder: String, mine: bool) -> void:
	toast.text = "Got a red box!" if mine else finder+" got the red box!"
	toast.visible = true
	toast.modulate.a = 1.0
	_toast_left = 3.5
