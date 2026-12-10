@tool
extends EditorScenePostImport

func _post_import(scene: Node) -> Object:
	for view: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		for surface in view.mesh.get_surface_count():
			var material := view.get_active_material(surface) as StandardMaterial3D
			if material:
				material.roughness = .9
				material.metallic = 0
	return scene
