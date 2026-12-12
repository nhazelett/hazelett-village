extends Node3D
func _ready() -> void:
	run.call_deferred()

func run() -> void:
	var panel := preload("res://ui/front_panels.gd").new()
	add_child(panel)
	panel.open_settings()
	panel.open_controls()
	for i in 6:
		await RenderingServer.frame_post_draw
	var file := OS.get_environment("HV_PORCH").path_join("s1_proof.png")
	if get_viewport().get_texture().get_image().save_png(file)==OK:
		print("CAPTURE OK")
	get_tree().quit()
