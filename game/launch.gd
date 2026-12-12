extends Node

# Export templates disable command-line scene overrides. Route the one
# supported option before instantiating either scene, never an arbitrary path.
func _ready() -> void:
	var study := "--market-walk" in OS.get_cmdline_user_args()
	var path := "res://studies/market/walk.tscn" if study else "res://main.tscn"
	_start.call_deferred(path)

func _start(path: String) -> void:
	var tree := get_tree()
	var err := tree.change_scene_to_file(path)
	if err != OK:
		push_error("Cannot open %s: %s" % [path,error_string(err)])
		tree.quit(1)
