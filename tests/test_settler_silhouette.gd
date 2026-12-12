extends GutTest
## Register bands on the unedited garment, then measure corresponding
## weighted vertices in the pose. This excludes arms from waist widths.
const Study = preload("res://characters/body_study.gd")


func test_silhouette_and_garment_overlap() -> void:
	var study := Study.new()
	add_child_autofree(study)
	var sizes := {}
	for id in Study.Body.LINEUP:
		study.actor.set_shape(Study.Body.LINEUP[id])
		for pose in [0,1]:
			study.show_pose(pose)
			var m := _measure(study)
			if pose == 0:
				sizes[id] = m
				print(id," torso widths (m) ",m)
	var ref: Dictionary = sizes.default
	assert_gte(sizes.big_belly.navel,ref.navel*1.30)
	assert_lte(sizes.tall_lean.shoulder,ref.shoulder*.90)
	assert_lt(sizes.tall_lean.sleeve,ref.sleeve)
	assert_lt(sizes.tall_lean.thigh,ref.thigh)
	var f: Dictionary = sizes.slight_feminine
	assert_gt(f.hip,f.navel*1.16)
	assert_gt(f.rib,f.navel*1.10)
	assert_lt(f.shoulder,ref.shoulder*.85)


func _measure(study: Study) -> Dictionary:
	var view: MeshInstance3D = study.actor.mesh
	var skin := view.skin
	var sk := study.sk
	var transforms: Array[Transform3D] = []
	for b in skin.get_bind_count():
		var bone := sk.find_bone(skin.get_bind_name(b))
		transforms.append(sk.get_bone_global_pose(bone)*skin.get_bind_pose(b))
	var pelvis := sk.get_bone_global_pose(sk.find_bone("Hips")).affine_inverse()
	var axes := []
	for side in ["Right","Left"]:
		var elbow := sk.get_bone_global_pose(sk.find_bone(side+"LowerArm")).origin
		var wrist := sk.get_bone_global_pose(sk.find_bone(side+"Hand")).origin
		axes.append((wrist-elbow).normalized())
	var ranges := {}
	var hems := [INF,INF,INF,INF,INF,INF,INF,INF]
	var pants := [-INF,-INF,-INF,-INF,-INF,-INF,-INF,-INF]
	var cuffs := [-INF,-INF]
	var forearms := [INF,INF]
	for surface in view.mesh.get_surface_count():
		var name := view.mesh.surface_get_material(surface).resource_name
		if name not in ["Tunic","Arms","LeatherAndLinen"]:
			continue
		var data := view.mesh.surface_get_arrays(surface)
		var original: PackedVector3Array = study.actor.original_mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var stride := int(joints.size()/original.size())
		for i in original.size():
			var q := original[i]
			var point := Vector3.ZERO
			for j in range(i*stride,(i+1)*stride):
				point += (transforms[joints[j]]*data[Mesh.ARRAY_VERTEX][i])*weights[j]
			var x := absf(q.x)
			var y := q.y
			var side := 1 if q.x>0 else 0
			if y>.88 and y<1.07:
				var sector := posmod(roundi(atan2(q.x,q.z+.035)*4./PI),8)
				var h := (pelvis*point).y
				if name=="Tunic":
					hems[sector] = minf(hems[sector],h)
				else:
					pants[sector] = maxf(pants[sector],h)
			if name=="Tunic" and x>.49:
				cuffs[side] = maxf(cuffs[side],point.dot(axes[side]))
			if name=="Arms" and x<.485:
				forearms[side] = minf(forearms[side],point.dot(axes[side]))
			var band := ""
			if name=="Tunic":
				if absf(y-1.1)<.025:
					band = "navel"
				elif absf(y-.96)<.04:
					band = "hip"
				elif absf(y-1.315)<.035:
					band = "rib"
				elif y>1.36 and x<.34:
					band = "shoulder"
				elif q.x>.39 and q.x<.44:
					band = "sleeve"
			elif name=="LeatherAndLinen" and q.x>0 and absf(y-.68)<.05:
				band = "thigh"
			if band!="":
				var bounds: Vector2 = ranges.get(band,Vector2(INF,-INF))
				ranges[band] = Vector2(minf(bounds.x,point.x),maxf(bounds.y,point.x))
	var label: String = str(study.actor.shape)+" "+Study.POSES[study.pose]
	for k in 8:
		assert_gt(pants[k]-hems[k],.005,label+" hem sector "+str(k))
	for k in 2:
		assert_gt(cuffs[k]-forearms[k],.012,label+" cuff "+str(k))
	var widths := {}
	for band in ranges:
		widths[band] = (ranges[band].y-ranges[band].x)*study.actor.physique.size
	return widths
