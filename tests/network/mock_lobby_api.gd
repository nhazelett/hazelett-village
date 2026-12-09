extends RefCounted
## Each test process stands in for one Steam account. The isolated run directory
## holds lobby metadata visible to all four (or eight) processes.
signal lobby_created(result: int, id: int)
signal lobby_joined(id: int, permissions: int, locked: bool, response: int)
signal lobby_data_update(success: bool, id: int, member: int)
signal join_requested(id: int, friend_id: int)
signal join_game_requested(friend_id: int, connect: String)

const HOST_ID := 76561198000000001
const LOBBY := 109775240000000001
var directory := OS.get_environment("HV_TEST_DIR")
var account := HOST_ID + SessionLog.arguments.instance - 1
var friends: Array = []
var games := {}
var created_type := -1
var created_limit := 0
var join_result := 1
var joined_ids := []
var left_ids := []
var overlay_enabled := true
var overlay := 0
var presence := ""


func _init() -> void:
	for index in preload("res://network/player_slots.gd").count():
		if HOST_ID + index != account:
			friends.append(HOST_ID + index)


func _path(id: int, suffix: String) -> String:
	return directory.path_join("steam-%d-%s.json" % [id, suffix])


func _read(id: int, suffix: String) -> Dictionary:
	var path := _path(id, suffix)
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _write(id: int, suffix: String, value: Dictionary) -> void:
	var path := _path(id, suffix)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)


func getSteamID() -> int:
	return account

func getPersonaName() -> String:
	if account == HOST_ID + 3 and OS.get_environment("HV_VERIFY_RESTART") == "1":
		return "Renamed on Steam"
	# One guest deliberately shares another guest's edited display name.
	return "Village Guest" if account == HOST_ID + 2 else "Steam Camper %d" % (account - HOST_ID + 1)


func getLaunchCommandLine() -> String:
	return ""

func createLobby(privacy: int, limit: int) -> void:
	created_type = privacy
	created_limit = limit
	_write(LOBBY, "owner", {"id": str(account)})
	lobby_created.emit.call_deferred(1, LOBBY)
	lobby_joined.emit.call_deferred(LOBBY, 0, false, 1)

func setLobbyData(id: int, key: String, value: String) -> bool:
	var data := _read(id, "tags")
	data[key] = value
	_write(id, "tags", data)
	return true

func getLobbyData(id: int, key: String) -> String:
	return _read(id, "tags").get(key, "")

func requestLobbyData(id: int) -> bool:
	lobby_data_update.emit.call_deferred(FileAccess.file_exists(_path(id, "tags")), id, id)
	return true

func getFriendCount(_flags: int) -> int:
	return friends.size()

func getFriendByIndex(i: int, _flags: int) -> int:
	return friends[i]

func hasFriend(id: int, _flags: int) -> bool:
	return friends.has(id)

func getFriendGamePlayed(id: int) -> Dictionary:
	if games.has(id):
		return games[id]
	if id == HOST_ID and FileAccess.file_exists(_path(LOBBY, "tags")):
		return {"id": NetTransport.STEAM_APP_ID, "lobby": LOBBY}
	return {}

func joinLobby(id: int) -> void:
	joined_ids.append(id)
	lobby_joined.emit.call_deferred(id, 0, false, join_result)

func getLobbyOwner(id: int) -> int:
	return str(_read(id, "owner").get("id", "")).to_int()

func setLobbyMemberData(id: int, key: String, value: String) -> void:
	_write(id, str(account), {key: value})

func getLobbyMemberData(id: int, who: int, key: String) -> String:
	return _read(id, str(who)).get(key, "")

func _members(id: int) -> Array:
	var members := [getLobbyOwner(id)]
	for who: int in friends:
		if FileAccess.file_exists(_path(id, str(who))) and not members.has(who):
			members.append(who)
	return members

func getNumLobbyMembers(id: int) -> int:
	return _members(id).size()

func getLobbyMemberByIndex(id: int, i: int) -> int:
	return _members(id)[i]

func setRichPresence(_key: String, value: String) -> bool:
	presence = value
	_write(account, "connect", {"value": value})
	return true

func clearRichPresence() -> void:
	presence = ""
	_write(account, "connect", {"value": ""})

func getFriendRichPresence(id: int, _key: String) -> String:
	return _read(id, "connect").get("value", "")

func isOverlayEnabled() -> bool:
	return overlay_enabled

func activateGameOverlayInviteDialog(id: int) -> void:
	overlay = id

func setLobbyJoinable(_id: int, _joinable: bool) -> bool:
	return true

func leaveLobby(id: int) -> void:
	left_ids.append(id)
	var member_path := _path(id, str(account))
	if FileAccess.file_exists(member_path):
		DirAccess.remove_absolute(member_path)
