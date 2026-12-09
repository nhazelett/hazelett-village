extends RefCounted
## Friends-only lobbies are absent from Steam's public search. Discover them through
## friends' game presence, fetch metadata, then verify Steam's owner after entering.

signal host_ready
signal guest_ready(owner: int)
signal worlds_found(worlds: Dictionary, message: String)
signal failed(message: String)
signal invited(lobby: int)
signal notice(message: String)

const Slots = preload("res://network/player_slots.gd")
const Args = preload("res://logging/session_args.gd")
const FAMILY := "hazelett-village-f191facd"
const FAMILY_TAG := "hv_family"
const VERSION_TAG := "hv_version"
const HOST_TAG := "hv_host"
const NAME_TAG := "hv_world"
const FRIENDS_ONLY := 1
const FRIEND := 4
const SUCCESS := 1
const FULL := 4
const UPDATE := "Update your game. Your friend's world uses a different version."
const UNAVAILABLE := "That family world is unavailable."
const TIMEOUT_MS := 12000

var active := 0
var owner := 0
var _api: Object
var _app: int
var _version: String
var _creating := false
var _create_until := 0
var _world_name := ""
var _wanted := 0
var _entering := 0
var _join_calls := {}
var _deadline := 0
var _offer := 0
var _offer_deadline := 0
var _looking := {}
var _found := {}
var _wrong_version := false
var _search_deadline := 0


func _init(api: Object, app: int, version: String) -> void:
	_api = api
	_app = app
	_version = version
	_api.lobby_created.connect(_created)
	_api.lobby_joined.connect(_joined)
	_api.lobby_data_update.connect(_data)
	_api.join_requested.connect(offer_invite)
	_api.join_game_requested.connect(_rich_invite)


func create(display_name: String) -> void:
	if Time.get_ticks_msec() < _create_until:
		failed.emit("Steam is finishing the previous request. Try again shortly.")
		return
	_world_name = display_name.strip_edges().left(24) + "'s world"
	_creating = true
	_deadline = Time.get_ticks_msec() + TIMEOUT_MS
	_create_until = _deadline
	_api.createLobby(FRIENDS_ONLY, Slots.count())


func _created(result: int, lobby: int) -> void:
	_create_until = 0
	if not _creating:
		if result == SUCCESS and lobby != active:
			_api.leaveLobby(lobby)
		return
	_creating = false
	_deadline = 0
	if result != SUCCESS or lobby <= 0:
		failed.emit("Steam could not create the family lobby.")
		return
	active = lobby
	owner = _api.getSteamID()
	var tags := {FAMILY_TAG: FAMILY, VERSION_TAG: _version, HOST_TAG: str(owner), NAME_TAG: _world_name}
	for tag: String in tags:
		if not _api.setLobbyData(lobby, tag, tags[tag]):
			reset()
			failed.emit("Steam could not publish the family lobby.")
			return
	if not _api.setRichPresence("connect", "+connect_lobby %d" % lobby):
		reset()
		failed.emit("Steam could not advertise this world to your friends.")
		return
	host_ready.emit()


func friend_lobby(friend_id: int) -> int:
	if friend_id <= 0 or not _api.hasFriend(friend_id, FRIEND):
		return 0
	var game: Dictionary = _api.getFriendGamePlayed(friend_id)
	return int(game.get("lobby", 0)) if game.get("id") == _app else 0


func browse() -> void:
	_looking.clear()
	_found.clear()
	_wrong_version = false
	for i in _api.getFriendCount(FRIEND):
		var id := friend_lobby(_api.getFriendByIndex(i, FRIEND))
		if id > 0:
			_looking[id] = true
	_search_deadline = Time.get_ticks_msec() + TIMEOUT_MS
	for id: int in _looking.keys():
		if not _api.requestLobbyData(id):
			_looking.erase(id)
	if _looking.is_empty():
		_finish_search()


func _finish_search() -> void:
	_search_deadline = 0
	_looking.clear()
	var message := UPDATE if _wrong_version else "No friends’ worlds found. Try Refresh after your host starts."
	worlds_found.emit(_found.duplicate(), message if _found.is_empty() else "")


func _problem(id: int) -> String:
	if _api.getLobbyData(id, FAMILY_TAG) != FAMILY:
		return UNAVAILABLE
	var host_tag: String = _api.getLobbyData(id, HOST_TAG)
	var host_id := host_tag.to_int()
	if str(host_id) != host_tag or str(_api.getLobbyData(id, NAME_TAG)).strip_edges().is_empty():
		return UNAVAILABLE
	if host_id <= 0 or host_id == _api.getSteamID() or not _api.hasFriend(host_id, FRIEND):
		return UNAVAILABLE
	var version: String = _api.getLobbyData(id, VERSION_TAG)
	if version.is_empty():
		return UNAVAILABLE
	return "" if version == _version else UPDATE


func enter(id: int) -> void:
	if id <= 0 or _entering == id:
		failed.emit(UNAVAILABLE)
		return
	_wanted = id
	_deadline = Time.get_ticks_msec() + TIMEOUT_MS
	if not _api.requestLobbyData(id):
		_wanted = 0
		failed.emit(UNAVAILABLE)


func _data(success: bool, id: int, member: int) -> void:
	if id <= 0 or member != id:
		return
	var problem := _problem(id) if success else UNAVAILABLE
	if _looking.erase(id):
		var host_id := str(_api.getLobbyData(id, HOST_TAG)).to_int()
		if friend_lobby(host_id) == id and _api.getFriendRichPresence(host_id, "connect") == "+connect_lobby %d" % id:
			if problem.is_empty():
				_found[id] = str(_api.getLobbyData(id, NAME_TAG)).strip_edges().left(40)
			elif problem == UPDATE:
				_wrong_version = true
		if _looking.is_empty():
			_finish_search()
	if _wanted == id:
		_wanted = 0
		if problem.is_empty():
			_entering = id
			_join_calls[id] = true
			_api.joinLobby(id)
		else:
			_deadline = 0
			failed.emit(problem)
	if _offer == id:
		_offer = 0
		if problem.is_empty():
			invited.emit(id)
		else:
			notice.emit(problem)


func _joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	# CreateLobby also emits this callback. Only consume entries we requested.
	if not _join_calls.erase(id):
		return
	if id != _entering:
		if response == SUCCESS and id != active:
			_api.leaveLobby(id)
		return
	_entering = 0
	_deadline = 0
	if response != SUCCESS:
		failed.emit("The world is full." if response == FULL else UNAVAILABLE)
		return
	var problem := _problem(id)
	var actual: int = _api.getLobbyOwner(id)
	if not problem.is_empty() or actual != str(_api.getLobbyData(id, HOST_TAG)).to_int():
		_api.leaveLobby(id)
		failed.emit(problem if not problem.is_empty() else UNAVAILABLE)
		return
	active = id
	owner = actual
	_api.setLobbyMemberData(id, VERSION_TAG, _version)
	guest_ready.emit(owner)


func admits(steam_id: int) -> bool:
	if not active or owner != _api.getSteamID() or not _api.hasFriend(steam_id, FRIEND):
		return false
	for i in _api.getNumLobbyMembers(active):
		if _api.getLobbyMemberByIndex(active, i) == steam_id:
			return _api.getLobbyMemberData(active, steam_id, VERSION_TAG) == _version
	return false


func offer_invite(id: int, from: int) -> void:
	if id <= 0 or id == active or (from != 0 and not _api.hasFriend(from, FRIEND)):
		return
	_offer = id
	_offer_deadline = Time.get_ticks_msec() + TIMEOUT_MS
	if not _api.requestLobbyData(id):
		_offer = 0
		notice.emit(UNAVAILABLE)


func _rich_invite(from: int, connect: String) -> void:
	offer_invite(Args.lobby_from_args(connect.split(" ", false)), from)


func invite_friends() -> void:
	if active and owner == _api.getSteamID():
		if _api.isOverlayEnabled():
			_api.activateGameOverlayInviteDialog(active)
		else:
			notice.emit("Enable the Steam overlay to send an invite, or ask your friend to click Join in the game.")


func tick(now: int) -> void:
	if _deadline and now >= _deadline:
		_deadline = 0
		_creating = false
		_create_until = 0
		_wanted = 0
		_entering = 0
		failed.emit("Steam timed out. Please try again.")
	if _search_deadline and now >= _search_deadline:
		_finish_search()
	if _offer and now >= _offer_deadline:
		_offer = 0
		notice.emit(UNAVAILABLE)


func reset() -> void:
	_creating = false
	_wanted = 0
	_entering = 0
	_deadline = 0
	_offer = 0
	_looking.clear()
	_search_deadline = 0
	if active:
		if owner == _api.getSteamID():
			_api.setLobbyJoinable(active, false)
			_api.clearRichPresence()
		_api.leaveLobby(active)
	active = 0
	owner = 0
