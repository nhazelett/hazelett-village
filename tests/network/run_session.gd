extends SceneTree

var children: Array[int] = []
var output: String
var session: String


func _initialize() -> void:
	run.call_deferred()


func launch(slot: int) -> void:
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"res://tests/network/peer_probe.tscn", "--", "--instance=%d" % slot, "--autojoin", "--session=" + session])
	children.append(OS.create_process(OS.get_executable_path(), args))


func run() -> void:
	session = "2000-net-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_msec()]
	var target := OS.get_environment("HV_TEST_OUTPUT")
	if target.is_empty():
		target = ProjectSettings.globalize_path("user://network-tests")
	output = target.path_join(session)
	DirAccess.make_dir_recursive_absolute(output)
	OS.set_environment("HV_TEST_DIR", output)
	launch(2) # Client before host, and another client after a session is running.
	await create_timer(2.5).timeout
	launch(1)
	launch(3)
	await create_timer(1.5).timeout
	launch(4)
	var deadline := Time.get_ticks_msec() + 55000
	while Time.get_ticks_msec() < deadline:
		if children.all(func(pid: int) -> bool: return pid <= 0 or not OS.is_process_running(pid)):
			break
		await create_timer(0.2).timeout
	var passed := true
	for pid in children:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
			passed = false
		elif pid <= 0 or OS.get_process_exit_code(pid) != 0:
			passed = false
	for slot in range(1, 5):
		var log_name := "instance-%d.log" % slot
		var primary := OS.get_executable_path().get_base_dir().path_join("logs")
		for root_path in [primary, ProjectSettings.globalize_path("user://logs")]:
			var source := str(root_path).path_join(session).path_join(log_name)
			if FileAccess.file_exists(source):
				DirAccess.copy_absolute(source, output.path_join(log_name))
				break
		var done := FileAccess.file_exists(output.path_join("done-%d.json" % slot))
		var seen := FileAccess.file_exists(output.path_join("converged-%d.json" % slot))
		var log_text := FileAccess.get_file_as_string(output.path_join(log_name))
		var clean := not log_text.is_empty() and not log_text.contains("[ERROR]")
		if slot == 1:
			# A correction is expected only after all four real controllers have finished moving.
			var converged := log_text.find("Probe converged")
			var rejected := log_text.find("Rejected move")
			clean = clean and converged >= 0 and rejected > converged and log_text.contains("RPC correct_move send")
			for line in log_text.split("\n"):
				if line.contains("Rejected move") and not line.contains("Rejected move local-4 "):
					clean = false
		if slot == 4:
			clean = clean and log_text.contains("RPC correct_move receive")
		print("Player %d: converged=%s finished=%s clean_log=%s" % [slot, seen, done, clean])
		passed = passed and done and seen and clean
	print("Network verification files: ", output)
	quit(0 if passed else 1)
