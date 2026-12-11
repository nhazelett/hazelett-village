extends "res://tests/network/move_capture.gd"
## C2 round 2: the two-hand chop and mine swings on a plain yard.
## xvfb-run godot --path game --write-movie <dir>/f.png --fixed-fps 30 res://tests/network/swing_sheet.tscn -- <stone_axe|stone_pick> [angle_deg]
const Feel = preload("res://world/feel.gd")
var tool := "stone_axe"
var angle := 35.0
var clock := 0.0
var swung := 0

func _ready() -> void:
	super._ready()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		tool = args[0]
	if args.size() > 1:
		angle = float(args[1])
	label.visible = false
	set_process(false)
	body.position = Vector3(0, 0.9, 0)
	body.rotation.y = 0.0
	var a := deg_to_rad(angle)
	var far := float(args[2]) if args.size() > 2 else 3.6
	lens.position = Vector3(sin(a) * far, 1.3, -cos(a) * far - 0.6)
	lens.look_at(Vector3(0, 1.05, -0.6))
	var post := MeshInstance3D.new()
	var shape: PrimitiveMesh = CylinderMesh.new() if tool == "stone_axe" else SphereMesh.new()
	if shape is CylinderMesh:
		shape.top_radius = 0.3
		shape.bottom_radius = 0.34
		shape.height = 4.0
		post.position = Vector3(0, 2.0, -1.4)
	else:
		shape.radius = 0.5
		shape.height = 0.8
		post.position = Vector3(0, 0.3, -1.25)
	post.mesh = shape
	add_child(post)

func _physics_process(delta: float) -> void:
	clock += delta
	body.velocity = Vector3.ZERO
	visual.update_motion(Vector3.ZERO, true, delta)
	if swung < 2 and clock > 0.4 + swung * 1.0:
		var contact: float = body.play_gather(tool, Vector3(0, 0.9, -1.4))
		get_tree().create_timer(contact).timeout.connect(func(): visual.hit_stop(0.1))
		swung += 1
	if clock > 3.6:
		get_tree().quit()
