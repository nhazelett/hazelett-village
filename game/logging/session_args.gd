extends RefCounted

const Slots = preload("res://network/player_slots.gd")

var instance: int = 1
var autojoin: bool = false
var steam_host := false
var invite_lobby := 0
var steam_join := ""
var session: String = ""


func _init(arguments: PackedStringArray) -> void:
	invite_lobby = lobby_from_args(arguments)
	for argument in arguments:
		if argument == "--autojoin":
			autojoin = true
		elif argument == "--steam-host":
			steam_host = true
		elif argument.begins_with("--steam-join="):
			steam_join = argument.trim_prefix("--steam-join=")
		elif argument.begins_with("--instance="):
			var value := argument.trim_prefix("--instance=")
			if value.is_valid_int() and Slots.contains_slot(value.to_int()):
				instance = value.to_int()
		elif argument.begins_with("--session="):
			var value := argument.trim_prefix("--session=")
			if is_session_name(value):
				session = value


static func lobby_from_args(arguments: PackedStringArray) -> int:
	var index := arguments.find("+connect_lobby")
	if index < 0 or index + 1 >= arguments.size():
		return 0
	var token := arguments[index + 1]
	var id := token.to_int()
	return id if id > 0 and str(id) == token else 0


static func is_session_name(value: String) -> bool:
	# Sessions cross a filesystem boundary. Accept one timestamp-like path component.
	if value.is_empty() or value.length() > 80 or not value.left(1).is_valid_int():
		return false
	for character in value:
		if not character in "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_":
			return false
	return true
