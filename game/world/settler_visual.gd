extends Node3D

const Movement = preload("res://world/movement.gd")
const RUN_THRESHOLD := (Movement.WALK + Movement.RUN) * 0.5

@onready var animation: AnimationPlayer = $Model/AnimationPlayer
@onready var mesh: MeshInstance3D = $Model/Rig/Skeleton3D/SettlerMesh


func _ready() -> void:
	animation.play(&"Idle")


func tint_clothing(color: Color) -> void:
	for surface in mesh.mesh.get_surface_count():
		var shared := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if shared.resource_name == "Tunic":
			var cloth := shared.duplicate() as StandardMaterial3D
			cloth.albedo_color = color
			mesh.set_surface_override_material(surface, cloth)
			return


func update_motion(motion: Vector3, grounded: bool) -> void:
	var speed := Vector2(motion.x, motion.z).length()
	var next := &"Idle"
	if not grounded:
		next = &"Jump" if motion.y > 0.25 else &"Fall"
	elif speed > RUN_THRESHOLD:
		next = &"Run"
	elif speed > 0.18:
		next = &"Walk"
	if animation.assigned_animation != next:
		animation.play(next, 0.12)
	match next:
		&"Walk":
			animation.speed_scale = clampf(1.55 * speed / Movement.WALK, 0.8, 1.8)
		&"Run":
			animation.speed_scale = clampf(speed / Movement.RUN, 0.85, 1.2)
		&"Jump":
			animation.speed_scale = 2.0
		_:
			animation.speed_scale = 1.0
