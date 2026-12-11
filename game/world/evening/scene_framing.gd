extends RefCounted

const Ground = preload("res://world/ground.gd")

static func read_seconds(words: String) -> float:
	return maxf(2.0,words.length()/15.0)

static func frame(camera: Camera3D, target: Vector3, offset: Vector3) -> void:
	var space := camera.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = .30
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = sphere
	clearance.collision_mask = 7
	for rise: float in [0.0,2.0,4.0]:
		for yaw: float in [0.0,.45,-.45,.9,-.9,PI]:
			var eye := target+offset.rotated(Vector3.UP,yaw)+Vector3.UP*rise
			eye.y = maxf(eye.y,Ground.height_at(eye.x,eye.z)+.55)
			var sight := PhysicsRayQueryParameters3D.create(target,eye,5)
			sight.hit_from_inside = true
			var wall := space.intersect_ray(sight)
			if not wall.is_empty() and wall.normal != Vector3.ZERO:
				eye = wall.position+wall.normal*.36
			if eye.distance_squared_to(target)<4.84:
				continue
			clearance.transform.origin = eye
			if space.intersect_shape(clearance,1).is_empty():
				camera.global_position = eye
				camera.look_at(target)
				return
	# Keep the last clear camera if a new position is fully boxed in.
	if camera.global_position.distance_squared_to(target)>.01:
		camera.look_at(target)
