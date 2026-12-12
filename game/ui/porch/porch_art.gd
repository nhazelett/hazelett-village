extends Control
## Painted joinery is drawn once per resize. Only the two views of the rig
## and a little light on the lantern need to change while standing still.
const VALLEY = preload("res://ui/porch/valley.png")
const INK := Color("4a2818")
const PAPER := Color("f4d69f")
const BRASS := Color("d69342")
const CREAM := Color("fff0c7")
const PINE := Color("28463e")
enum Kind { LEDGER, GLASS, STEP, SHEEN }
var kind: int
static var display: SystemFont

func _init(which := Kind.LEDGER) -> void:
	kind = which
	mouse_filter = MOUSE_FILTER_IGNORE

static func title() -> SystemFont:
	if not display:
		display = SystemFont.new()
		display.font_names = PackedStringArray(["Georgia", "Liberation Serif", "DejaVu Serif", "Times New Roman"])
		display.font_weight = 700
	return display

static func box(fill: Color, edge: Color, radius := 5, line := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_corner_radius_all(radius)
	s.set_border_width_all(line)
	s.set_content_margin_all(2)
	return s

static func text_theme(label: Control, points := 19, ink := INK) -> void:
	label.add_theme_font_override("font",title())
	label.add_theme_font_size_override("font_size",points)
	label.add_theme_color_override("font_color",ink)

static func button(b: Button, primary := false, dark := false, points := 18) -> void:
	var base := Color("ffd681") if primary else (Color("4b2b1e") if dark else Color("f9e1b1"))
	var edge := BRASS if primary or dark else Color("ad7846")
	text_theme(b,points,CREAM if dark else INK)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed","focus","disabled"]:
		var fill := base
		if state=="hover":
			fill = base.lightened(.17)
		if state=="pressed":
			fill = base.darkened(.14)
		if state=="disabled":
			fill = Color("a78862")
		var style := box(fill,edge,7,2 if primary else 1)
		if state=="focus":
			style = box(Color.TRANSPARENT,Color("fff1a9") if dark else PINE,6,3)
		elif state!="pressed":
			style.border_width_bottom = 3
		b.add_theme_stylebox_override(state,style)
	for key in ["font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color","font_disabled_color"]:
		b.add_theme_color_override(key,CREAM if dark else INK)

static func swatch(b: Button, fill: Color, selected: bool) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal","pressed","hover","focus"]:
		var edge := INK if selected else Color("7a4a2b")
		if state=="hover" or state=="focus":
			edge = Color("ffffcd")
		var s := box(fill if state!="focus" else Color.TRANSPARENT,edge,5,3 if selected else 1)
		s.border_width_bottom += 2
		b.add_theme_stylebox_override(state,s)
	b.text = "✓" if selected else ""
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,Color.WHITE if fill.get_luminance()<.52 else INK)
	b.add_theme_font_size_override("font_size",17)

func _cut(r: Rect2, d: float, color: Color) -> void:
	var x := r.position.x
	var y := r.position.y
	var w := r.end.x
	var h := r.end.y
	draw_colored_polygon(PackedVector2Array([Vector2(x+d,y), Vector2(w-d,y), Vector2(w,y+d), Vector2(w,h-d), Vector2(w-d,h), Vector2(x+d,h), Vector2(x,h-d), Vector2(x,y+d)]),color)

func _stud(p: Vector2, r: float) -> void:
	draw_circle(p+Vector2(0,2),r+1,Color("29170e"))
	draw_circle(p,r,Color("986233"))
	draw_circle(p+Vector2(-1,-1),r*.74,Color("db994d"))
	draw_circle(p+Vector2(-2,-2),r*.32,Color("ffe3a3"))

func _timber(r: Rect2) -> void:
	_cut(r.grow(2),15,Color("321b11"))
	_cut(r,14,Color("a66a3c"))
	_cut(r.grow(-3),12,Color("67391f"))
	_cut(r.grow(-7),10,Color("512918"))
	var dice := RandomNumberGenerator.new()
	dice.seed = 183
	for i in 210:
		var x := dice.randf_range(r.position.x+9,r.end.x-42)
		var y := dice.randf_range(r.position.y+9,r.end.y-9)
		draw_line(Vector2(x,y),Vector2(minf(r.end.x-9,x+dice.randf_range(24,192)),y+dice.randf_range(-3,3)),Color("efae6c16") if i%2 else Color("180b062f"),dice.randf_range(.6,2.8),true)

func _ledger() -> void:
	var r := Rect2(Vector2(3,3),size-Vector2(6,6))
	_cut(Rect2(6,8,size.x+3,size.y-6),18,Color("1f100b75"))
	_timber(r)
	var inner := Rect2(15,75,size.x-30,size.y-159)
	_cut(inner.grow(4),10,Color("361707"))
	_cut(inner.grow(2),8,Color("b67639"))
	_cut(inner,7,Color("edc58a"))
	_cut(inner.grow(-4),5,PAPER)
	var rng := RandomNumberGenerator.new()
	rng.seed = 892
	for i in 1600:
		var x := rng.randf_range(20,size.x-20)
		var y := rng.randf_range(inner.position.y+5,inner.end.y-5)
		draw_circle(Vector2(x,y),rng.randf_range(.4,2.1),Color("9148110d"))
	for x in [20.0,size.x-20.0]:
		for y in [22.,57.,size.y-22.,size.y-65.]:
			_stud(Vector2(x,y),4.3)
	for x in [0.,1.]:
		var p := Vector2(48. if x==0 else size.x-117,62)
		draw_line(p,p+Vector2(69,0),Color("b77c42"),1.4,true)
	for i in [-1,0,1]:
		var p := Vector2(size.x*.5+i*14.,62)
		var d := 4. if i==0 else 2.
		draw_colored_polygon(PackedVector2Array([p-Vector2(d,0),p-Vector2(0,d),p+Vector2(d,0),p+Vector2(0,d)]),Color("edb96a"))

func _oval(p: Vector2, radius: Vector2, c: Color) -> void:
	draw_set_transform(p,0.,radius)
	draw_circle(Vector2.ZERO,1.,c)
	draw_set_transform(Vector2.ZERO)

func _glass() -> void:
	var r := Rect2(Vector2.ZERO,size)
	var w := size.x
	var h := size.y
	for i in 10:
		_oval(Vector2(w*.57,h+26),Vector2(w*(.57-.025*i),19.-i),Color("24130d14"))
	for x in [15.,w-15.]:
		var foot := Vector2(x+(-9 if x<w*.5 else 9),h+29)
		draw_line(Vector2(x,h-40),foot,Color("432315"),20)
		draw_line(Vector2(x,h-28),foot,Color("955731"),12)
		draw_line(foot-Vector2(14,0),foot+Vector2(14,0),Color("482719"),8)
	_cut(Rect2(6,6,w,h),16,Color("3b1f12"))
	_timber(r)
	_cut(r.grow(-12),10,Color("d59a55"))
	_cut(r.grow(-14),9,Color("392015"))
	var inside := r.grow(-17)
	draw_rect(inside,Color("344760"))
	draw_texture_rect_region(VALLEY,inside,Rect2(VALLEY.get_size()*Vector2(.48,.22),VALLEY.get_size()*Vector2(.26,.74)),Color("bcd0de99"))
	draw_rect(inside,Color("3545655c"))
	for x in [10.,w-10.]:
		for y in [12.,h-12.]:
			_stud(Vector2(x,y),3.4)
	_oval(Vector2(w*.5,h*.875),Vector2(w*.32,h*.029),Color("16152083"))

func _step() -> void:
	var c := size*.5
	for i in 16:
		_oval(c+Vector2(13,18),Vector2(size.x*.5-i*4, size.y*.42-i*1.5),Color("23120c12"))
	for i in range(15,-1,-1):
		_oval(c+Vector2(0,i),Vector2(size.x*.39,size.y*.27),Color("553021") if i>12 else Color("784326"))
	_oval(c,Vector2(size.x*.39,size.y*.27),Color("ce8448"))
	_oval(c,Vector2(size.x*.372,size.y*.242),Color("ba723d"))
	_oval(c,Vector2(size.x*.33,size.y*.211),Color("e2a05f"))
	_oval(c,Vector2(size.x*.324,size.y*.205),Color("c8844c"))
	for i in 12:
		_oval(c+Vector2(2,0),Vector2(size.x*(.28-i*.012),size.y*(.16-i*.007)),Color("31191020"))

func _draw() -> void:
	match kind:
		Kind.LEDGER: _ledger()
		Kind.GLASS: _glass()
		Kind.STEP: _step()
		Kind.SHEEN:
			var w := size.x
			var h := size.y
			draw_colored_polygon(PackedVector2Array([Vector2(0,h*.28),Vector2(w*.65,0),Vector2(w*.84,0),Vector2(0,h*.37)]),Color("e4fbff13"))
			draw_colored_polygon(PackedVector2Array([Vector2(w,h*.54),Vector2(w,h*.60),Vector2(w*.15,h),Vector2(w*.03,h)]),Color("e4fbff0c"))
			draw_rect(Rect2(Vector2.ZERO,size),Color("d3efff0c"))
