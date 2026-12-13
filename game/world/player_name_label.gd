extends Label3D
## The camera moves closer indoors. Keep the same upper size as a player
## viewed from the usual four metres, without enlarging distant names.
const NORMAL_DEPTH := 4.0

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not is_visible_in_tree():
		return
	var view := camera.get_camera_transform()
	var depth := (view.origin - global_position).dot(view.basis.z)
	var factor := clampf(depth / NORMAL_DEPTH, 0.01, 1.0)
	if not is_equal_approx(scale.x, factor):
		scale = Vector3.ONE * factor
