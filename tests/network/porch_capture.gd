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
			if key in ["default","big_belly","tall_lean"]:
				await shot(tag)
		await click(editor.tabs[1])
		await click(editor.fields.skin[4])
		check(editor.zoom and editor.look.skin==4,"Face control")
		await shot("face-%d"%resolution.y)
		await click(editor.tabs[2])
		check(editor.controls.get_global_rect().end.y < book.card_actions.get_global_rect().position.y,"Hair page clear of actions")
		await shot("hair-%d"%resolution.y)
		await click(editor.tabs[0])
		await click(editor.figures[8])
		check(Shapes.selected(editor.look)==8,"Pick a silhouette")
		var before: Dictionary = editor.look.duplicate()
		await click(book.card_actions.get_child(1))
		await click(editor.back_button)
		check(before==editor.look,"Undo restores everything")
	book.back()
	await frames()
	check(get_viewport().disable_3d==prior,"Restore the main viewport")
	check(editor.reflection.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Mirror stopped")
	print("PORCH views=",pictures," errors=",errors)
	get_tree().quit(0 if errors==0 and pictures==10 else 1)
