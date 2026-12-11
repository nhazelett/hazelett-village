extends "res://tests/network/move_capture.gd"
## Feel lab picture: the F7 panel over the practice yard (Feel page, then Moves).
## xvfb-run godot --path game res://tests/network/feel_lab_capture.tscn -- <out dir>
var lab = preload("res://ui/feel_lab.gd").new()
var frames := 0

func _ready() -> void:
	super._ready()
	body.add_to_group("local_player")
	add_child(lab)
	lab.toggle(true)
	preload("res://world/feel.gd").set_value("sidestep", "metres", 2.4)
	lab.refresh()

func _process(delta: float) -> void:
	super._process(delta)
	frames += 1
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	if frames == 90:
		get_viewport().get_texture().get_image().save_png(out.path_join("feel-lab.png"))
		lab._show_page(false)
		lab.pick("roll", 1)
	if frames == 140:
		get_viewport().get_texture().get_image().save_png(out.path_join("feel-lab-moves.png"))
		get_tree().quit()
