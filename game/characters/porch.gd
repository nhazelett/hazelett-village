extends MeshInstance3D
## One shared skinned mesh, instance-local palette. The source rig stays in
## place for animation, contact tests, attachments and the regular creator.
const Look = preload("res://characters/appearance.gd")
const Surface = preload("res://characters/porch.gdshader")


func bind(view: MeshInstance3D) -> void:
	name = "PorchSwing"
	mesh = preload("res://characters/porch_013.res")
	skin = view.skin
	skeleton = NodePath("..")
	extra_cull_margin = 1.8
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	view.get_parent().add_child(self)
	for i in mesh.get_surface_count():
		var surface := ShaderMaterial.new()
		surface.shader = Surface
		surface.set_shader_parameter("part",i)
		surface.set_shader_parameter("portrait",load("res://characters/oren_03.jpg"))
		set_surface_override_material(i,surface)


func palette(look: Dictionary) -> void:
	for i in mesh.get_surface_count():
		var surface := get_surface_override_material(i) as ShaderMaterial
		surface.set_shader_parameter("skin",Color(Look.SKIN[look.skin]))
		surface.set_shader_parameter("iris",Color(Look.EYES[look.eyes]))
		surface.set_shader_parameter("hair",Color(Look.HAIR[look.hair_color]))
