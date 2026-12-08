extends Node

var out: String
var slot: int
var initial := {}
var intermediate := {}
var phase := "ready"
var tick := 0
var jump_start := 0.0
var max_rise := 0.0
var walk_peak := 0.0
var run_peak := 0.0
var camera_delta := 0.0
@onready var root := get_parent()
@onready var bodies: Node = root.get_node("World/Players")

func _ready() -> void:
	out = OS.get_environment("HV_EVIDENCE")
	slot = SessionLog.arguments.instance
	if has("second-session"):
		phase = "restore"
	elif has("join-again"):
		phase = "rejoin"

func has(tag: String) -> bool:
	return FileAccess.file_exists(out.path_join(tag))

func record(tag: String, payload: Variant) -> void:
	var path := out.path_join("%s-%d.json" % [tag,slot])
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)
	SessionLog.sink.write_line("INFO", "Acceptance %s %s" % [tag,JSON.stringify(payload)])

func point(body: Node3D) -> Array:
	return [body.position.x, body.position.y, body.position.z, body.rotation.y]

func poses() -> Dictionary:
	var rows := {}
	for body in bodies.get_children():
		rows[body.stable_id] = point(body)
	return rows

func same(body: Node3D, pose: Array) -> bool:
	return body.position.distance_to(Vector3(pose[0],pose[1],pose[2])) < 0.09 and absf(angle_difference(body.rotation.y,pose[3])) < 0.06

func read_target(n: int) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(out.path_join("goal-%d.json" % n)))

func screenshot(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("%s-%d.png" % [label,slot]))

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func mouse(dx: float) -> void:
	var event := InputEventMouseMotion.new()
	event.screen_relative = Vector2(dx, 0)
	event.relative = event.screen_relative
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _process(_dt: float) -> void:
	if phase not in ["drive","fire","settle","agree"]:
		return
	for body in bodies.get_children():
		if body.slot != slot and body._blend > 0.0 and body._blend < 1.0 and body._from_position.distance_to(body._to_position) > 0.002:
			intermediate[str(body.slot)] = true

func _physics_process(_dt: float) -> void:
	var own = bodies.get_node_or_null("local-%d" % slot)
	if phase == "menu":
		if root.get_node("Menu").visible and root.get_node("%Status").text == "Host closed the world.":
			var label: Label = root.get_node("%Version")
			if label.is_visible_in_tree() and label.text == "v0.1.6":
				screenshot("menu")
				record("menu", [label.text,str(label.get_global_rect()),str(get_viewport().get_visible_rect())])
				phase = "done"
		return
	if not own:
		return
	match phase:
		"ready":
			if bodies.get_child_count() != 4 or not own.is_on_floor():
				return
			var colors := {}
			for body in bodies.get_children():
				if body.get_node("Name").text != "Player %d" % body.slot:
					return
				colors[body.get_node("Capsule").material_override.albedo_color.to_html()] = true
			if colors.size() == 4:
				initial = poses()
				record("ready",[get_window().title,str(get_window().get_position_with_decorations()),str(get_window().get_size_with_decorations()),colors,initial])
				phase = "start"
		"start":
			if has("go"):
				phase = "drive"
				jump_start = own.position.y
				var yaw: float = own.orbit.yaw
				mouse(32)
				camera_delta = absf(angle_difference(yaw,own.orbit.yaw))
		"drive":
			tick += 1
			if tick == 1: key(KEY_W,true)
			if tick == 10: key(KEY_SPACE,true)
			if tick == 13: key(KEY_SPACE,false)
			if tick == 25:
				key(KEY_W,false)
				key(KEY_S,true)
			if tick == 42:
				key(KEY_S,false)
				key(KEY_A,true)
			if tick == 56:
				key(KEY_A,false)
				key(KEY_SHIFT,true)
				key(KEY_D,true)
			if tick < 55:
				walk_peak = maxf(walk_peak,Vector2(own.velocity.x,own.velocity.z).length())
			elif tick > 58:
				run_peak = maxf(run_peak,Vector2(own.velocity.x,own.velocity.z).length())
			max_rise = maxf(max_rise,own.position.y-jump_start)
			if tick >= 91:
				key(KEY_D,false)
				key(KEY_SHIFT,false)
				if camera_delta < 0.02 or max_rise < 0.40 or walk_peak < 3.5 or run_peak < 6.0:
					record("failure", [camera_delta,max_rise,walk_peak,run_peak])
					phase = "done"
					return
				record("controls", [camera_delta,max_rise,walk_peak,run_peak])
				phase = "fire" if slot == 2 else "settle"
				tick = 0
		"fire":
			var pos := Vector2(own.position.x,own.position.z)
			if pos.length() > 1.85:
				var yaw := atan2(pos.x,pos.y)
				mouse(-angle_difference(own.orbit.yaw,yaw) / 0.0028)
				key(KEY_W,true)
			else:
				key(KEY_W,false)
				phase = "settle"
		"settle":
			tick += 1
			if tick > 30 and own.is_on_floor():
				record("goal",point(own))
				phase = "agree"
		"agree":
			for body in bodies.get_children():
				if not has("goal-%d.json" % body.slot) or not same(body,read_target(body.slot)):
					return
			if bodies.get_child_count() == 4 and intermediate.size() == 3:
				screenshot("fire")
				record("all-see-fire",[poses(),intermediate])
				phase = "leave"
		"leave":
			if bodies.get_child_count() == 3 and not bodies.has_node("local-3") and root.get_node("%Notice").text == "Player 3 left":
				record("left",poses())
				phase = "rejoin"
		"rejoin":
			var third = bodies.get_node_or_null("local-3")
			if bodies.get_child_count() == 4 and third and same(third, read_target(3)) and root.get_node("%Notice").text != "Player 3 left":
				record("returned",poses())
				phase = "done"
		"restore":
			if bodies.get_child_count() != 4 or not own.is_on_floor():
				return
			for body in bodies.get_children():
				if not same(body,read_target(body.slot)):
					return
			record("restored",poses())
			phase = "menu"
