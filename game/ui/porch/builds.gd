extends RefCounted
## Whole silhouettes use the same five integers as older cards. The authored
## frames remain intact when the player moves the height slider.
const Look = preload("res://characters/appearance.gd")
const Art = preload("res://ui/porch/porch_art.gd")
const LABELS := ["Balanced","Lean","Stout","Full","Broad","Petite","Willowy","Athletic","Curvy","Soft"]
const MORE := [
	{"height":186,"build":-88,"belly":0,"shoulders":-22,"frame":94},
	{"height":178,"build":36,"belly":0,"shoulders":84,"frame":84},
	{"height":165,"build":48,"belly":12,"shoulders":-54,"frame":100},
	{"height":172,"build":92,"belly":82,"shoulders":-12,"frame":88}
]

static func frames() -> Array:
	return Look.Body.LINEUP.values() + MORE

static func selected(look: Dictionary) -> int:
	var shape := Look.Body.clean(look)
	for i in frames().size():
		var candidate: Dictionary = frames()[i].duplicate()
		candidate.height = shape.height
		if candidate == shape:
			return i
	return -1

static func roll(rng: RandomNumberGenerator) -> Dictionary:
	var result := Look.roll(rng)
	# Keep the existing Random hair and beard weighting for each frame.
	var start := 5 if result.frame>=50 else 0
	var shape: Dictionary = frames()[start+rng.randi_range(0,4)]
	result.merge(shape,true)
	result.height = clampi(shape.height+rng.randi_range(-5,5),155,195)
	return result

class Figure extends Button:
	var shape: Dictionary
	func _init(data: Dictionary, caption: String) -> void:
		shape = data
		tooltip_text = caption
		accessibility_name = caption
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(42,55)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		toggle_mode = true
		add_theme_stylebox_override("normal",Art.box(Color("e8ba7d"),Color("b9844a")))
		add_theme_stylebox_override("pressed",Art.box(Art.PINE,Art.BRASS,6,2))
		add_theme_stylebox_override("hover_pressed",Art.box(Art.PINE,Art.CREAM,6,2))
		add_theme_stylebox_override("hover",Art.box(Art.CREAM,Art.INK))
		add_theme_stylebox_override("focus",Art.box(Color.TRANSPARENT,Art.INK,5,2))
	func _draw() -> void:
		var ink := Art.CREAM if button_pressed else Art.INK
		var h := float(shape.height)/184.
		var shoulder: float = 6.9 + .021*shape.shoulders + .012*shape.build - .008*shape.frame
		var waist: float = 4.7 + .014*shape.build + .028*shape.belly - .009*shape.frame
		var hip: float = 4.9 + .013*shape.build + .018*shape.frame
		draw_set_transform(Vector2(size.x*.5,size.y-5),0,Vector2(1,h))
		draw_circle(Vector2(0,-38),3.8,ink)
		draw_rect(Rect2(-1.9,-36,3.8,5),ink)
		draw_colored_polygon(PackedVector2Array([Vector2(-shoulder,-31),Vector2(0,-34),Vector2(shoulder,-31),Vector2(waist,-22),Vector2(hip,-17),Vector2(-hip,-17),Vector2(-waist,-22)]),ink)
		for sign_x in [-1.,1.]:
			var arm := Vector2(sign_x*(shoulder-.9),-29)
			var hand := Vector2(sign_x*(maxf(shoulder,waist)+1.8),-17)
			draw_line(arm,hand,ink,3.2+shape.build*.009,true)
			draw_circle(hand,1.5,ink)
			draw_line(Vector2(sign_x*hip*.51,-18),Vector2(sign_x*4,-1),ink,hip*.85,true)
			draw_line(Vector2(sign_x*4,-1),Vector2(sign_x*6,-1),ink,3.,true)
		draw_set_transform(Vector2.ZERO)
