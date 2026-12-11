extends CanvasLayer
## F8 "report a problem" (process improvement, Nick 2026-12-11).
## Press F8 anywhere: the screen is captured first, then a small box asks
## "What looks wrong?". Saving writes user://reports/<stamp>/ with
## screenshot.png, note.txt, log.txt (the tail of this copy's log) and
## info.json (version, player, position, scene). Claude reads these from
## Nick's PC to see exactly what he saw.

const KEY := KEY_F8
const LOG_LINES := 600

var panel := PanelContainer.new()
var note := TextEdit.new()
var status := Label.new()
var _shot: Image
var _mouse := Input.MOUSE_MODE_VISIBLE
var _paused_body: Node = null


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel.visible = false
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(520, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.1, 0.08, 0.94)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Report a problem"
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
	var hint := Label.new()
	hint.text = "What looks wrong? A few words is plenty. A screenshot is already saved."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(hint)
	note.custom_minimum_size = Vector2(480, 110)
	note.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(note)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(close)
	row.add_child(cancel)
	var save := Button.new()
	save.text = "Save report"
	save.pressed.connect(func(): save_report(note.text))
	row.add_child(save)
	status.visible = false
	status.add_theme_font_size_override("font_size", 20)
	status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	status.position.y = 40
	add_child(status)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY:
		get_viewport().set_input_as_handled()
		if panel.visible:
			close()
		else:
			open()
	elif panel.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func open() -> void:
	# Capture before the box covers anything.
	_shot = null if DisplayServer.get_name() == "headless" else get_viewport().get_texture().get_image()
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_paused_body = get_tree().get_first_node_in_group("local_player")
	if _paused_body and _paused_body.get("controls_enabled") == true:
		_paused_body.controls_enabled = false
	else:
		_paused_body = null
	note.text = ""
	panel.visible = true
	note.grab_focus.call_deferred()


func close() -> void:
	panel.visible = false
	if _paused_body and is_instance_valid(_paused_body):
		_paused_body.controls_enabled = true
	_paused_body = null
	Input.mouse_mode = _mouse


## Writes the report and returns its folder (absolute path), or "" on failure.
func save_report(text: String) -> String:
	var now := Time.get_unix_time_from_system()
	var stamp := Time.get_datetime_string_from_unix_time(int(now)).replace(":", "-")
	var dir := ProjectSettings.globalize_path("user://reports").path_join("%s-%03d" % [stamp, int(fmod(now, 1.0) * 1000)])
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		_flash("Couldn't save the report.")
		close()
		return ""
	if _shot and not _shot.is_empty():
		_shot.save_png(dir.path_join("screenshot.png"))
	_write(dir.path_join("note.txt"), text.strip_edges())
	_write(dir.path_join("log.txt"), _log_tail())
	_write(dir.path_join("info.json"), JSON.stringify(_info(text), "\t"))
	if has_node("/root/SessionLog"):
		get_node("/root/SessionLog").sink.write_line("INFO", "PROBLEM_REPORT %s note=%s" % [dir, JSON.stringify(text.strip_edges())])
	close()
	_flash("Report saved. Thanks!")
	return dir


func _info(text: String) -> Dictionary:
	var info := {
		"version": ProjectSettings.get_setting("application/config/version"),
		"time_utc": Time.get_datetime_string_from_system(true),
		"note": text.strip_edges(),
		"scene": str(get_tree().current_scene.scene_file_path) if get_tree().current_scene else "",
	}
	if has_node("/root/SessionLog"):
		var log_node = get_node("/root/SessionLog")
		info["instance"] = log_node.arguments.instance if log_node.arguments else 0
		info["session"] = log_node.arguments.session if log_node.arguments else ""
		info["log_path"] = log_node.sink.path
	var body := get_tree().get_first_node_in_group("local_player")
	if body is Node3D:
		var p: Vector3 = body.global_position
		info["position"] = [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
		info["yaw"] = snappedf(body.global_rotation.y, 0.01)
		for key in ["display_name", "slot", "downed", "in_combat"]:
			var v = body.get(key)
			if v != null:
				info[key] = v
	return info


func _log_tail() -> String:
	if not has_node("/root/SessionLog"):
		return ""
	var path: String = get_node("/root/SessionLog").sink.path
	if path.is_empty() or not FileAccess.file_exists(path):
		return ""
	var lines := FileAccess.get_file_as_string(path).split("\n")
	return "\n".join(lines.slice(maxi(0, lines.size() - LOG_LINES)))


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)


func _flash(text: String) -> void:
	status.text = text
	status.visible = true
	get_tree().create_timer(2.5, true).timeout.connect(func(): status.visible = false)
