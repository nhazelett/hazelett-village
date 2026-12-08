extends SceneTree

var children: Array[int] = []
var output: String
var session: String


func _initialize() -> void:
	run.call_deferred()


func launch(slot: int, rejoin := false) -> void:
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"res://tests/network/peer_probe.tscn", "--", "--instance=%d" % slot, "--autojoin", "--session=" + session])
	if rejoin:
		args.append("--verify-rejoin")
	children.append(OS.create_process(OS.get_executable_path(), args))


func run() -> void:
	session = "2000-net-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_msec()]
	var target := OS.get_environment("HV_TEST_OUTPUT")
	if target.is_empty():
		target = ProjectSettings.globalize_path("user://network-tests")
	output = target.path_join(session)
	DirAccess.make_dir_recursive_absolute(output)
	# Isolate the four processes from the developer's own world.
	var test_home := output.path_join("user-data")
	DirAccess.make_dir_recursive_absolute(test_home)
	OS.set_environment("APPDATA", test_home)
	OS.set_environment("XDG_DATA_HOME", test_home)
	OS.set_environment("HV_TEST_USER_ROOT", test_home)
	var passed := await run_round("move")
	if passed:
		passed = await run_round("restart")
	print("Network verification files: ", output)
	quit(0 if passed else 1)


func run_round(stage: String) -> bool:
	var round_dir := output.path_join(stage)
	DirAccess.make_dir_recursive_absolute(round_dir)
	OS.set_environment("HV_TEST_DIR", round_dir)
	OS.set_environment("HV_VERIFY_RESTART", "1" if stage == "restart" else "0")
	session += "-" + stage
	children.clear()
	launch(2) # Client before host, and another client after a session is running.
	await create_timer(2.5).timeout
	launch(1)
	launch(3)
	await create_timer(1.5).timeout
	launch(4)
	var deadline := Time.get_ticks_msec() + 55000
	var needs_rejoin := stage == "move"
	while Time.get_ticks_msec() < deadline:
		if needs_rejoin and [1, 2, 4].all(func(n: int) -> bool: return FileAccess.file_exists(round_dir.path_join("removed-%d.json" % n))):
			launch(3, true)
			needs_rejoin = false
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
		var marker := round_dir.path_join("log-path-%d.txt" % slot)
		if FileAccess.file_exists(marker):
			var path := FileAccess.get_file_as_string(marker)
			DirAccess.copy_absolute(path, round_dir.path_join(log_name))
		var done := FileAccess.file_exists(round_dir.path_join("done-%d.json" % slot))
		var check := "restored" if stage == "restart" else "converged"
		var seen := FileAccess.file_exists(round_dir.path_join("%s-%d.json" % [check, slot]))
		if stage == "move":
			seen = seen and FileAccess.file_exists(round_dir.path_join("rejoined-%d.json" % slot))
		var log_text := FileAccess.get_file_as_string(round_dir.path_join(log_name))
		var clean := not log_text.is_empty() and not log_text.contains("[ERROR]")
		if stage == "move" and slot == 1:
			# A correction is expected only after all four real controllers have finished moving.
			var converged := log_text.find("Probe converged")
			var rejected := log_text.find("Rejected move")
			clean = clean and converged >= 0 and rejected > converged and log_text.contains("RPC correct_move send")
			for line in log_text.split("\n"):
				if line.contains("Rejected move") and not line.contains("Rejected move local-4 "):
					clean = false
		if stage == "move" and slot == 4:
			clean = clean and log_text.contains("RPC correct_move receive")
		print("%s Player %d: %s=%s finished=%s clean_log=%s" % [stage, slot, check, seen, done, clean])
		passed = passed and done and seen and clean
	return passed
