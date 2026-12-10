extends RefCounted
const Ground = preload("res://world/ground.gd")

static func read_seconds(words: String) -> float:
	return maxf(2.0,words.length()/15.0)

static func frame(camera: Camera3D,target: Vector3,offset: Vector3) -> void:
	var space := camera.get_world_3d().direct_space_state
	var clearance := SphereShape3D.new()
	clearance.radius = .3
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = clearance
	probe.collision_mask = 7
	for yaw: float in [0,.55,-.55,1.1,-1.1,PI]:
		var eye := target+offset.rotated(Vector3.UP,yaw)
		eye.y = maxf(eye.y,Ground.height_at(eye.x,eye.z)+.55)
		var sight := PhysicsRayQueryParameters3D.create(target,eye,5)
		var wall := space.intersect_ray(sight)
		if not wall.is_empty():
			eye = wall.position+wall.normal*.36
		if eye.distance_to(target)<2.2:
			continue
		probe.transform.origin = eye
		if space.intersect_shape(probe,1).is_empty():
			camera.global_position = eye
			camera.look_at(target)
			return
	camera.global_position = target+Vector3(.1,4.5,.1)
	camera.look_at(target)
