extends SceneTree

# Runs the production menu in one isolated source-project process.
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
	for method in ["steamInitEx", "loggedOn", "getSteamID", "getPersonaName", "initRelayNetworkAccess", "run_callbacks",
			"createListenSocketP2P", "connectP2P", "hasFriend", "acceptConnection", "closeConnection",
			"createLobby", "joinLobby", "leaveLobby", "setLobbyData", "getLobbyData", "requestLobbyData",
			"getLobbyOwner", "getFriendByIndex", "getFriendCount", "getFriendGamePlayed", "getNumLobbyMembers",
			"getLobbyMemberByIndex", "getLobbyMemberData", "setLobbyMemberData", "activateGameOverlayInviteDialog",
			"getFriendRichPresence", "isOverlayEnabled", "getLaunchCommandLine", "setRichPresence", "clearRichPresence", "setLobbyJoinable", "closeListenSocket", "sendMessageToConnection", "receiveMessagesOnConnection", "getConnectionRealTimeStatus"]:
		if not sdk.has_method(method):
			push_error("Pinned GodotSteam is missing " + method)
			quit(1)
			return
	for callback in ["network_connection_status_changed", "join_requested", "join_game_requested",
			"lobby_created", "lobby_joined", "lobby_data_update"]:
		if not sdk.has_signal(callback):
			push_error("Missing Steam callback " + callback)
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
	if scene.panels.page!="card":
		push_error("First play must offer the player card")
		quit(1)
		return
	scene.panels.apply_card.pressed.emit()
	if not scene.get_node("World").visible or not scene.multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		push_error("Local host did not start after Steam was unavailable.")
		quit(1)
		return
	scene.get_node("%Leave").pressed.emit()
	print("PASS: native GodotSteam socket API present; online host and join show the sign-in message; local host opens and closes in the same process.")
	quit(0)
