extends GutTest
const Look = preload("res://characters/appearance.gd")
const Panels = preload("res://ui/front_panels.gd")

func test_untrusted_and_old_cards_use_only_known_choices() -> void:
	var old := Look.clean({"height":160})
	assert_eq(old.skin,Look.BASE.skin)
	assert_eq(old.height,160)
	var clean := Look.clean({"eyes":-7,"hair_color":1e20,"skin":NAN,"brows":{},"file":"bad","face":4.0})
	assert_eq(clean.eyes,0)
	assert_eq(clean.skin,Look.BASE.skin)
	assert_eq(clean.face,4)
	assert_eq(clean.hair_color,Look.HAIR.size()-1)
	assert_false(clean.has("file"))


func test_draft_random_and_cancel_never_edit_the_saved_card() -> void:
	var panel := Panels.new()
	add_child_autofree(panel)
	panel.open_card(3)
	var c = panel.creator
	var saved := Preferences.card_look().duplicate(true)
	c.rng.seed = 91
	c.randomize_look()
	assert_eq(c.look,Look.clean(c.look))
	c._turn(.5)
	assert_almost_eq(c.model.rotation.y,.28,.001)
	c._page(1)
	assert_true(c.zoom)
	c._process(.01)
	assert_eq(c.model.actor.appearance,c.look)
	panel.back()
	assert_eq(Preferences.card_look(),saved)


func test_all_six_faces_respond_to_frame_without_changing_the_crown() -> void:
	assert_eq(Look.BROWS.slice(4),["Thin","Thin arched"])
	for face in Look.FACES.size():
		var base := Look.Body.new()
		var soft := Look.Body.new()
		base.face = face
		soft.face = face
		soft.frame = 1.
		var chin := Vector3(.028,1.59,.075)
		var tip := Vector3(.002,1.656,.114)
		var neck := Vector3(.046,1.550,.01)
		var crown := Vector3(.052,1.76,.055)
		assert_lt(soft._shape(chin,"Face").x,base._shape(chin,"Face").x)
		assert_gt(soft._shape(chin,"Face").y,base._shape(chin,"Face").y)
		assert_lt(soft._shape(tip,"Face").z,base._shape(tip,"Face").z)
		assert_lt(soft._shape(neck,"Face").x,base._shape(neck,"Face").x)
		assert_eq(soft._shape(crown,"Face"),base._shape(crown,"Face"))


func test_creator_zoom() -> void:
	var editor := preload("res://ui/creator.gd").new()
	add_child_autofree(editor)
	add_child_autofree(editor.controls)
	editor.size=Vector2(488,624)
	editor.begin({},1)
	editor._page(1)
	editor.stage.get_parent().stretch=false
	editor.stage.size=Vector2i(460,540)
	for frame in [0,100]:
		for height in [155,195]:
			for face in 6:
				editor.look=Look.clean({"height":height,"frame":frame,"face":face,"brows":face})
				editor.dirty=true
				editor._process(.016)
				var head := editor.model.sk.get_bone_global_pose(6)
				var size:float=editor.model.actor.physique.size
				assert_lt((head.origin.y+.24)*size,editor.camera.position.y+editor.camera.size*.5)
				assert_gt((head.origin.y-.15)*size,editor.camera.position.y-editor.camera.size*.5)


func test_random_and_old_cards_land_on_one_of_the_two_fits() -> void:
	const Catalog = preload("res://ui/porch/builds.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for shape: Dictionary in Catalog.frames():
		assert_eq(Look.Body.clean(shape),shape)
	for i in 100:
		var pick := Catalog.roll(rng)
		assert_eq(Look.clean(pick),pick)
		assert_gte(Catalog.selected(pick),0)
	var panel := Panels.new()
	add_child_autofree(panel)
	panel.open_card(2)
	var c = panel.creator
	# An old card with a custom build keeps its height and lands on the female fit.
	var original := Look.clean({"height":166,"shoulders":32,"belly":62,"build":17,"frame":84})
	assert_eq(original.build,Look.Body.FITS.female.build)
	assert_eq(original.belly,0)
	c.begin(original,2)
	assert_eq(c.look,original)
	assert_eq(c.look.height,166)
	assert_eq(Catalog.selected(c.look),0)
	c.randomize_look()
	c._undo()
	assert_eq(c.look,original)
	panel.back()
	assert_eq(c.reflection.render_target_update_mode,SubViewport.UPDATE_DISABLED)


func test_two_fits_keep_height_and_compatible_hair_on_each_card() -> void:
	const Catalog = preload("res://ui/porch/builds.gd")
	var panel := Panels.new()
	add_child_autofree(panel)
	panel.open_card(2)
	var c = panel.creator
	c.begin({"hair":"hair_wavy","beard":"beard_short"},1)
	c.fields.height[0].value = 169
	assert_false(c.fields.has("preset"))
	assert_eq(c.sex_buttons.size(),2)
	for female in [true,false]:
		c._sex(female)
		assert_eq(c.look.frame,100 if female else 0)
		assert_eq(c.look.height,169)
		assert_eq(c.look.hair,"hair_wavy")
		assert_eq(c.look.beard,"" if female else "beard_short")
		assert_eq(Catalog.selected(c.look),0)
		assert_eq(Look.clean(JSON.parse_string(JSON.stringify(c.look))),c.look)
	c._sex(true)
	c.fields.hair[0].item_selected.emit(c._ids("hair").find("hair_ponytail"))
	c._sex(false)
	assert_false(c._ids("hair").has("hair_ponytail"))
	c._sex(true)
	assert_eq(c.look.hair,"hair_ponytail")
	c.look.hat = "hat_frontier"
	c._refresh()
	c._process(.016)
	assert_false(c.model.sk.get_node("Headwear/hair_ponytail").visible)
	c.look.hat = ""
	c._refresh()
	c._process(.016)
	assert_true(c.model.sk.get_node("Headwear/hair_ponytail").visible)
	panel.back()

func test_both_fits_clear_the_tunic_across_work_animations() -> void:
	const Catalog = preload("res://ui/porch/builds.gd")
	var study := preload("res://characters/body_study.gd").new()
	add_child_autofree(study)
	for female in [false,true]:
		study.actor.set_shape(Catalog.frames(female)[0])
		for pose in [2,3]:
			for frame in 41:
				study.show_pose(pose,float(frame)/40.)
				assert_lt(study.actor.physique.guard.worst(),.006,"female=%s pose=%d frame=%d"%[female,pose,frame])

func test_porch_recipe_is_canonical_and_reversible() -> void:
	var raw := {"outfit":"homespun_09","height":900,"head":999,"hair":"../file","body":"test","hat":"hat_straw"}
	var clean := Look.clean(raw)
	assert_eq(clean.height,195)
	assert_eq(clean.body,"form_06")
	assert_eq(clean.head,3)
	assert_eq(clean.hair,"swept")
	assert_eq(clean.hat,"")
	assert_eq(Look.clean(JSON.parse_string(JSON.stringify(clean))),clean)
	assert_false(Look.clean({"outfit":"unknown"}).has("outfit"))
	assert_false(Look.clean({"outfit":{},"head":3}).has("head"))
	assert_false(Look.clean({"frame":100,"outfit":"homespun_09"}).has("outfit"))
	var panel := Panels.new()
	add_child_autofree(panel)
	panel.open_card(1)
	var creator = panel.creator
	creator.begin({},1)
	creator.porch_button.pressed.emit()
	creator.fields.height[0].value = 155
	creator._process(.01)
	var actor = creator.model.actor
	assert_true(actor.porch.visible)
	assert_false(actor.mesh.visible)
	assert_eq(actor.porch.skin,actor.mesh.skin)
	assert_eq(actor.appearance.height,155)
	assert_almost_eq(actor.physique.size,155./181.,.0001)
	var triangles := 0
	for i in actor.porch.mesh.get_surface_count():
		triangles += int(actor.porch.mesh.surface_get_array_index_len(i)/3)
	assert_lte(triangles,50000)
	assert_lte(actor.porch.mesh.get_surface_count(),4)
	creator.porch_button.pressed.emit()
	creator._process(.01)
	assert_false(actor.porch.visible)
	assert_true(actor.mesh.visible)
	assert_false(actor.appearance.has("outfit"))
