extends "res://tests/network/move_capture.gd"
## C2 preview: chop a trunk three times, then mine a rock three times, with
## the tool in hand, chips, freeze and the feel lab's timings.
## xvfb-run godot --path game --write-movie <dir>/f.png --fixed-fps 30 res://tests/network/gather_capture.tscn
const Effects = preload("res://world/gather_effects.gd")
const Feel = preload("res://world/feel.gd")
var trunk := MeshInstance3D.new()
var rock := MeshInstance3D.new()
var clock := 0.0
var next_swing := 0.6
var swings := 0

func _ready() -> void:
	super._ready()
	label.text = "Chop"
	body.position = Vector3(0, 0.9, 0)
	var log := CylinderMesh.new()
	log.top_radius = 0.28
	log.bottom_radius = 0.32
	log.height = 6.0
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("#6d4b33")
	log.material = bark
	trunk.mesh = log
	trunk.position = Vector3(-1.1, 3.0, 0)
	add_child(trunk)
	var stone := SphereMesh.new()
	stone.radius = 0.6
	stone.height = 0.9
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color("#8a8894")
	stone.material = grey
	rock.mesh = stone
	rock.position = Vector3(1.2, 0.35, 0)
	add_child(rock)
	lens.position = Vector3(0.2, 1.4, 3.6)
	lens.look_at(Vector3(0, 1.0, 0))
	lens.fov = 55

func _process(delta: float) -> void:
	clock += delta
	if clock < next_swing:
		return
	if swings >= 6:
		if clock > next_swing + 1.0:
			get_tree().quit()
		return
	var mining := swings >= 3
	label.text = "Mine (stone pick)" if mining else "Chop (stone axe)"
	var target: Vector3 = rock.position if mining else trunk.position
	target.y = 0
	var contact: float = body.play_gather("stone_pick" if mining else "stone_axe", target)
	var at: Vector3 = (rock.position + Vector3(-0.45, 0.2, 0)) if mining else Vector3(-0.85, 1.25, 0)
	get_tree().create_timer(contact).timeout.connect(func():
		Effects.chips(self, at, body.position - at, not mining, int(Feel.number("gather", "chips", 14)), swings == 6)
		visual.hit_stop(Feel.number("gather", "hitstop_seconds", 0.07)))
	swings += 1
	next_swing = clock + Feel.number("gather", "repeat_seconds", 1.0) + (0.6 if swings == 3 else 0.0)

func _physics_process(delta: float) -> void:
	visual.update_motion(Vector3.ZERO, true, delta)
