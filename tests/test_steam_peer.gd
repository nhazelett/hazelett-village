extends GutTest

const Peer = preload("res://network/steam_peer.gd")

# An in-memory stand-in for the Steam singleton. The peer and both SceneMultiplayers are real.
class FakeSockets extends RefCounted:
	signal network_connection_status_changed(socket: int, info: Dictionary, old: int)
	var other: FakeSockets
	var messages: Array[Dictionary] = []
	var next_number := 0
	var friend := true
	var closed: Array[int] = []
	var accepted: Array[int] = []
	var sent_flags: Array[int] = []

	func createListenSocketP2P(_port: int, _options: Dictionary) -> int:
		return 11

	func connectP2P(_remote: int, _port: int, _options: Dictionary) -> int:
		return 12

	func hasFriend(_identity: int, _flag: int) -> bool:
		return friend

	func acceptConnection(socket: int) -> int:
		accepted.append(socket)
		return 1

	func sendMessageToConnection(_socket: int, payload: PackedByteArray, flags: int) -> Dictionary:
		sent_flags.append(flags)
		next_number += 1
		other.messages.append({"payload": payload, "message_number": next_number})
		return {"result": 1}

	func receiveMessagesOnConnection(_socket: int, _limit: int) -> Array[Dictionary]:
		var batch := messages
		messages = []
		return batch

	func run_callbacks() -> void:
		pass

	func closeConnection(socket: int, _reason: int, _message: String, _linger: bool) -> void:
		closed.append(socket)

	func closeListenSocket(_socket: int) -> void:
		pass


var server_api: FakeSockets
var client_api: FakeSockets
var host: Peer
var client: Peer


func before_each():
	server_api = FakeSockets.new()
	client_api = FakeSockets.new()
	server_api.other = client_api
	client_api.other = server_api
	host = Peer.new(server_api)
	client = Peer.new(client_api)
	assert_eq(host.listen(func(_id: int) -> bool: return true), OK)
	assert_eq(client.dial(123), OK)


func after_each():
	host.close()
	client.close()
	server_api.other = null
	client_api.other = null


func test_godot_handshake_reliable_control_and_ordered_movement():
	var server_scene := SceneMultiplayer.new()
	var client_scene := SceneMultiplayer.new()
	server_scene.root_path = get_path()
	client_scene.root_path = get_path()
	server_scene.server_relay = false
	client_scene.server_relay = false
	server_scene.multiplayer_peer = host
	client_scene.multiplayer_peer = client
	var received: Array = []
	server_scene.peer_packet.connect(func(id, data): received.append([id, data[0]]))
	server_api.network_connection_status_changed.emit(21, {"connection_state": 1, "listen_socket": 11, "identity": 123}, 0)
	assert_eq(server_api.accepted, [21])
	server_api.network_connection_status_changed.emit(21, {"connection_state": 3}, 1)
	client_scene.poll()
	assert_eq(client_scene.get_peers(), PackedInt32Array([1]))
	assert_eq(host.account_for_peer(client.get_unique_id()), 123)
	assert_eq(host.account_for_peer(999), 0)
	assert_eq(server_scene.get_peers(), PackedInt32Array([client.get_unique_id()]))
	assert_eq(client_scene.send_bytes(PackedByteArray([7]), 1, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0), OK)
	assert_eq(client_api.sent_flags.back(), 8)
	server_scene.poll()
	assert_eq(received, [[client.get_unique_id(), 7]])
	for marker in [8, 9]:
		assert_eq(client_scene.send_bytes(PackedByteArray([marker]), 1, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, 1), OK)
	assert_eq(client_api.sent_flags.back(), 0)
	server_api.messages.reverse()
	server_scene.poll()
	assert_eq(received, [[client.get_unique_id(), 7], [client.get_unique_id(), 9]])
	server_api.network_connection_status_changed.emit(21, {"connection_state": 4}, 3)
	assert_true(server_scene.get_peers().is_empty())
	assert_eq(host.account_for_peer(client.get_unique_id()), 0)
	client_api.network_connection_status_changed.emit(12, {"connection_state": 5}, 3)
	client_scene.poll()
	assert_eq(client.get_connection_status(), MultiplayerPeer.CONNECTION_DISCONNECTED)


func test_only_accepts_friends_on_our_listener_and_honors_the_cap():
	var incoming := {"connection_state": 1, "listen_socket": 22, "identity": 123}
	server_api.network_connection_status_changed.emit(20, incoming, 0)
	assert_true(server_api.closed.is_empty())
	incoming.listen_socket = 11
	server_api.friend = false
	server_api.network_connection_status_changed.emit(20, incoming, 0)
	assert_eq(server_api.closed, [20])
	server_api.friend = true
	for socket in range(21, 21 + Peer.Slots.count()):
		server_api.network_connection_status_changed.emit(socket, incoming, 0)
	assert_eq(server_api.accepted.size(), Peer.Slots.count() - 1)
	assert_eq(server_api.closed.back(), 20 + Peer.Slots.count())


func test_unconfirmed_lobby_member_never_receives_world_packets():
	host.close()
	host = Peer.new(server_api)
	assert_eq(host.listen(func(_id: int) -> bool: return false), OK)
	server_api.network_connection_status_changed.emit(21, {"connection_state": 1, "listen_socket": 11, "identity": 123}, 0)
	server_api.network_connection_status_changed.emit(21, {"connection_state": 3}, 1)
	host.poll()
	assert_eq(server_api.accepted, [21])
	assert_true(client_api.messages.is_empty())
	host._waiting[21] = 0
	host.poll()
	assert_true(server_api.closed.has(21))
	assert_true(client_api.messages.is_empty())
