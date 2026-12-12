extends GutTest
const Look = preload("res://characters/appearance.gd")
const Study = preload("res://characters/body_study.gd")

func test_ids_are_allowlisted_by_slot() -> void:
	var clean := Look.clean({"hair":"hat_frontier","hat":"res://main.tscn","beard":5})
	assert_eq(clean.hair,"parted")
	assert_eq(clean.hat,"")
	assert_eq(clean.beard,"")


func test_head_socket_tracks_each_build_and_switches_to_cropped_hair() -> void:
	var study := Study.new()
	add_child_autofree(study)
	for id in Look.Body.LINEUP:
		var look := Look.clean(Look.Body.LINEUP[id])
		look.hair = "hair_tousled"
		for hat in ["","hat_frontier"]:
			look.hat = hat
			study.actor.set_shape(look)
			study.show_pose(3)
			var socket = study.sk.get_node("Headwear")
			assert_eq(socket.bone_name,&"Head")
			assert_eq(socket.get_child_count(),1 if hat=="" else 2)
			var hair = socket.get_node("hair_tousled").get_child(0)
			assert_true(hair.scene_file_path.ends_with("tousled.glb" if hat=="" else "tousled_underhat.glb"))
			assert_almost_eq(socket.global_basis.get_scale().x,study.actor.physique.size,.001)
		study.actor.set_shape(Look.clean({}))
		assert_eq(study.sk.get_node("Headwear").get_child_count(),0)


func test_entire_catalog_on_every_build() -> void:
	var study := Study.new()
	add_child_autofree(study)
	var hair := Look.Wear.ids("hair").slice(2)
	var hats := Look.Wear.ids("hat")
	var beards := Look.Wear.ids("beard")
	assert_gte(hair.size(),6)
	assert_gte(hats.size(),7)
	assert_gte(beards.size(),5)
	for i in Look.Body.LINEUP.size():
		var look := Look.clean(Look.Body.LINEUP.values()[i])
		look.face = i
		for j in hair.size():
			look.hair = hair[j]
			look.beard = beards[1+(i+j)%(beards.size()-1)]
			for hat in ["",hats[1+(i+j)%(hats.size()-1)]]:
				look.hat = hat
				study.actor.set_shape(look)
				var socket := study.sk.get_node("Headwear")
				assert_eq(socket.get_child_count(),2 if hat=="" else 3)
				var part := socket.get_node(NodePath(look.hair)).get_child(0)
				assert_true(part.scene_file_path.ends_with(look.hair+(".glb" if hat=="" else "_underhat.glb")))
				var beard := socket.get_node(NodePath(look.beard)) as Node3D
				assert_true(beard.transform.is_finite() and beard.scale.x>0.)
				if hat!="":
					assert_true(socket.has_node(NodePath(hat)))


func test_seeded_random_defaults_and_manual_overrides() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12112026
	var hats := 0
	var bare := 0
	var matches := 0
	var counts := [0,0]
	var beards := [0,0]
	var long_hair := [0,0]
	for i in 1000:
		var look := Look.roll(rng)
		assert_eq(look,Look.clean(look))
		var group := int(look.frame>=50)
		counts[group] += 1
		beards[group] += int(look.beard!="")
		hats += int(look.hat!="")
		bare += int(look.hair=="bare")
		matches += int(look.beard_color==look.hair_color)
		long_hair[group] += int(look.hair in ["hair_bun","hair_braid","hair_ponytail","hair_wavy"])
		assert_true(absi(look.beard_color-look.hair_color)<=1 or (look.face==4 and look.beard_color==6))
	print("Random frames ",counts," beards ",beards," hats ",hats," bare ",bare," matching shades ",matches," long ",long_hair)
	assert_between(float(beards[0])/counts[0],.29,.41)
	assert_eq(beards[1],0)
	assert_between(hats,350,450)
	assert_between(bare,30,70)
	assert_between(matches,750,850)
	assert_gt(float(long_hair[1])/counts[1],float(long_hair[0])/counts[0]+.25)
	assert_eq(Look.clean({"frame":100,"beard":"beard_full"}).beard,"beard_full")


func test_worn_bounds_stay_inside_portrait_on_turn() -> void:
	var editor := preload("res://ui/creator.gd").new()
	add_child_autofree(editor)
	add_child_autofree(editor.controls)
	editor.size = Vector2(488,624)
	editor.begin({},1)
	editor._page(2)
	editor.stage.get_parent().stretch = false
	editor.stage.size = Vector2i(460,540)
	for height in [155,195]:
		for hat in Look.Wear.ids("hat"):
			editor.look = Look.clean({"height":height,"hat":hat,"hair":"hair_bun"})
			editor.dirty = true
			editor._process(.016)
			var socket := editor.model.sk.get_node("Headwear")
			assert_eq(socket.get_child_count(),1 if hat=="" else 2)
			for i in 8:
				editor._turn(PI/4.)
				for part: MeshInstance3D in socket.find_children("*","MeshInstance3D",true,false):
					var box := part.get_aabb()
					var camera := editor.camera
					var ratio := float(editor.stage.size.x)/editor.stage.size.y
					for j in 8:
						var p := camera.to_local(part.to_global(box.get_endpoint(j)))
						assert_lt(absf(p.y),camera.size*.5,str(hat)+" vertical")
						assert_lt(absf(p.x),camera.size*.5*ratio,str(hat)+" horizontal")
