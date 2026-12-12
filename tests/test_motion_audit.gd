extends GutTest

const Audit = preload("res://tests/network/animation_studio/motion_audit.gd")

class Guard extends RefCounted:
	func worst() -> float:
		return .013


func _fixture() -> Skeleton3D:
	var rig := Skeleton3D.new()
	add_child_autofree(rig)
	for name in ["hand_l", "RightHand", "ball_leaf_l", "RightFoot", "calf_r", "spine_03"]:
		rig.add_bone(name)
	return rig


# Deliberately mixed naming, indexed and named binds, and a partially
# calf-weighted sole. Ground contact must come from vertices, not joints.
func _skin(rig: Skeleton3D) -> void:
	var view := MeshInstance3D.new()
	rig.add_child(view)
	var skin := Skin.new()
	skin.add_named_bind("ball_leaf_l", Transform3D.IDENTITY)
	skin.add_bind(3, Transform3D.IDENTITY)
	skin.add_bind(4, Transform3D.IDENTITY)
	skin.add_bind(5, Transform3D.IDENTITY)
	var points := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for foot in 2:
		for p in [Vector3.ZERO, Vector3(.02, .04, 0), Vector3(0, .04, .08)]:
			points.append(p)
			bones.append_array([foot, 2, 0, 0])
			weights.append_array([.75, .25, 0, 0] if foot else [1, 0, 0, 0])
	for i in 24:
		var angle := TAU * i / 12.0
		points.append(Vector3(.2 * cos(angle), .9 if i < 12 else 1.2, .15 * sin(angle)))
		bones.append_array([3, 0, 0, 0])
		weights.append_array([1, 0, 0, 0])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_BONES] = bones
	data[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	view.mesh = mesh
	view.skin = skin
	view.skeleton = NodePath("..")


func test_shortest_angle_seek_and_unwrapped_loop() -> void:
	var rig := _fixture()
	var audit := Audit.new()
	audit.configure(rig, rig, "Wave")
	rig.set_bone_pose_rotation(0, Quaternion(Vector3.UP, deg_to_rad(179.0)))
	audit.sample(.94, 0.0)
	rig.set_bone_pose_rotation(0, Quaternion(Vector3.UP, deg_to_rad(-179.0)))
	audit.sample(.97, 0.0)
	assert_almost_eq(audit.summary().metrics.hand_jump_deg, 2.0, .02)
	rig.set_bone_pose_rotation(0, Quaternion.IDENTITY)
	audit.sample(1.0, 0.0) # Clip wrapped, playback clock did not.
	var result := audit.summary()
	assert_eq(result.flags.size(), 1)
	assert_eq(result.flags[0].code, "hand_jump_deg")
	assert_eq(result.flags[0].side, "Left")
	assert_eq(result.flags[0].severity, "error")
	assert_false(result.metrics.has("penetration_m"))
	for time in [.3, .3, .9]:
		rig.set_bone_pose_rotation(0, Quaternion(Vector3.UP, PI) * rig.get_bone_pose_rotation(0))
		audit.sample(time, 0.0)
	assert_eq(audit.summary().flags.size(), 1)
	audit.reset()
	assert_eq(audit.summary().samples, 0)
	assert_true(audit.summary().flags.is_empty())
	assert_eq(result.flags.size(), 1)


func test_world_space_plants_lift_and_reskin() -> void:
	var rig := _fixture()
	_skin(rig)
	rig.position.y = 3.0
	var audit := Audit.new()
	audit.configure(rig, rig, "Walk")
	audit.sample(0.0, 3.0)
	assert_eq(audit.summary().capabilities.sole_vertices, {"Left": 3, "Right": 3})
	rig.position.x = .06
	audit.sample(.05, 3.0)
	assert_almost_eq(audit.summary().metrics.planted_drift_m, .06, .001)
	rig.set_bone_pose_position(3, Vector3.UP * .20)
	audit.sample(.10, 3.0)
	audit.sample(.20, 3.0)
	assert_almost_eq(audit.summary().metrics.float_m, 0.0, .001)
	rig.set_bone_pose_position(2, Vector3.UP * .15)
	audit.sample(.25, 3.0)
	rig.position.x += .5 # Move in the air, then replant.
	audit.sample(.35, 3.0)
	assert_almost_eq(audit.summary().metrics.float_m, .15, .001)
	rig.set_bone_pose_position(2, Vector3.ZERO)
	rig.set_bone_pose_position(3, Vector3.DOWN * .08)
	audit.sample(.4, 3.0)
	assert_almost_eq(audit.summary().metrics.penetration_m, .06, .001)
	assert_almost_eq(audit.summary().metrics.planted_drift_m, .06, .001)
	assert_eq(audit.summary().flags.size(), 4) # Both feet slid, one float interval and one penetration.
	assert_eq(audit.summary().flags[2].time, .25)


func test_guard_targets_and_flag_intervals() -> void:
	var rig := _fixture()
	rig.position.x = 5.0
	var audit := Audit.new()
	audit.configure(rig, rig, "Play", Guard.new())
	for t in [0.0, .05, .10]:
		audit.sample(t, 0.0, {"Left": Vector3(5.03 + t, 0, 0)})
	var result := audit.summary()
	assert_eq(result.capabilities.intrusion_mode, "guard")
	assert_almost_eq(result.metrics.intrusion_m, .013, .0001)
	assert_eq(result.flags.size(), 2)
	assert_eq(result.flags[0].time, 0.0)
	assert_eq(result.flags[0].end_time, .10)
	assert_eq(result.flags[0].peak_time, .10)
	assert_almost_eq(result.flags[0].value, .13, .001)
	audit.sample(.15, 0.0)
	audit.sample(.20, 0.0, {"Left": {"actual": Vector3.ZERO, "target": Vector3.UP * .04},
		"Face": {"actual": Vector3.ONE, "target": Vector3.ONE + Vector3.UP * .02}})
	assert_eq(audit.summary().flags.size(), 4)
	assert_almost_eq(audit.summary().metrics.face_drift_m, .02, .001)
	assert_true(JSON.parse_string(JSON.stringify(audit.summary())) is Dictionary)


func test_imported_torso_proxy_follows_chest() -> void:
	var rig := _fixture()
	_skin(rig)
	var audit := Audit.new()
	audit.configure(rig, rig, "Idle")
	rig.set_bone_pose_position(0, Vector3(.55, 1.0, 0))
	audit.sample(0.0, 0.0)
	assert_eq(audit.summary().capabilities.intrusion_mode, "torso_proxy")
	assert_eq(audit.summary().metrics.intrusion_m, 0.0)
	rig.set_bone_pose_position(5, Vector3(.55, 0.0, 0))
	audit.sample(.033, 0.0)
	assert_gt(audit.summary().metrics.intrusion_m, .1)


func test_one_idle_foot_hovering_but_jump_is_expected() -> void:
	var rig := _fixture()
	_skin(rig)
	var audit := Audit.new()
	audit.configure(rig, rig, "Idle-loop")
	rig.set_bone_pose_position(2, Vector3.UP * .12)
	for i in 12:
		audit.sample(i / 30.0, 0.0)
	var result := audit.summary()
	assert_eq(result.flags.size(), 1)
	assert_eq(result.flags[0].side, "Left")
	assert_almost_eq(result.metrics.float_m, .12, .001)
	audit.configure(rig, rig, "Jump")
	rig.set_bone_pose_position(3, Vector3.UP * .16)
	for i in 12:
		audit.sample(i / 30.0, 0.0)
	assert_almost_eq(audit.summary().metrics.float_m, .12, .001)
	assert_true(audit.summary().flags.is_empty())
