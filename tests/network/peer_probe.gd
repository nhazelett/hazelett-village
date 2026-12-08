extends Node

# This scene adds an observer to the real main scene and drives its normal input actions.
const ACTIONS := ["walk_left", "walk_right", "walk_forward", "walk_back"]
var directory: String
var slot: int
var bodies: Node
var phase := "roster"
var frames := 0
var start_positions := {}
var jumped := false
var third_name: String
var fourth_target: Vector3
var deadline: int


func _enter_tree() -> void:
	var expected := OS.get_environment("HV_TEST_USER_ROOT").replace("\\", "/").simplify_path()
	var actual := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	if not expected.is_empty() and not actual.begins_with(expected + "/"):
		SessionLog.arguments.autojoin = false
		push_error("Test user directory is not isolated: " + actual)
		get_tree().quit(1)


func _ready() -> void:
	directory = OS.get_environment("HV_TEST_DIR")
	if OS.get_cmdline_user_args().has("--verify-rejoin"):
		phase = "rejoin"
	elif OS.get_environment("HV_VERIFY_RESTART") == "1":
		phase = "restore"
	slot = SessionLog.arguments.instance
	bodies = get_parent().get_node("World/Players")
	deadline = Time.get_ticks_msec() + 50000
	var location := FileAccess.open(directory.path_join("log-path-%d.txt" % slot), FileAccess.WRITE)
	location.store_string(SessionLog.sink.path)


func record(kind: String, data: Variant = true) -> void:
	var path := directory.path_join("%s-%d.json" % [kind, slot])
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)
	SessionLog.sink.write_line("INFO", "Probe %s %s" % [kind, JSON.stringify(data)])


func all_recorded(kind: String, slots: Array = [1, 2, 3, 4]) -> bool:
	for n in slots:
		if not FileAccess.file_exists(directory.path_join("%s-%d.json" % [kind, n])):
			return false
	return true


func positions() -> Dictionary:
	var result := {}
	for body in bodies.get_children():
		result[body.stable_id] = [body.position.x, body.position.y, body.position.z, body.rotation.y]
	return result


func screenshot(label: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(directory.path_join("%s-%d.png" % [label, slot]))


func _physics_process(_delta: float) -> void:
	if Time.get_ticks_msec() > deadline:
		record("failure", {"phase": phase, "seen": positions(), "notice": get_parent().get_node("%Notice").text})
		set_physics_process(false)
		get_tree().quit(1)
		return
	var own := bodies.get_node_or_null("local-%d" % slot) as CharacterBody3D
	match phase:
		"restore":
			if bodies.get_child_count() != 4 or not own or not own.is_on_floor():
				return
			for body in bodies.get_children():
				var path := directory.get_base_dir().path_join("move/target-%d.json" % body.slot)
				var target: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
				if body.position.distance_to(Vector3(target[0], target[1], target[2])) > 0.08 or absf(angle_difference(body.rotation.y, target[3])) > 0.05:
					return
			record("restored", positions())
			phase = "finish_restart"
		"finish_restart":
			if all_recorded("restored"):
				phase = "done"
				record("done", "verified restart")
				get_tree().quit()
		"roster":
			if bodies.get_child_count() == 4 and own and own.is_on_floor():
				for body in bodies.get_children():
					if body.get_multiplayer_authority() != body.peer_id or body.get_node("Name").text != body.player_name:
						return
					start_positions[body.stable_id] = body.position
				screenshot("before")
				third_name = bodies.get_node("local-3").player_name
				record("ready", positions())
				phase = "start"
		"start":
			if all_recorded("ready"):
				Input.action_press(ACTIONS[slot - 1])
				if slot == 4:
					Input.action_press("run")
				Input.action_press("jump")
				phase = "move"
		"move":
			frames += 1
			if frames == 2:
				Input.action_release("jump")
			jumped = jumped or own.position.y > start_positions[own.stable_id].y + 0.3
			if frames == 30:
				Input.action_release(ACTIONS[slot - 1])
				Input.action_release("run")
			if frames >= 65 and own.is_on_floor() and jumped:
				record("target", positions()[own.name])
				phase = "converge"
		"converge":
			if not all_recorded("target"):
				return
			for body in bodies.get_children():
				var path := directory.path_join("target-%d.json" % body.slot)
				var target: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
				var point := Vector3(target[0], target[1], target[2])
				if body.position.distance_to(point) > 0.08 or absf(angle_difference(body.rotation.y, target[3])) > 0.05:
					return
				if body.position.distance_to(start_positions[body.stable_id]) < 1.25:
					return
			if bodies.get_child_count() == 4:
				screenshot("after")
				record("converged", positions())
				fourth_target = bodies.get_node("local-4").position
				phase = "check_correction"
		"check_correction":
			if all_recorded("converged"):
				if slot == 4:
					own.position.x += 14.0
				phase = "corrected"
		"corrected":
			var distance: float = bodies.get_node("local-4").position.distance_to(fourth_target)
			if slot == 4:
				if distance < 0.08:
					record("corrected", positions()[own.name])
					phase = "drop"
			elif distance > 0.1:
				record("failure", "An unapproved move was displayed")
				get_tree().quit(1)
			elif all_recorded("corrected", [4]):
				phase = "drop"
		"drop":
			if all_recorded("converged"):
				if slot == 3:
					phase = "done"
					record("done", "dropping client")
					get_tree().quit()
				else:
					phase = "removed"
		"removed":
			if bodies.get_child_count() == 3 and not bodies.has_node("local-3") and get_parent().get_node("%Notice").text == third_name + " left":
				record("removed", positions())
				phase = "rejoin"
		"rejoin":
			var returned := bodies.get_node_or_null("local-3") as CharacterBody3D
			if not returned or bodies.get_child_count() != 4 or not get_parent().get_node("World").visible:
				return
			var target: Array = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("target-3.json")))
			if returned.position.distance_to(Vector3(target[0], target[1], target[2])) > 0.08 or absf(angle_difference(returned.rotation.y, target[3])) > 0.05:
				return
			if get_parent().get_node("%Notice").text == returned.player_name + " left":
				return
			record("rejoined", positions())
			phase = "close"
		"close":
			if slot == 1 and all_recorded("rejoined"):
				phase = "done"
				record("done", "closing host")
				get_parent().get_node("%Leave").pressed.emit()
				get_tree().quit()
			elif slot != 1 and get_parent().get_node("Menu").visible and get_parent().get_node("%Status").text == "Host closed the world.":
				phase = "done"
				record("done", "Host closed the world.")
				get_tree().quit()
