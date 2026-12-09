extends GutTest

const Lobbies = preload("res://network/steam_lobbies.gd")
const Mock = preload("res://tests/network/mock_lobby_api.gd")
const Args = preload("res://logging/session_args.gd")

var api: Mock
var lobbies: Lobbies
var version: String
var listed := {}
var message := ""
var offers: Array[int] = []
var owners: Array[int] = []


func before_each():
	version = ProjectSettings.get_setting("application/config/version")
	api = Mock.new()
	api.directory = "user://lobby-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(api.directory)
	api.account = Mock.HOST_ID + 10
	api.friends = [Mock.HOST_ID, Mock.HOST_ID + 1, Mock.HOST_ID + 2, Mock.HOST_ID + 3]
	lobbies = Lobbies.new(api, NetTransport.STEAM_APP_ID, version)
	lobbies.worlds_found.connect(func(worlds, reason): listed = worlds; message = reason)
	lobbies.failed.connect(func(reason): message = reason)
	lobbies.notice.connect(func(reason): message = reason)
	lobbies.invited.connect(func(id): offers.append(id))
	lobbies.guest_ready.connect(func(id): owners.append(id))
	listed.clear()
	message = ""
	offers.clear()
	owners.clear()


func after_each():
	lobbies.reset()
	var dir := DirAccess.open(api.directory)
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(api.directory)


func advertise(id: int, host: int, family: String, build: String) -> void:
	api._write(id, "tags", {Lobbies.FAMILY_TAG: family, Lobbies.VERSION_TAG: build,
		Lobbies.HOST_TAG: str(host), Lobbies.NAME_TAG: "Nick's world"})
	api._write(id, "owner", {"id": str(host)})
	api.games[host] = {"id": NetTransport.STEAM_APP_ID, "lobby": id}
	api._write(host, "connect", {"value": "+connect_lobby %d" % id})


func test_host_publishes_private_family_metadata_invites_and_closes():
	lobbies.create("Nick")
	await get_tree().process_frame
	assert_eq(api.created_type, Lobbies.FRIENDS_ONLY)
	assert_eq(api.created_limit, Lobbies.Slots.count())
	assert_eq(api.getLobbyData(Mock.LOBBY, Lobbies.FAMILY_TAG), Lobbies.FAMILY)
	assert_eq(api.getLobbyData(Mock.LOBBY, Lobbies.VERSION_TAG), version)
	assert_eq(api.getLobbyData(Mock.LOBBY, Lobbies.NAME_TAG), "Nick's world")
	assert_eq(api.presence, "+connect_lobby %d" % Mock.LOBBY)
	lobbies.invite_friends()
	assert_eq(api.overlay, Mock.LOBBY)
	api.overlay_enabled = false
	lobbies.invite_friends()
	assert_string_contains(message, "Enable the Steam overlay")
	lobbies.reset()
	assert_eq(api.left_ids, [Mock.LOBBY])
	assert_eq(api.presence, "")


func test_browser_only_shows_current_family_worlds_advertised_by_friend_hosts():
	var id := Mock.LOBBY
	var host := Mock.HOST_ID
	advertise(id, host, Lobbies.FAMILY, version)
	advertise(id + 1, host + 1, "another-480-game", version)
	advertise(id + 2, host + 2, Lobbies.FAMILY, "old")
	advertise(id + 3, host + 3, Lobbies.FAMILY, version)
	api.games[host + 3].id = 12345
	advertise(id + 4, host + 4, Lobbies.FAMILY, version) # Nonfriend.
	lobbies.browse()
	await get_tree().process_frame
	assert_eq(listed, {id: "Nick's world"})
	api._write(host, "connect", {"value": ""}) # A guest in a lobby is not its host.
	lobbies.browse()
	await get_tree().process_frame
	assert_true(listed.is_empty())
	assert_string_contains(message, "Update your game")


func test_invites_and_direct_entry_reject_foreign_nonfriend_and_wrong_version():
	var id := Mock.LOBBY
	var host := Mock.HOST_ID
	advertise(id, host, "another-480-game", version)
	lobbies.enter(id)
	api.join_requested.emit(id, host)
	await get_tree().process_frame
	assert_true(api.joined_ids.is_empty())
	assert_true(offers.is_empty())
	advertise(id, host + 20, Lobbies.FAMILY, version)
	lobbies.enter(id)
	await get_tree().process_frame
	assert_eq(message, Lobbies.UNAVAILABLE)
	advertise(id, host, Lobbies.FAMILY, "old")
	lobbies.enter(id)
	api.join_game_requested.emit(host, "+connect_lobby %d" % id)
	await get_tree().process_frame
	assert_string_contains(message, "Update your game")
	assert_true(api.joined_ids.is_empty())
	assert_true(offers.is_empty())
	advertise(id, host, Lobbies.FAMILY, version)
	api.join_requested.emit(id, host + 20)
	api.join_game_requested.emit(host, "+connect_lobby 123junk")
	await get_tree().process_frame
	assert_true(offers.is_empty())


func test_entry_rechecks_owner_build_and_steam_capacity_result():
	var id := Mock.LOBBY
	var host := Mock.HOST_ID
	advertise(id, host, Lobbies.FAMILY, version)
	api._write(id, "owner", {"id": str(host + 1)})
	lobbies.enter(id)
	await get_tree().process_frame
	assert_eq(api.left_ids, [id])
	assert_true(owners.is_empty())
	advertise(id, host, Lobbies.FAMILY, version)
	lobbies.enter(id)
	lobbies._data(true, id, id)
	api.setLobbyData(id, Lobbies.VERSION_TAG, "changed-during-entry")
	await get_tree().process_frame
	assert_eq(message, Lobbies.UPDATE)
	assert_true(owners.is_empty())
	advertise(id, host, Lobbies.FAMILY, version)
	api.join_result = Lobbies.FULL
	lobbies.enter(id)
	await get_tree().process_frame
	assert_eq(message, "The world is full.")
	assert_eq(lobbies.active, 0)


func test_socket_admission_requires_membership_matching_version_and_friendship():
	var id := Mock.LOBBY
	var guest := Mock.HOST_ID
	lobbies.create("Nick")
	await get_tree().process_frame
	assert_false(lobbies.admits(guest))
	api._write(id, str(guest), {Lobbies.VERSION_TAG: "old"})
	assert_false(lobbies.admits(guest))
	api._write(id, str(guest), {Lobbies.VERSION_TAG: version})
	assert_true(lobbies.admits(guest))
	api.friends.erase(guest)
	assert_false(lobbies.admits(guest))


func test_cold_start_and_rich_presence_use_exact_64_bit_lobby_ids():
	var id := Mock.LOBBY
	assert_eq(Args.new(["+connect_lobby", str(id)]).invite_lobby, id)
	assert_eq(Args.new(["+connect_lobby", "-1"]).invite_lobby, 0)
	assert_eq(Args.new(["+connect_lobby", "123oops"]).invite_lobby, 0)
	assert_eq(Args.new(["+connect_lobby"]).invite_lobby, 0)


func test_late_entry_after_cancel_leaves_lobby_without_opening_a_socket():
	var id := Mock.LOBBY
	advertise(id, Mock.HOST_ID, Lobbies.FAMILY, version)
	lobbies.enter(id)
	lobbies._data(true, id, id)
	lobbies.reset()
	await get_tree().process_frame
	assert_eq(api.left_ids, [id])
	assert_true(owners.is_empty())
	assert_eq(lobbies.active, 0)
