extends RefCounted
const CREAM := Color("#f9efd8")
const GOLD := Color("#ebcb89")
const MUTED := Color("#c5cbb9")
const INK := Color("#202b26")
const FACE = preload("res://ui/fonts/Caveat.ttf")

static func box(color: Color,edge := Color.TRANSPARENT,radius := 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style

static func button(node: Button,primary := false) -> void:
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.add_theme_font_size_override("font_size",18)
	node.add_theme_color_override("font_color",INK if primary else CREAM)
	node.add_theme_color_override("font_hover_color",INK if primary else Color.WHITE)
	node.add_theme_color_override("font_pressed_color",INK if primary else CREAM)
	node.add_theme_color_override("font_focus_color",INK if primary else CREAM)
	node.add_theme_stylebox_override("normal",box(GOLD if primary else Color("#28372ff5"),Color("#948361") if primary else Color("#637366")))
	node.add_theme_stylebox_override("hover",box(Color("#ffe6ab") if primary else Color("#405547"),GOLD))
	node.add_theme_stylebox_override("pressed",box(Color("#d3ab68") if primary else Color("#344b3c"),GOLD))
	var outline := box(Color.TRANSPARENT,GOLD)
	outline.set_border_width_all(2)
	node.add_theme_stylebox_override("focus",outline)
