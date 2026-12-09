extends MultiplayerPeerExtension
## Optional receive-side wire simulation. Each copy delays one leg of the round trip.
## The underlying peer still handles real handshakes, Steam identity and timeouts.

var wire: MultiplayerPeer
var _half_rtt: int
var _random := RandomNumberGenerator.new()
var _pending: Array[Dictionary] = []
var _ready_packets: Array[Dictionary] = []
var _ordered_due := {} # Vector3i(peer, channel, mode) -> last scheduled delivery


func _init(peer: MultiplayerPeer, rtt_ms: int) -> void:
	wire = peer
	_half_rtt = roundi(rtt_ms * 0.5)
	wire.peer_connected.connect(peer_connected.emit)
	wire.peer_disconnected.connect(_disconnected)


func _disconnected(id: int) -> void:
	_pending = _pending.filter(func(p: Dictionary) -> bool: return p.peer != id)
	_ready_packets = _ready_packets.filter(func(p: Dictionary) -> bool: return p.peer != id)
	for key: Vector3i in _ordered_due.keys():
		if key.x == id:
			_ordered_due.erase(key)
	peer_disconnected.emit(id)


func _poll() -> void:
	wire.poll()
	if wire.get_connection_status() != CONNECTION_CONNECTED:
		return
	var now := Time.get_ticks_msec()
	while wire.get_available_packet_count():
		var id := wire.get_packet_peer()
		var mode := wire.get_packet_mode()
		var channel := wire.get_packet_channel()
		var data := wire.get_packet()
		var due := now + _half_rtt + _random.randi_range(-20, 20)
		if _random.randf() < 0.02:
			if mode != TRANSFER_MODE_RELIABLE:
				continue
			# A lost reliable packet takes another round trip to deliver.
			due += 2 * _half_rtt
		if mode != TRANSFER_MODE_UNRELIABLE:
			var stream := Vector3i(id, channel, mode)
			due = maxi(due, _ordered_due.get(stream, 0))
			_ordered_due[stream] = due
		_pending.append({"peer": id, "mode": mode, "channel": channel, "data": data, "due": due})
	var later: Array[Dictionary] = []
	for packet in _pending:
		if packet.due <= now:
			_ready_packets.append(packet)
		else:
			later.append(packet)
	_pending = later


func _close() -> void:
	wire.close()
	_pending.clear()
	_ready_packets.clear()
	_ordered_due.clear()

func _get_available_packet_count() -> int:
	return _ready_packets.size()

func _get_packet_peer() -> int:
	return 0 if _ready_packets.is_empty() else _ready_packets[0].peer

func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return TRANSFER_MODE_RELIABLE if _ready_packets.is_empty() else _ready_packets[0].mode

func _get_packet_channel() -> int:
	return 0 if _ready_packets.is_empty() else _ready_packets[0].channel

func _get_packet_script() -> PackedByteArray:
	return _ready_packets.pop_front().data

func _put_packet_script(data: PackedByteArray) -> Error:
	return wire.put_packet(data)

func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return wire.get_connection_status()

func _get_unique_id() -> int:
	return wire.get_unique_id()

func _is_server() -> bool:
	return wire.get_connection_status() == CONNECTION_CONNECTED and wire.get_unique_id() == TARGET_PEER_SERVER

func _is_server_relay_supported() -> bool:
	return wire.is_server_relay_supported()

func _get_max_packet_size() -> int:
	return preload("res://network/steam_peer.gd").MAX_PACKET

func _disconnect_peer(id: int, force: bool) -> void:
	wire.disconnect_peer(id, force)

func _set_target_peer(id: int) -> void:
	wire.set_target_peer(id)

func _get_transfer_channel() -> int:
	return wire.transfer_channel

func _set_transfer_channel(channel: int) -> void:
	wire.transfer_channel = channel

func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return wire.transfer_mode

func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	wire.transfer_mode = mode

func _is_refusing_new_connections() -> bool:
	return wire.refuse_new_connections

func _set_refuse_new_connections(value: bool) -> void:
	wire.refuse_new_connections = value
