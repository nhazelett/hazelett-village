extends SceneTree

const Slots = preload("res://network/player_slots.gd")
var player_count: int
var children: Array[int] = []
var output: String
var session: String


func _initialize() -> void:
	run.call_deferred()


func launch(slot: int, rejoin := false) -> void:
	var args := PackedStringArray(["--headless", "--max-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"res://tests/network/peer_probe.tscn", "--", "--instance=%d" % slot, "--autojoin", "--session=" + session])
	if OS.get_environment("HV_TEST_STEAM_WIRE") == "1" and slot == 4 and OS.get_environment("HV_VERIFY_RESTART") == "1":
		var separator := args.find("--")
		args.insert(separator, "+connect_lobby")
		args.insert(separator + 1, str(load("res://tests/network/mock_lobby_api.gd").LOBBY))
	if rejoin:
		args.append("--verify-rejoin")
	children.append(OS.create_process(OS.get_executable_path(), args))


func run() -> void:
	var requested := OS.get_environment("HV_TEST_PLAYERS")
	player_count = Slots.count() if requested.is_empty() else requested.to_int()
	# One test player leaves and another attempts an invalid move.
	if player_count < 3 or not Slots.contains_slot(player_count):
		push_error("Unsupported network test size: " + requested)
		quit(1)
		return
	OS.set_environment("HV_TEST_PLAYERS", str(player_count))
	session = "2000-net-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_msec()]
	var target := OS.get_environment("HV_TEST_OUTPUT")
	if target.is_empty():
		target = ProjectSettings.globalize_path("user://network-tests")
	output = target.path_join(session)
	DirAccess.make_dir_recursive_absolute(output)
	# Isolate the game processes from the developer's own world.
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
	var steam_wire := OS.get_environment("HV_TEST_STEAM_WIRE") == "1"
	var last_key := "local-%d" % player_count
	if steam_wire:
		var steam_fixture: Script = load("res://tests/network/mock_lobby_api.gd")
		last_key = str(steam_fixture.HOST_ID + player_count - 1)
		var guests := range(2, player_count + 1)
		if stage == "restart":
			guests.reverse()
		var order := [1] + guests
		print("Simulated Steam join order (%s): %s" % [stage, order])
		for n in order:
			launch(n)
			var limit := Time.get_ticks_msec() + 10000
			while not FileAccess.file_exists(round_dir.path_join("entered-%d.json" % n)) and Time.get_ticks_msec() < limit:
				await create_timer(0.1).timeout
	else:
		launch(2) # Verify the local client's before-host retry.
		await create_timer(2.5).timeout
		launch(1)
		for slot in range(3, player_count):
			launch(slot)
			await create_timer(0.2).timeout
		await create_timer(1.5).timeout
		launch(player_count)
	var deadline := Time.get_ticks_msec() + 85000
	var needs_rejoin := stage == "move"
	var exercise_seat_change := needs_rejoin and steam_wire and player_count < Slots.count()
	var launch_newcomer := exercise_seat_change
	var drop_slot := player_count - 1
	var remaining := range(1, player_count + 1)
	remaining.erase(drop_slot)
	while Time.get_ticks_msec() < deadline:
		if needs_rejoin and remaining.all(func(n: int) -> bool: return FileAccess.file_exists(round_dir.path_join("removed-%d.json" % n))):
			if launch_newcomer:
				# A new account takes the absent guest's seat. The original guest must
				# recover their character on a different free seat.
				launch(player_count + 1)
				launch_newcomer = false
			elif not exercise_seat_change or FileAccess.file_exists(round_dir.path_join("occupied-%d.json" % (player_count + 1))):
				launch(drop_slot, true)
				needs_rejoin = false
		if children.all(func(pid: int) -> bool: return pid <= 0 or not OS.is_process_running(pid)):
			break
		await create_timer(0.2).timeout
	var passed := not exercise_seat_change or FileAccess.file_exists(round_dir.path_join("distinct-seats-%d.json" % (player_count + 1)))
	for pid in children:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
			passed = false
		elif pid <= 0 or OS.get_process_exit_code(pid) != 0:
			passed = false
	for slot in range(1, player_count + 1):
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
		var clean := log_text.contains("game=v%s " % ProjectSettings.get_setting("application/config/version")) and not log_text.contains("[ERROR]")
		if stage == "move" and slot == 1:
			# A correction is expected only after all real controllers have finished moving.
			var converged := log_text.find("Probe converged")
			var rejected := log_text.find("Rejected move")
			clean = clean and converged >= 0 and rejected > converged and log_text.contains("RPC correct_move send")
			for line in log_text.split("\n"):
				if line.contains("Rejected move") and not line.contains("Rejected move %s " % last_key):
					clean = false
			if player_count == Slots.count() and not steam_wire:
				clean = check_host_cost(log_text, round_dir) and clean
		if stage == "move" and slot == player_count:
			clean = clean and log_text.contains("RPC correct_move receive")
		print("%s Player %d: %s=%s finished=%s clean_log=%s" % [stage, slot, check, seen, done, clean])
		var failure := round_dir.path_join("failure-%d.json" % slot)
		if FileAccess.file_exists(failure):
			print("Player %d failure: %s" % [slot, FileAccess.get_file_as_string(failure)])
			passed = false
		passed = passed and done and seen and clean
	return passed


func check_host_cost(log_text: String, round_dir: String) -> bool:
	var pattern := r"Host cost players=(\d+) seconds=([\d.]+) frames=(\d+) cpu_frame_peak_ms=([\d.]+) sent_bytes=(\d+) upload_bytes_s=([\d.]+)"
	var metric := RegEx.create_from_string(pattern).search(log_text)
	if not metric:
		return false
	print(metric.get_string())
	if OS.get_name() == "Linux":
		var measured := round_dir.path_join("host-cpu-1.json")
		if not FileAccess.file_exists(measured):
			return false
		print("Host process CPU: ", FileAccess.get_file_as_string(measured))
	return (metric.get_string(1).to_int() == player_count and metric.get_string(2).to_float() >= 10.0
		and metric.get_string(3).to_int() > 0 and metric.get_string(4).to_float() > 0
		and metric.get_string(5).to_int() > 0 and metric.get_string(6).to_float() > 0)
