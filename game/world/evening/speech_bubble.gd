extends Sprite3D
const Speech = preload("res://characters/speech.gd")
## A transparent, on-demand viewport keeps the rounded speech card and tail
## readable against the fire, forest, or sky. Only new dialogue redraws it.
var surface := SubViewport.new()
var card := Panel.new()
var caption := Label.new()
var line := RichTextLabel.new()
var last_story_args := []
var tail := Polygon2D.new()

func _ready() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	# Draw the card after player names, even when the speaker stands behind them.
	render_priority = 1
	pixel_size = .0036
	visibility_range_end = 16.0
	surface.transparent_bg = true
	surface.disable_3d = true
	surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(surface)
	surface.add_child(card)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#302c23f4")
	style.set_corner_radius_all(14)
	style.border_color = Color("#b59a6d")
	style.set_border_width_all(2)
	card.add_theme_stylebox_override("panel",style)
	surface.add_child(tail)
	tail.color = Color("#b59a6d")
	card.add_child(caption)
	card.add_child(line)
	caption.position = Vector2(16,7)
	caption.modulate = Color("#e5c38a")
	caption.add_theme_font_size_override("font_size",20)
	line.position = Vector2(16,36)
	line.modulate = Color("#fff5df")
	line.add_theme_font_size_override("normal_font_size",29)
	line.scroll_active = false
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texture = surface.get_texture()
	hide()

func say(who: String, words: String,addressee := "",shade := "",mood := "",gesture := "",info := {},speak := true) -> void:
	last_story_args = [who,words,addressee,shade,mood,gesture,info,false]
	words = StoryDesk.present(self,words,info)
	if speak:
		Speech.say(get_tree() if is_inside_tree() else null, who, words, mood, gesture)
	var font := line.get_theme_font("normal_font")
	var width := clampf(font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,29).x + 6,155,455)
	var height := ceilf(font.get_multiline_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,width,29).y) + 10
	var size_in_pixels := Vector2i(ceili(width)+32,ceili(height)+48)
	surface.size = size_in_pixels+Vector2i(0,13)
	card.size = size_in_pixels
	caption.text = {"bramble":"Old Bramble","clem":"Clem Dooley","mayor":"Mayor Barnaby Hale"}.get(who,who)
	line.size = Vector2(width,height)
	line.clear()
	var index := words.find(addressee) if not addressee.is_empty() and Color.html_is_valid(shade) else -1
	if index>=0:
		line.add_text(words.left(index))
		line.push_color(Color.html(shade).lightened(.25))
		line.add_text(addressee)
		line.pop()
		line.add_text(words.substr(index+addressee.length()))
	else:
		line.add_text(words)
	var x := size_in_pixels.x*.5
	var y := float(size_in_pixels.y)
	tail.polygon = PackedVector2Array([Vector2(x-9,y-1),Vector2(x+8,y-1),Vector2(x-3,y+12)])
	offset.y = surface.size.y*.5
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	set_meta("speaker",who)
	show()


func story_refresh() -> void:
	if visible and not last_story_args.is_empty():
		say.callv(last_story_args)

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if not camera or camera.is_position_behind(global_position):
		return
	var anchor := camera.unproject_position(global_position)
	var per_metre := anchor.distance_to(camera.unproject_position(global_position+camera.global_basis.y))
	var ui_scale := clampf(get_viewport().get_visible_rect().size.y/960.0,.60,1.0)
	pixel_size = clampf(ui_scale/maxf(1.0,per_metre),.0015,.026)
	var pixels := pixel_size*per_metre
	var overflow := maxf(0.0,surface.size.y*pixels+8.0-anchor.y)
	offset.y = surface.size.y*.5-overflow/maxf(.001,pixels)
