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
	var fits: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/meshy/wear/beast_prototypes.json"))
	for key: String in Look.Body.LINEUP:
		editor.begin(Look.Body.LINEUP[key],3)
		await frames(4)
		var sk: Skeleton3D = editor.model.sk
		var head := BoneAttachment3D.new()
		sk.add_child(head)
		head.bone_name = "Head"
		var socket := sk.get_node_or_null("Headwear") as Node3D
		if socket:
			socket.hide()
		var body: MeshInstance3D = editor.model.actor.mesh
		for i in body.mesh.get_surface_count():
			var label := body.mesh.surface_get_material(i).resource_name
			print(key," surface ",label)
			if label in ["Head","Hair","Face","Eyes"]:
				var hide := StandardMaterial3D.new()
				hide.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				hide.albedo_color = Color.TRANSPARENT
				body.set_surface_override_material(i,hide)
		for part: Dictionary in fits.pieces:
			var piece: Node3D = load(part.file).instantiate()
			head.add_child(piece)
			piece.position = Vector3(part.offset[0],part.offset[1],part.offset[2])
			piece.rotation_degrees = Vector3(part.rotation_degrees[0],part.rotation_degrees[1],part.rotation_degrees[2])
			piece.scale = Vector3.ONE*float(part.scale)
		for angle in [0,75]:
			editor.model.rotation.y = deg_to_rad(angle)
			await frames(4)
			print(key," height to antler ",head.global_position.y+.37," rear ",editor.reflection.get_texture().get_image().get_used_rect())
			await shot(key+str(angle))
		head.free()
	print("BEAR views=",pictures)
	get_tree().quit()
