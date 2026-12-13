extends "res://tests/network/mock_lobby_api.gd"
## Test double for Valve's API. Real game processes run the production Steam peer above
## this loopback wire, including Godot replication, movement, disconnects and saves.

signal network_connection_status_changed(socket: int, info: Dictionary, old: int)

const Slots = preload("res://network/player_slots.gd")
const PORT := 27464
var _wire := ENetMultiplayerPeer.new()
var _host := false
var _inbox := {}
var _sequence := 0


func steamInitEx(_app: int, _embed_callbacks: bool) -> Dictionary:
	return {"status": 0}

func loggedOn() -> bool:
	return true

func initRelayNetworkAccess() -> void:
	pass

func createListenSocketP2P(_port: int, _options: Dictionary) -> int:
	_host = true
	_wire.set_bind_ip("127.0.0.1")
	_wire.peer_connected.connect(_connected)
	_wire.peer_disconnected.connect(_disconnected)
	return 1 if _wire.create_server(PORT, Slots.count() - 1) == OK else 0

func connectP2P(_id: int, _port: int, _options: Dictionary) -> int:
	_wire.peer_disconnected.connect(_disconnected)
	_wire.peer_connected.connect(_established)
	if _wire.create_client("127.0.0.1", PORT) != OK:
		return 0
	_wire.get_peer(1).set_timeout(8, 1000, 4000)
	_write(_wire.get_unique_id(), "socket", {"id": str(account)})
	return 1

func acceptConnection(_socket: int) -> int:
	return 1

func _established(socket: int) -> void:
	_wire.get_peer(socket).set_timeout(0, 0, 0)
	if OS.get_cmdline_user_args().has("--internet-shim=150"):
		# ENet here only carries the fake Steam API over localhost. Slow
		# registration ACKs mustn't add a second, variable loss simulator.
		# Leave unreliable delivery, the actual shim and counters intact.
		_wire.get_peer(socket).throttle_configure(5000, 2, 0)

func _connected(socket: int) -> void:
	_established(socket)
	network_connection_status_changed.emit(socket, {"connection_state": 1, "listen_socket": 1, "identity": str(_read(socket, "socket").get("id", "")).to_int()}, 0)
	network_connection_status_changed.emit(socket, {"connection_state": 3}, 1)

func _disconnected(socket: int) -> void:
	network_connection_status_changed.emit(socket, {"connection_state": 4}, 3)

func run_callbacks() -> void:
	if _wire.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	_wire.poll()
	if not _host and _wire.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_disconnected(1)
		return
	while _wire.get_available_packet_count():
		var socket := _wire.get_packet_peer()
		var data := _wire.get_packet()
		_sequence += 1
		if not _inbox.has(socket):
			_inbox[socket] = []
		_inbox[socket].append({"payload": data, "message_number": _sequence})

func sendMessageToConnection(socket: int, bytes: PackedByteArray, flags: int) -> Dictionary:
	_wire.set_target_peer(socket)
	_wire.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if flags == 8 else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	return {"result": 1 if _wire.put_packet(bytes) == OK else 2}

func receiveMessagesOnConnection(socket: int, _count: int) -> Array:
	var batch: Array = _inbox.get(socket, [])
	_inbox.erase(socket)
	return batch

func closeConnection(_socket: int, _code: int, _message: String, _linger: bool) -> void:
	# Connections end when the test process exits or leaves the world.
	if not _host:
		_wire.close()

func closeListenSocket(_listener: int) -> void:
	_wire.close()

func getConnectionRealTimeStatus(_socket: int, _lanes: int) -> Dictionary:
	return {}
