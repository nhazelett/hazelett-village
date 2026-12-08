extends GutTest


func test_main_scene_loads() -> void:
	var main_scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	assert_true(load(main_scene_path) is PackedScene, "The configured startup scene should load.")
