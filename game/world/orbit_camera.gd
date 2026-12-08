extends Node3D

const LENGTH := 5.1
var yaw := 0.0
var pitch := -0.13
var arm := SpringArm3D.new()
var camera := Camera3D.new()


func setup(body: CharacterBody3D) -> void:
	top_level = true
	yaw = body.rotation.y + 0.43
	arm.spring_length = LENGTH
	arm.margin = 0.08
	arm.collision_mask = 1 | 4
	var sweep := SphereShape3D.new()
	sweep.radius = 0.25
	arm.shape = sweep
	arm.add_excluded_object(body.get_rid())
	add_child(arm)
	camera.near = 0.07
	camera.fov = 66.0
	arm.add_child(camera)
	camera.make_current()
	follow(body)


func rotate_view(motion: Vector2) -> void:
	yaw = wrapf(yaw - motion.x * 0.0028, -PI, PI)
	pitch = clampf(pitch - motion.y * 0.0028, -1.12, 0.54)


func follow(body: CharacterBody3D) -> void:
	# The pivot stays on the body so the camera sweep starts inside its clearance.
	global_position = body.global_position + Vector3.UP * 0.58
	rotation = Vector3(0, yaw, 0)
	arm.rotation.x = pitch
