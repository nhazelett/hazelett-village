extends GutTest

const Musician = preload("res://world/evening/musician.gd")
const Human = preload("res://characters/meshy_humanoid.gd")


func test_band_clothes_follow_the_rotated_plank_only_while_seated() -> void:
	for id in ["bramble", "clem"]:
		var actor := Musician.new()
		add_child_autofree(actor)
		actor.position = Vector3(3, 0, -4)
		actor.rotation.y = -1.82
		actor.bench = Musician.Props.kit(actor, "bench", Vector3.ZERO)
		actor.setup(id)
		actor.playing = true
		actor.model._process(.1)
		var wood := actor.bench.mesh.get_aabb().end
		var edge := actor.bench.to_global(Vector3(0, wood.y, wood.z))
		var material := actor.model._outfit.material_override as ShaderMaterial
		assert_not_null(material)
		assert_eq(material.shader, preload("res://characters/seat_contact.gdshader"))
		assert_almost_eq(material.get_shader_parameter("edge"), edge, Vector3.ONE * .001)
		assert_almost_eq(material.get_shader_parameter("forward"), actor.global_basis.z, Vector3.ONE * .001)
		assert_between(actor._joint("Hips").y - wood.y, 0.0, .05, id)
		actor.riding = true
		actor.set_pose(1)
		assert_null(actor.model._outfit.material_override)
		actor.riding = false
		actor.seated = false
		actor.set_pose(2)
		assert_null(actor.model._outfit.material_override)


func test_mayor_sits_on_center_of_log_and_fingers_clear_lip() -> void:
	var bench := Human.Model.fit_width(preload("res://art/meshy/decor/log_bench.glb"), 1.6)
	add_child_autofree(bench)
	bench.position = Vector3(-2.86, .15, 3.17)
	bench.rotation.y = 2.4
	var edge := Human.seat_edge(bench)
	assert_between(edge.y, .56, .57, "Below the raised log ends")
	assert_between(edge.z, .25, .27)
	var mayor := Human.new()
	add_child_autofree(mayor)
	mayor.transform = bench.transform
	mayor.setup("res://art/meshy/characters/mayor.glb", 1.8)
	mayor.play(&"Sit")
	mayor.seat_y = bench.to_global(edge).y
	mayor.seat_depth = edge.z
	var gap := INF
	for frame in 60:
		mayor._process(1.0 / 30)
		for side in ["Right", "Left"]:
			for point in mayor.guard.arm_points(side).slice(4):
				var offset := bench.to_local(mayor.skeleton.to_global(point)) - edge
				gap = minf(gap, maxf(offset.y, offset.z))
	assert_gt(gap, 0.0, "Both hands stay above or in front of the log")
	assert_not_null(mayor._outfit.material_override)
	mayor.play(&"Walk")
	mayor._process(.1)
	assert_eq(mayor._pivot.position, Vector3.ZERO)
	assert_null(mayor._outfit.material_override)
