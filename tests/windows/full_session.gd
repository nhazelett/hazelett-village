extends SceneTree
## Exercise the shipped main scene. Count the requested frames with all eight
## players present, so slow startup cannot consume the measurement window.
var first_frame := -1
var wanted := 0
var host: bool
var closing := false
var until := Time.get_ticks_msec() + 90000

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--roster-frames="):
			wanted = arg.get_slice("=",1).to_int()
	var net = root.get_node("NetTransport")
	host = root.get_node("SessionLog").arguments.instance == 1
	if not host:
		net.host_closed.connect(func(message): quit(0 if first_frame >= 0 and message == "Host closed the world." else 1))
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	while not closing and Time.get_ticks_msec() < until:
		await process_frame
		if net._bodies.size() == 8:
			if first_frame < 0:
				first_frame = Engine.get_process_frames()
			if host and Engine.get_process_frames()-first_frame >= wanted and net._cost_start_us > 0:
				var log_text := FileAccess.get_file_as_string(root.get_node("SessionLog").sink.path)
				if "Host cost players=8 " in log_text:
					closing = true
					await net.announce_close()
					net.leave()
					quit()
					return
		elif host and first_frame >= 0:
			printerr("Lost a member of the full roster")
			quit(1)
			return
	if not closing:
		printerr("Full-roster verification timed out")
		quit(1)
