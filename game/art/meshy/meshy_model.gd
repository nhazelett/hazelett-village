extends RefCounted
## The Meshy GLBs each have one textured mesh. Fit the original geometry around
## a ground-level pivot; leave the skeleton, bone lengths and skin together.
static func fit(scene: PackedScene, height_m: float) -> Node3D:
	var pivot := Node3D.new()
	var asset := scene.instantiate() as Node3D
	pivot.add_child(asset)
	var view := asset.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var transform_to_root := Transform3D.IDENTITY
	var node: Node3D = view
	while node != pivot:
		transform_to_root = node.transform * transform_to_root
		node = node.get_parent_node_3d()
	var bounds := transform_to_root * view.mesh.get_aabb()
	var factor := height_m / bounds.size.y
	asset.scale *= factor
	asset.position -= Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z) * factor
	return pivot



## Same as fit(), but scales so the model's widest ground footprint is width_m.
static func fit_width(scene: PackedScene, width_m: float) -> Node3D:
	var pivot := fit(scene, 1.0)
	var asset := pivot.get_child(0) as Node3D
	var view := asset.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var to_pivot := Transform3D.IDENTITY
	var node: Node3D = view
	while node != pivot:
		to_pivot = node.transform * to_pivot
		node = node.get_parent_node_3d()
	var bounds := to_pivot * view.mesh.get_aabb()
	var factor := width_m / maxf(bounds.size.x, bounds.size.z)
	asset.scale *= factor
	asset.position *= factor
	return pivot
