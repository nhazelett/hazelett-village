extends GutTest

const Study = preload("res://characters/body_study.gd")
const Contact = preload("res://characters/body_contact.gd")
const Build = preload("res://world/build_rules.gd")


func test_only_five_bounded_numbers_cross_the_wire() -> void:
	var result := Study.Body.clean({"height":1e50,"belly":-10,"frame":"100","build":NAN,"extra":"x"})
	assert_eq(result,{"height":195,"build":0,"belly":0,"frame":0,"shoulders":0})
	assert_eq(Study.Body.clean(null),Study.Body.LINEUP.default)


func test_six_rigs_at_every_key_pose() -> void:
	var model := Study.new()
	add_child_autofree(model)
	var header: Array = Build.boxes("doorway")[2]
	for id in Study.Body.LINEUP:
		model.actor.set_shape(Study.Body.LINEUP[id])
		var body = model.actor.physique
		var height: float = body.size * model.actor.mesh.mesh.get_aabb().size.y
		assert_almost_eq(height,float(Study.Body.LINEUP[id].height)*.01,.002,id)
		assert_lt(height,float(header[0].y-header[1].y*.5),id+" below lintel")
		for k in Study.POSES.size():
			model.show_pose(k)
			var label: String = id+" "+Study.POSES[k]
			var support := Contact.support(model.actor.mesh)
			assert_lt(absf(minf(support.x,support.y)),.006,label+" plant")
			if k!=1:
				assert_lt(absf(maxf(support.x,support.y)),.006,label+" both boots")
			if k==6:
				assert_lt(absf(support.z-model.seat),.004,label+" seat")
			assert_lt(float(body.guard.worst()),.006,label+" arm / torso")
			var head := model.sk.get_bone_global_pose(model.sk.find_bone("Head"))*Vector3(0,.09,0)
			for side in ["Left","Right"]:
				for point in body.guard.arm_points(side):
					assert_gt(head.distance_to(point),.14,label+" arm / head")
			if k==4:
				var hand := model.sk.find_bone("RightHand")
				var palm: Vector3 = model.sk.get_bone_global_pose(hand)*model.actor.swing._palm(model.sk,"Right",hand)
				var center := model.prop.transform*Vector3(0,-.41,0)
				assert_lt(palm.distance_to(center),.004,label+" palm")
				_check_line(model,center,model.prop.transform*Vector3(0,.5,0),head,label)
			if k==5:
				assert_gt(absf(model.prop.position.z-head.z),.14,label+" shield / head")


func _check_line(model: Study, a: Vector3, b: Vector3, head: Vector3, label: String) -> void:
	assert_gt(head.distance_to(Geometry3D.get_closest_point_to_segment(head,a,b)),.15,label+" / head")
	var depth := 0.0
	for step in 12:
		depth = maxf(depth,model.actor.physique.guard.depth(a.lerp(b,step/11.)).depth)
	assert_lt(depth,.006,label+" / torso")


func test_full_swing_sweep_for_each_body() -> void:
	var model := Study.new()
	add_child_autofree(model)
	for id in Study.Body.LINEUP:
		model.actor.set_shape(Study.Body.LINEUP[id])
		for which in [2,3]:
			for step in 41:
				model.show_pose(which,step/40.)
				var swing = model.actor.swing
				var label := "%s %s %d" % [id,Study.POSES[which],step]
				assert_lt(float(swing.last_error),.006,label+" grips")
				assert_lt(float(swing.foot_error),.006,label+" ankles")
				assert_lt(float(model.actor.physique.guard.worst()),.006,label+" elbows")
				var head := model.sk.get_bone_global_pose(model.sk.find_bone("Head"))*Vector3(0,.09,0)
				var a: Vector3 = swing.tool.position/model.actor.physique.size
				var axis: Vector3 = swing.tool.basis.y/model.actor.physique.size
				_check_line(model,a-axis*.057,a+axis*.76,head,label)
