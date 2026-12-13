extends RefCounted
## Moves a body kit's joints with its blend shapes. Blend shapes only move the skin,
## so without this a short or wide body would bend at the default body's knees and
## shoulders. kit.json "bone_scale" holds, per shape, how much each bone's offset
## from its parent grows or shrinks (0.05 = 5% longer), keyed by the imported
## (humanoid profile) bone names.
## Call apply() after setting blend shape values, before animating.

static func apply(skeleton: Skeleton3D, mesh: MeshInstance3D, kit: Dictionary) -> void:
	var scales: Dictionary = kit.get("bone_scale", {})
	var neutral: Dictionary = skeleton.get_meta(&"bodykit_rest", {})
	if neutral.is_empty():
		for i in skeleton.get_bone_count():
			neutral[i] = skeleton.get_bone_rest(i).origin
		skeleton.set_meta(&"bodykit_rest", neutral)
		# Keep the imported skin as the reference; each body gets its own copy.
		skeleton.set_meta(&"bodykit_skin", mesh.skin)
		var old_rest := {}
		for i in skeleton.get_bone_count():
			old_rest[i] = skeleton.get_bone_global_rest(i)
		skeleton.set_meta(&"bodykit_global_rest", old_rest)
	var grow := {}
	for shape in scales:
		var index := mesh.find_blend_shape_by_name(shape)
		var weight := mesh.get_blend_shape_value(index) if index >= 0 else 0.0
		if weight == 0.0:
			continue
		for bone in scales[shape]:
			grow[bone] = grow.get(bone, 0.0) + weight * float(scales[shape][bone])
	for i in skeleton.get_bone_count():
		var rest := skeleton.get_bone_rest(i)
		rest.origin = neutral[i] * (1.0 + grow.get(skeleton.get_bone_name(i), 0.0))
		skeleton.set_bone_rest(i, rest)
		skeleton.set_bone_pose_position(i, rest.origin)
	# The skin's bind poses must follow the moved joints. Otherwise the bones drag
	# the already reshaped skin a second time.
	var source: Skin = skeleton.get_meta(&"bodykit_skin")
	var before: Dictionary = skeleton.get_meta(&"bodykit_global_rest")
	var skin := source.duplicate() as Skin
	for b in skin.get_bind_count():
		var i := skin.get_bind_bone(b)
		if i < 0:
			i = skeleton.find_bone(skin.get_bind_name(b))
		if i >= 0:
			skin.set_bind_pose(b, skeleton.get_bone_global_rest(i).affine_inverse() * before[i] * source.get_bind_pose(b))
	mesh.skin = skin

