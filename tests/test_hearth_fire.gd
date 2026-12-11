extends GutTest
## A23: the Hearth fire is soft shader flame sheets over a glowing ember bed,
## with smoke and embers, instead of solid cone meshes.

func test_fire_is_shader_flames_with_coals_and_smoke() -> void:
	var fire: Node3D = load("res://world/campfire.tscn").instantiate()
	add_child_autofree(fire)
	var flames: Array = fire.flames
	assert_gt(flames.size(), 4, "several flame sheets")
	for flame: MeshInstance3D in flames:
		assert_true(flame.mesh is QuadMesh, "flame is a flat sheet")
		var mat := flame.material_override as ShaderMaterial
		assert_not_null(mat, "flame uses the flame shader")
		assert_eq(mat.shader.resource_path, "res://world/fire/flame.gdshader")
	var seeds := {}
	for flame: MeshInstance3D in flames:
		seeds[(flame.material_override as ShaderMaterial).get_shader_parameter("seed")] = true
	assert_eq(seeds.size(), flames.size(), "every sheet flickers differently")
	assert_not_null(fire.get_node_or_null("Fire/Coals"), "glowing ember bed")
	assert_not_null(fire.get_node_or_null("Fire/Smoke"), "smoke column")
	assert_not_null(fire.get_node_or_null("Fire/Embers"), "drifting embers")


func test_flames_shrink_when_the_fire_is_low() -> void:
	var fire: Node3D = load("res://world/campfire.tscn").instantiate()
	add_child_autofree(fire)
	fire.fire_strength = 1.2
	fire._process(.016)
	var tall: float = fire.flames[0].scale.y
	fire.fire_strength = .33
	fire._process(.016)
	assert_lt(fire.flames[0].scale.y, tall * .5, "a low fire has short flames")
