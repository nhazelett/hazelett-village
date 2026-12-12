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
