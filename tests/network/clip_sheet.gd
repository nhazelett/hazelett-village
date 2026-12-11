extends "res://tests/network/move_capture.gd"
## Frame sheet of one clip: godot --path game res://tests/network/clip_sheet.tscn -- <clip> <out dir> <frames>
var shots := 0
var clip := ""
var out := ""
var count := 12
var wait := 0

func _ready() -> void:
	super._ready()
	var args := OS.get_cmdline_user_args()
	clip = args[0]
	out = args[1]
	count = int(args[2]) if args.size() > 2 else 12
	label.visible = false
	set_process(false)
	body.position = Vector3(0, 0.9, 0)
	body.rotation.y = -PI / 2
	lens.position = Vector3(0, 1.1, 4.2)
	lens.look_at(Vector3(0, 0.9, 0))
	visual.animation.play(StringName(clip))
	visual.animation.pause()

func _physics_process(_d: float) -> void:
	wait += 1
	var length: float = visual.animation.get_animation(clip).length
	if wait % 4 == 1:
		if shots >= count:
			get_tree().quit()
			return
		visual.animation.seek(length * shots / float(count - 1), true)
	elif wait % 4 == 0:
		var t := length * shots / float(count - 1)
		get_viewport().get_texture().get_image().save_png(out.path_join("%02d_%.2f.png" % [shots, t]))
		shots += 1
