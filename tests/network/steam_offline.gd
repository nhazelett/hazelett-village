extends SceneTree

# Runs in the source project and from an external script against the actual Windows release.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var expected := OS.get_environment("HV_STEAM_PROBE_PROFILE").replace("\\", "/").simplify_path()
	var actual := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	if expected.is_empty() or not actual.begins_with(expected + "/"):
		push_error("Run the offline probe with an isolated profile.")
		quit(1)
		return
	if not Engine.has_singleton("Steam"):
		push_error("GodotSteam is missing from this build.")
		quit(1)
		return
	var sdk := Engine.get_singleton("Steam")
	for method in ["steamInitEx", "loggedOn", "getSteamID", "initRelayNetworkAccess", "run_callbacks",
			"createListenSocketP2P", "connectP2P", "hasFriend", "acceptConnection", "closeConnection",
			"closeListenSocket", "sendMessageToConnection", "receiveMessagesOnConnection", "getConnectionRealTimeStatus"]:
		if not sdk.has_method(method):
			push_error("Pinned GodotSteam is missing " + method)
			quit(1)
			return
	if not sdk.has_signal("network_connection_status_changed"):
		push_error("Missing Steam socket callback.")
		quit(1)
		return
	var scene := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var select: OptionButton = scene.get_node("%Transport")
	select.select(1)
	select.item_selected.emit(1)
	scene.get_node("%Host").pressed.emit()
	var status: Label = scene.get_node("%Status")
	if not status.text.begins_with("Open Steam, sign in") or not scene.get_node("Menu").visible:
		push_error("Expected an offline Steam client and a sign-in message. Got: " + status.text)
		quit(1)
		return
	scene.get_node("%Join").pressed.emit()
	if not status.text.begins_with("Open Steam, sign in") or select.disabled:
		push_error("Online join did not recover to the menu.")
		quit(1)
		return
	select.select(0)
	select.item_selected.emit(0)
	scene.get_node("%Host").pressed.emit()
	if not scene.get_node("World").visible or not scene.multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		push_error("Local host did not start after Steam was unavailable.")
		quit(1)
		return
	scene.get_node("%Leave").pressed.emit()
	var evidence := OS.get_environment("HV_STEAM_PROBE_RESULT")
	if not evidence.is_empty():
		var file := FileAccess.open(evidence, FileAccess.WRITE)
		file.store_line("Native Steam present; offline host and join recovered; local ENet host opened and closed.")
	print("PASS: native GodotSteam socket API present; online host and join show the sign-in message; local host opens and closes in the same process.")
	quit(0)
