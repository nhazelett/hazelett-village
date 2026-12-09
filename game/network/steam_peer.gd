extends MultiplayerPeerExtension
## Host-and-spoke Godot peer over GodotSteam's Steam Networking Sockets.
## The socket is the sender's identity. Only the host assigns Godot peer IDs.

const Slots = preload("res://network/player_slots.gd")
const PORT := 27463 # Steam virtual port in the shared test app.
const SERVER := 1
const RESULT_OK := 1 # Steam EResult.k_EResultOK
const RELIABLE := 8 # k_nSteamNetworkingSend_Reliable
const IMMEDIATE_FRIEND := 4 # k_EFriendFlagImmediate
const CONNECTING := 1
const CONNECTED := 3
const CLOSED := 4
const PROBLEM := 5
const WELCOME := 3 # The three other values are Godot's TransferMode enum.
const HEADER := 3 # uint8 mode (or WELCOME), uint16 logical channel.
const MAX_PACKET := 512 * 1024 - HEADER

var _steam: Object
var _member_check: Callable
var _identities: Dictionary[int, int] = {}
var _waiting: Dictionary[int, int] = {}
var _listener := 0
var _server_socket := 0
var _id := 0
var _next_id := 2
var _state := CONNECTION_DISCONNECTED
var _links: Dictionary[int, int] = {} # socket -> admitted Godot peer, or 0 during handshake
var _sockets: Dictionary[int, int] = {} # admitted Godot peer -> socket
var _last_ordered := {} # Vector2i(peer, channel) -> Steam message number
var _inbox: Array[Dictionary] = []
var _target := 0
var _channel := 0
var _mode := TRANSFER_MODE_RELIABLE
var _refuse := false


func _init(api: Object) -> void:
	_steam = api
	_steam.connect("network_connection_status_changed", _status_changed)


func listen(member_check: Callable) -> Error:
	_member_check = member_check
	_listener = _steam.createListenSocketP2P(PORT, {})
	if not _listener:
		return ERR_CANT_CREATE
	_id = SERVER
	_state = CONNECTION_CONNECTED
	return OK


func dial(remote_id: int) -> Error:
	_server_socket = _steam.connectP2P(remote_id, PORT, {})
	if not _server_socket:
		return ERR_CANT_CONNECT
	_links[_server_socket] = 0
	_state = CONNECTION_CONNECTING
	return OK


func _status_changed(socket: int, info: Dictionary, _old: int) -> void:
	var state: int = info.connection_state
	if state == CONNECTING and _listener and info.listen_socket == _listener:
		if _refuse or _links.size() >= Slots.count() - 1 or not _steam.hasFriend(info.identity, IMMEDIATE_FRIEND):
			_steam.closeConnection(socket, 1000, "Unavailable", false)
		elif _steam.acceptConnection(socket) == RESULT_OK:
			_links[socket] = 0
			_identities[socket] = info.identity
		else:
			_steam.closeConnection(socket, 1000, "Could not accept", false)
		return
	if not _links.has(socket):
		return
	if state in [CLOSED, PROBLEM]:
		_remove(socket)
	elif state == CONNECTED and _listener and _links[socket] == 0:
		# Lobby membership and member data can reach the host after the socket connects.
		_waiting[socket] = Time.get_ticks_msec() + 8000
		_check_member(socket)


func _check_member(socket: int) -> void:
	if not _member_check.call(_identities[socket]):
		if Time.get_ticks_msec() >= _waiting[socket]:
			_remove(socket)
		return
	_waiting.erase(socket)
	var assigned := _next_id
	_next_id += 1
	var hello := PackedByteArray([WELCOME, 0, 0, 0, 0])
	hello.encode_u32(1, assigned)
	if _send(socket, hello, RELIABLE) != OK:
		_remove(socket)
		return
	_admit(socket, assigned)


func _admit(socket: int, remote: int) -> void:
	_links[socket] = remote
	_sockets[remote] = socket
	peer_connected.emit(remote)


func _remove(socket: int, notify := true) -> void:
	var remote := _links.get(socket, 0) as int
	_links.erase(socket)
	_identities.erase(socket)
	_waiting.erase(socket)
	_sockets.erase(remote)
	_steam.closeConnection(socket, 1000, "Session closed", false)
	if socket == _server_socket:
		_state = CONNECTION_DISCONNECTED
		_server_socket = 0
	for key: Vector2i in _last_ordered.keys():
		if key.x == remote:
			_last_ordered.erase(key)
	_inbox = _inbox.filter(func(packet: Dictionary) -> bool: return packet.peer != remote)
	if remote and notify:
		peer_disconnected.emit(remote)


func _poll() -> void:
	for socket: int in _waiting.keys():
		_check_member(socket)
	for socket: int in _links.keys():
		for message: Dictionary in _steam.receiveMessagesOnConnection(socket, 64):
			_receive(socket, message)


func _receive(socket: int, message: Dictionary) -> void:
	var data: PackedByteArray = message.payload
	if data.size() < HEADER:
		return
	if data[0] == WELCOME:
		if socket == _server_socket and _state == CONNECTION_CONNECTING and data.size() == 5:
			var assigned := data.decode_u32(1)
			if assigned >= 2 and assigned <= 0x7fffffff:
				_id = assigned
				_state = CONNECTION_CONNECTED
				_admit(socket, SERVER)
		return
	var remote := _links[socket]
	var mode := int(data[0])
	if not remote or mode > TRANSFER_MODE_RELIABLE or data.size() == HEADER:
		return
	var channel := data.decode_u16(1)
	if mode == TRANSFER_MODE_UNRELIABLE_ORDERED:
		var stream := Vector2i(remote, channel)
		if message.message_number <= _last_ordered.get(stream, -1):
			return
		_last_ordered[stream] = message.message_number
	_inbox.append({"peer": remote, "mode": mode, "channel": channel, "data": data.slice(HEADER)})


# The host learned this identity from Steam before admitting the socket.
func account_for_peer(remote: int) -> int:
	return _identities.get(_sockets.get(remote, 0), 0)


func ping_ms(remote: int) -> int:
	if not _sockets.has(remote):
		return -1
	var result: Dictionary = _steam.getConnectionRealTimeStatus(_sockets[remote], 0)
	return result.get("connection_status", {}).get("ping", -1)


func _send(socket: int, bytes: PackedByteArray, flags: int) -> Error:
	var result: Dictionary = _steam.sendMessageToConnection(socket, bytes, flags)
	return OK if result.get("result") == RESULT_OK else ERR_CANT_CREATE


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _state != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	if buffer.size() > MAX_PACKET or _channel < 0 or _channel > 65535:
		return ERR_INVALID_PARAMETER
	if _target > 0 and not _sockets.has(_target):
		return ERR_DOES_NOT_EXIST
	var packet := PackedByteArray([_mode, 0, 0])
	packet.encode_u16(1, _channel)
	packet.append_array(buffer)
	var flags := RELIABLE if _mode == TRANSFER_MODE_RELIABLE else 0
	var result := OK
	for remote: int in _sockets:
		if (_target > 0 and remote != _target) or (_target < 0 and remote == -_target):
			continue
		var err := _send(_sockets[remote], packet, flags)
		if err != OK:
			result = err
	return result


func _close() -> void:
	if _steam.is_connected("network_connection_status_changed", _status_changed):
		_steam.disconnect("network_connection_status_changed", _status_changed)
	if _listener:
		_steam.closeListenSocket(_listener)
		_listener = 0
	for socket: int in _links.keys():
		_remove(socket, false)
	_inbox.clear()
	_state = CONNECTION_DISCONNECTED
	_id = 0


func _disconnect_peer(peer: int, force: bool) -> void:
	if _sockets.has(peer):
		_remove(_sockets[peer], not force)


func _get_packet_script() -> PackedByteArray:
	return _inbox.pop_front().data

func _get_packet_peer() -> int:
	return _inbox[0].peer if not _inbox.is_empty() else 0

func _get_packet_channel() -> int:
	return _inbox[0].channel if not _inbox.is_empty() else 0

func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return _inbox[0].mode if not _inbox.is_empty() else TRANSFER_MODE_RELIABLE

func _get_available_packet_count() -> int:
	return _inbox.size()

func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _state

func _get_max_packet_size() -> int:
	return MAX_PACKET

func _get_unique_id() -> int:
	return _id

func _is_server() -> bool:
	return _listener != 0

func _is_server_relay_supported() -> bool:
	return false

func _set_target_peer(peer: int) -> void:
	_target = peer

func _get_transfer_channel() -> int:
	return _channel

func _set_transfer_channel(channel: int) -> void:
	_channel = channel

func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode

func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_mode = mode

func _is_refusing_new_connections() -> bool:
	return _refuse

func _set_refuse_new_connections(enabled: bool) -> void:
	_refuse = enabled
