extends RefCounted
## One standard fit per sex. The fit stays intact when the player moves the
## height slider.
const Look = preload("res://characters/appearance.gd")
const Art = preload("res://ui/porch/porch_art.gd")
# ONE BODY PER SEX (Nick): a single standard fit for each. Height is the
# only size control. Never add Lean, Muscular, Large, Petite or other builds.
const LABELS := ["Standard"]
const MALE := [Look.Body.FITS.male]
const FEMALE := [Look.Body.FITS.female]

static func frames(female := false) -> Array:
	return FEMALE if female else MALE

static func selected(look: Dictionary) -> int:
	var shape := Look.Body.clean(look)
	var choices := frames(shape.frame>=50)
	for i in choices.size():
		var candidate: Dictionary = choices[i].duplicate()
		candidate.height = shape.height
		if candidate == shape:
			return i
	return -1

static func roll(rng: RandomNumberGenerator) -> Dictionary:
	var result := Look.roll(rng)
	var shape: Dictionary = frames(result.frame>=50)[0]
	result.merge(shape,true)
	if not Look.Wear.styles(result.frame>=50).has(result.hair):
		result.hair = "parted"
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
