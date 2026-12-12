extends RefCounted
## Measure the actual skinned soles and seat, including boot toes and the
## cloth under the pelvis. Bind indices in this GLB are named, not numbered.
static func support(view: MeshInstance3D) -> Vector3:
	var sk := view.get_parent() as Skeleton3D
	var skin := view.skin
	var transforms: Array[Transform3D] = []
	for b in skin.get_bind_count():
		var bone := sk.find_bone(skin.get_bind_name(b))
		transforms.append(sk.get_bone_global_pose(bone)*skin.get_bind_pose(b))
	var lowest := Vector3(INF,INF,INF)
	for surface in view.mesh.get_surface_count():
		if view.mesh.surface_get_material(surface).resource_name != "LeatherAndLinen":
			continue
		var data := view.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var stride := int(joints.size()/points.size())
		for i in points.size():
			var point := points[i]
			if point.y>.13 and point.y<.78:
				continue
			var p := Vector3.ZERO
			for j in range(i*stride,(i+1)*stride):
				p += (transforms[joints[j]]*point)*weights[j]
			if point.y>.77:
				if p.z < .245:
					lowest.z = minf(lowest.z,p.y)
			elif point.x>0:
				lowest.x = minf(lowest.x,p.y)
			else:
				lowest.y = minf(lowest.y,p.y)
	return lowest


## Boots are unchanged by the five controls. Cache their weighted support
## vertices once so live locomotion never reads surfaces back from the GPU.
static var soles := {}
static func floor_y(sk: Skeleton3D, view: MeshInstance3D) -> float:
	if soles.is_empty():
		var skin := view.skin
		for i in view.mesh.get_surface_count():
			if view.mesh.surface_get_material(i).resource_name != "LeatherAndLinen":
				continue
			var data := view.mesh.surface_get_arrays(i)
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var joints: PackedInt32Array = data[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
			var stride := int(joints.size()/vertices.size())
			for j in vertices.size():
				if vertices[j].y>.043:
					continue
				var best := j*stride
				for k in range(best+1,best+stride):
					if weights[k]>weights[best]:
						best = k
				var bone := sk.find_bone(skin.get_bind_name(joints[best]))
				if not soles.has(bone):
					soles[bone] = PackedVector3Array()
				soles[bone].append(skin.get_bind_pose(joints[best])*vertices[j])
	var low := INF
	for bone in soles:
		var transform := sk.get_bone_global_pose(bone)
		for point: Vector3 in soles[bone]:
			low = minf(low,(transform*point).y)
	return low
