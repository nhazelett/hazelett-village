extends GutTest
const Practice = preload("res://persistence/practice_world.gd")

func test_practice_rejects_unlisted_paths() -> void:
	for id in ["", "../worlds/hazelett", "Clem/..", "user://worlds", "Hale.json", "Unknown"]:
		assert_eq(Practice.prepare(id),"")

func test_each_available_practice_opens_its_own_copy() -> void:
	for id in Practice.CASES:
		var source := "res://practice/"+str(id)+".json"
		if not FileAccess.file_exists(source):
			assert_eq(Practice.prepare(id),"")
			continue
		var a := Practice.prepare(id)
		var b := Practice.prepare(id)
		assert_ne(a,b)
		for path in [a,b]:
			assert_true(path.begins_with("user://practice/"+str(id)+"-"))
			assert_eq(FileAccess.get_sha256(path.path_join("world.json")),FileAccess.get_sha256(source))
