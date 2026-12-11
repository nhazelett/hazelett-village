extends Node3D
## C1 movement clip: walk, jog, sprint, turn, sidestep, roll on a plain yard.
## xvfb-run godot --path game --write-movie <dir>/f.png --fixed-fps 30 res://tests/network/move_capture.tscn
const Movement = preload("res://world/movement.gd")
const Slots = preload("res://network/player_slots.gd")
var body: CharacterBody3D
var visual: Node3D
var lens := Camera3D.new()
var t := 0.0
var speed := 0.0
var heading := 0.0
var label := Label.new()
# [until second, speed m/s, turn rad/s, action, caption]
const SCRIPT := [
	[1.5, 0.0, 0.0, "", "Idle"], [4.0, 1.5, 0.0, "", "Walk"], [6.5, Movement.WALK, 0.0, "", "Jog (default)"],
	[9.0, Movement.RUN, 0.0, "", "Sprint (Shift)"], [10.0, 0.0, 0.0, "", "Stop"], [11.6, 0.0, 4.0, "", "Turn on the spot"],
	[12.5, 0.0, 0.0, "", ""], [13.4, 0.0, 0.0, "sidestep", "Sidestep"], [14.4, 0.0, 0.0, "", ""],
	[15.6, Movement.WALK, 0.0, "roll", "Roll (Shift + dodge)"], [17.0, Movement.WALK, 0.0, "", "Jog"], [18.0, 0.0, 0.0, "", ""]]
var _step := -1

func _ready() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#6b7d4a")
	plane.material = mat
	ground.mesh = plane
	add_child(ground)
	var grid := MeshInstance3D.new()
	add_child(grid)
	for i in 40:
		var post := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(.08, .5, .08)
		post.mesh = box
		post.position = Vector3(-20 + i * 2.0, .25, -2.5)
		add_child(post)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#a9c3d6")
	env.environment.ambient_light_color = Color("#c9d6e0")
	env.environment.ambient_light_energy = 0.9
	add_child(env)
	body = load("res://world/player.tscn").instantiate()
	body.configure({"slot": 1, "peer": 99, "display_name": "Nick", "color": Slots.color_for(1).to_html(false), "start": Vector3(-14, 0.9, 0), "yaw": -PI / 2})
	add_child(body)
	body.set_physics_process(false)
	body.set_process(false)
	visual = body.get_node("Settler")
	add_child(lens)
	lens.fov = 45
	lens.make_current()
	label.position = Vector2(30, 24)
	label.add_theme_font_size_override("font_size", 34)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(label)

func _process(delta: float) -> void:
	t += delta
	var i := 0
	while i < SCRIPT.size() - 1 and t > SCRIPT[i][0]:
		i += 1
	var row: Array = SCRIPT[i]
	if i != _step:
		_step = i
		if row[4] != "":
			label.text = row[4]
		if row[3] == "sidestep":
			visual.play_action(&"move/Sidestep", 0.5)
		elif row[3] == "roll":
			visual.play_action(&"move/Roll", 0.9)
	var target: float = row[1]
	if row[3] == "sidestep" and t < SCRIPT[i - 1][0] + 0.32:
		body.position += Vector3(0, 0, 1.8 / 0.32) * delta
	if row[3] == "roll" and t < SCRIPT[i - 1][0] + 0.55:
		target = 3.6 / 0.55
	speed = move_toward(speed, target, 30.0 * delta)
	body.rotation.y += float(row[2]) * delta
	var forward := Vector3.FORWARD.rotated(Vector3.UP, body.rotation.y)
	if row[2] == 0.0 and absf(angle_difference(body.rotation.y, -PI / 2)) > 0.01 and t > 11.6:
		body.rotation.y = lerp_angle(body.rotation.y, -PI / 2, 1.0 - exp(-10 * delta))
	body.position += forward * speed * delta
	visual.update_motion(forward * speed, true, delta)
	lens.position = body.position + Vector3(1.2, 1.5, 6.5)
	lens.look_at(body.position + Vector3(0, .2, 0))
	if t > SCRIPT[-1][0]:
		get_tree().quit()
