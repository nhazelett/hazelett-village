extends Node
## Stills of the Forge bench (F12) panel: a whole long blade and a mixed sword.
## HV_FORGE_SHOTS = output folder (default /tmp/forge_bench).

const Bench = preload("res://ui/forge_bench.gd")


func _ready() -> void:
	var out := OS.get_environment("HV_FORGE_SHOTS")
	if out == "":
		out = "/tmp/forge_bench"
	DirAccess.make_dir_recursive_absolute(out)
	var bg := ColorRect.new()
	bg.color = Color("#3b4a3f")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var bench := Bench.new()
	add_child(bench)
	bench.toggle(true)
	var picks := [{"whole": 150}, {"blade": 100, "guard": 45, "grip": 5, "pommel": 75}, {"whole": 1}]
	for i in picks.size():
		bench.select(picks[i])
		for f in 30:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/bench_%d.png" % [out, i])
	get_tree().quit()
