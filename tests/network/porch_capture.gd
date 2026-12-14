extends Node
const Panels = preload("res://ui/front_panels.gd")
const Look = preload("res://characters/appearance.gd")
const Shapes = preload("res://ui/porch/builds.gd")
var book := Panels.new()
var output := OS.get_environment("HV_PORCH")
var errors := 0
var pictures := 0

func _ready() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		errors += 1

func frames(n := 3) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot(label: String) -> void:
	var frame := get_viewport().get_texture().get_image()
	check(frame.save_png(output.path_join(label+".png"))==OK,"Save "+label)
	pictures += 1

func check_image(view: SubViewport, caption: String) -> void:
	# Inspect the actual alpha silhouette, including clothing and headwear.
	var frame := view.get_texture().get_image()
	var edge := frame.get_used_rect()
	print("PORCH ",caption," viewport=",frame.get_size()," bounds=", edge)
	check(edge.size.y > frame.get_height()*.5,caption+" empty or too small")
	check(edge.position.x>0 and edge.position.y>0 and edge.end.x<frame.get_width() and edge.end.y<frame.get_height(),caption+" clipped")

func click(button: Control) -> void:
	var p := button.get_global_rect().get_center()
	for on in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = on
		event.position = p
		event.global_position = p
		get_viewport().push_input(event,true)
		await get_tree().process_frame
	await frames(2)

func run() -> void:
	if output.is_empty():
		get_tree().quit(1)
		return
	add_child(book)
	book.name_field.text = "Rowan"
	var prior := get_viewport().disable_3d
	book.open_card(3)
	check(get_viewport().disable_3d,"Stop drawing the covered world")
	book.name_field.release_focus()
	var editor = book.creator
	for resolution in [Vector2i(1280,720), Vector2i(1920,1080)]:
		get_window().size = resolution
		await frames(5)
		check(Vector2i(get_viewport().get_texture().get_size())==resolution,"Wrong window size")
		for key: String in Look.Body.LINEUP:
			var look: Dictionary = Look.Body.LINEUP[key].duplicate()
			look.merge({"hair":"hair_braid","hair_color":2,"skin":3,"face":3,"eyes":2})
			editor.begin(look,3)
			await frames(4)
			var tag := "%s-%d" % [key,resolution.y]
			check_image(editor.stage,tag+" facing")
			check_image(editor.reflection,tag+" rear")
			check(editor.look.hair=="hair_braid",tag+" braid")
			check(book.apply_card.get_global_rect().end.y<=resolution.y,tag+" Ready visible")
			check(book.card.get_global_rect().end.x < editor.area.get_global_rect().get_center().x,tag+" separate framing")
			if key in ["default","female"]:
				await shot(tag)
		await click(editor.tabs[1])
		await click(editor.fields.skin[4])
		check(editor.zoom and editor.look.skin==4,"Face control")
		await shot("face-%d"%resolution.y)
		await click(editor.tabs[2])
		check(editor.controls.get_global_rect().end.y < book.card_actions.get_global_rect().position.y,"Hair page clear of actions")
		await shot("hair-%d"%resolution.y)
		await click(editor.tabs[0])
		await click(editor.sex_buttons[0])
		check(Shapes.selected(editor.look)==0 and editor.look.frame==0,"Standard male fit")
		await click(editor.sex_buttons[1])
		check(Shapes.selected(editor.look)==0 and editor.look.frame==100,"Standard female fit")
		check(book.card_actions.get_global_rect().position.y>editor.fields.height[0].get_global_rect().end.y,"Height clear of actions")
		var before: Dictionary = editor.look.duplicate()
		await click(book.card_actions.get_child(1))
		await click(editor.back_button)
		check(before==editor.look,"Undo restores everything")
	var sheet := Image.create(2880,1600,false,Image.FORMAT_RGBA8)
	sheet.fill(Color("302725"))
	# One body per sex: male and female at short, standard and tall heights.
	for i in 8:
		var shape: Dictionary = Shapes.frames(i>=4)[0].duplicate()
		shape.height = [155,0,181,195,155,0,172,195][i] if i%4!=1 else shape.height
		shape.merge({"hair":"hair_bun" if i>=4 else "parted","hair_color":2,"skin":3,"face":3,"eyes":2})
		editor.begin(shape,3)
		if i==1 or i==5:
			await frames(4)
			shot("male-standard" if i==1 else "female-standard")
		for angle in 2:
			editor.model.rotation.y = angle*PI*.5
			await frames(3)
			check_image(editor.stage,"fit %d"%i)
			var picture: Image = editor.stage.get_texture().get_image()
			var rect := picture.get_used_rect()
			var cut := picture.get_region(rect)
			cut.convert(Image.FORMAT_RGBA8)
			var scale_factor := minf(346./rect.size.x,755./picture.get_height())
			cut.resize(roundi(rect.size.x*scale_factor),roundi(rect.size.y*scale_factor),Image.INTERPOLATE_LANCZOS)
			sheet.blend_rect(cut,Rect2i(Vector2i.ZERO,cut.get_size()),Vector2i(i*360+180-cut.get_width()/2,angle*800+780-cut.get_height()))
	check(sheet.save_png(output.path_join("two-fits-four-heights-front-and-side.png"))==OK,"Lineup")
	get_window().size = Vector2i(1280,720)
	await frames(4)
	var styles := Look.Wear.ids("hair")
	var hats := Look.Wear.ids("hat")
	for angle in 2:
		var chart := Image.create(240*styles.size(),250*hats.size(),false,Image.FORMAT_RGBA8)
		chart.fill(Color("857a74"))
		for y in hats.size():
			for x in styles.size():
				editor.begin({"frame":100,"hat":hats[y],"hair":styles[x],"hair_color":4,"skin":4},3)
				editor._page(2)
				editor.model.rotation.y = .53 if angle==0 else PI-.84
				await frames(3)
				var img: Image = editor.stage.get_texture().get_image()
				var cut := img.get_region(Rect2i(img.get_width()/2-210,22,420,438))
				cut.convert(Image.FORMAT_RGBA8)
				cut.resize(240,250,Image.INTERPOLATE_LANCZOS)
				chart.blend_rect(cut,Rect2i(0,0,240,250),Vector2i(x*240,y*250))
		chart.save_png(output.path_join("hats%d.png"%angle))
	book.back()
	await frames()
	check(get_viewport().disable_3d==prior,"Restore the main viewport")
	check(editor.reflection.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Mirror stopped")
	print("PORCH views=",pictures," errors=",errors)
	get_tree().quit(0 if errors==0 and pictures==10 else 1)
