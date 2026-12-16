extends GutTest
const ForgeArt = preload("res://world/evening/forge_art.gd")

func test_smithy_and_ore_are_grounded_and_reused() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var house := ForgeArt.new().place(root,Vector3(31,0,13))
	var vein := ForgeArt.new().place(root,Vector3(37,0,14),true)
	assert_ne(house.mesh,vein.mesh)
	assert_eq(ForgeArt.new().place(root,Vector3.ZERO).mesh,house.mesh)
	assert_eq(ForgeArt.new().place(root,Vector3.ZERO,true).mesh,vein.mesh)
	for item in [house,vein]:
		assert_eq(item.mesh.get_surface_count(),1)
		assert_lt(item.get_aabb().position.y,0.0)
		assert_true(item.get_aabb().is_finite())
	assert_between(house.get_aabb().end.y,5.0,5.2)
	assert_between(vein.get_aabb().end.y,1.45,1.8)
	assert_lt(vein.get_aabb().size.x,3.2)
