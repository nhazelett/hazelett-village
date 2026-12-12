extends SceneTree
## Cut a hair piece for wearing under a hat: drop triangles above local y
## (args: in.glb out.glb y_cut [z_back]; z_back also drops a tail reaching behind it).
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src := args[0]; var dst := args[1]; var cut := float(args[2])
	var back := float(args[3]) if args.size() > 3 else -INF # also drop triangles reaching behind local z
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	doc.append_from_file(src, st)
	var scene := doc.generate_scene(st)
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var src_mesh := mi.mesh
		var out := ArrayMesh.new()
		for s in src_mesh.get_surface_count():
			var a := src_mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				var top := maxf(v[idx[t]].y, maxf(v[idx[t+1]].y, v[idx[t+2]].y))
				var rear := minf(v[idx[t]].z, minf(v[idx[t+1]].z, v[idx[t+2]].z))
				if top <= cut and rear >= back:
					keep.append(idx[t]); keep.append(idx[t+1]); keep.append(idx[t+2])
			a[Mesh.ARRAY_INDEX] = keep
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			out.surface_set_material(s, src_mesh.surface_get_material(s))
		mi.mesh = out
	var doc2 := GLTFDocument.new(); var st2 := GLTFState.new()
	doc2.append_from_scene(scene, st2)
	print("save ", doc2.write_to_filesystem(st2, dst))
	quit()
