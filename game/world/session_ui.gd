extends Node

@onready var menu: CenterContainer = $Menu
@onready var name_field: LineEdit = %PlayerName
@onready var address_field: LineEdit = %Address
@onready var status: Label = %Status
@onready var notice: Label = %Notice
var _slot: int
var _prefs_path: String


func _ready() -> void:
	_slot = SessionLog.arguments.instance
	_prefs_path = "user://player-%d.cfg" % _slot
	var config := ConfigFile.new()
	if config.load(_prefs_path) == OK:
		name_field.text = config.get_value("player", "name", "")
	if name_field.text.is_empty():
		name_field.text = "Player %d" % _slot
	name_field.focus_exited.connect(_remember_name)
	NetTransport.bind_world($World/Spawner, $World/Players)
	NetTransport.hosted.connect(_enter_world)
	NetTransport.joined.connect(_enter_world)
	NetTransport.connect_failed.connect(_show_menu)
	NetTransport.host_closed.connect(_show_menu.bind("Host closed the world."))
	NetTransport.player_disconnected.connect(_player_left)
	%Host.pressed.connect(_host)
	%Join.pressed.connect(_join.bind(false))
	%Quit.pressed.connect(_quit)
	%Leave.pressed.connect(_leave)
	if SessionLog.arguments.autojoin:
		if _slot == 1:
			_host()
		else:
			_join(true)


func _remember_name() -> void:
	var value := name_field.text.strip_edges()
	if value.is_empty():
		value = "Player %d" % _slot
	name_field.text = value
	var config := ConfigFile.new()
	config.set_value("player", "name", value)
	if config.save(_prefs_path) != OK:
		SessionLog.sink.write_line("WARN", "Could not remember player name.")


func _host() -> void:
	_remember_name()
	NetTransport.host(name_field.text, _slot)


func _join(retry: bool) -> void:
	_remember_name()
	%Host.disabled = true
	%Join.disabled = true
	status.text = "Connecting to host."
	NetTransport.join(address_field.text, name_field.text, _slot, retry)


func _enter_world() -> void:
	menu.hide()
	$World.show()
	$HUD.show()
	notice.text = ""


func _player_left(_peer: int, _id: String, display_name: String) -> void:
	if not menu.visible:
		notice.text = "%s left" % display_name
		SessionLog.sink.write_line("INFO", notice.text)


func _show_menu(message: String) -> void:
	$World.hide()
	$HUD.hide()
	menu.show()
	%Host.disabled = false
	%Join.disabled = false
	status.text = message


func _leave() -> void:
	NetTransport.leave()
	_show_menu("")


func _quit() -> void:
	_remember_name()
	NetTransport.leave()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_quit()
