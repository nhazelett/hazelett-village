extends Node

const PICKUP_HINTS := {"fallen_stick":"E · Pick up fallen stick", "loose_stone":"E · Pick up loose stone"}

@onready var menu: Control = $Menu
@onready var name_field: LineEdit = %PlayerName
@onready var address_field: LineEdit = %Address
@onready var status: Label = %Status
@onready var notice: Label = %Notice
const EveningView = preload("res://world/evening/evening_view.gd")
var evening_view: EveningView
var construction := preload("res://world/build_controls.gd").new()
var _sector_number := -1
var _slot: int
var _prefs_path := ""
var _default_name := ""
var _last_departure := ""
var _invite_id := 0
signal leave_finished
var _leaving := false


func _ready() -> void:
	add_child(construction)
	get_tree().auto_accept_quit = false
	%Version.text = SessionLog.build_label
	_slot = SessionLog.arguments.instance
	name_field.focus_exited.connect(_remember_name)
	NetTransport.bind_world($World/Spawner, $World/Players)
	NetTransport.object_event.connect($World/Objects.on_event)
	NetTransport.object_event.connect(func(row: Dictionary):
		if row.details.has("stockpile"):
			_show_stockpile())
	NetTransport.gather_event.connect(_gathered)
	NetTransport.hosted.connect(_enter_world)
	NetTransport.joined.connect(_enter_world)
	NetTransport.connect_failed.connect(_show_menu)
	NetTransport.host_closed.connect(_show_menu)
	NetTransport.player_disconnected.connect(_player_left)
	NetTransport.player_connected.connect(_player_returned)
	NetTransport.online_worlds.connect(_show_worlds)
	NetTransport.online_invite.connect(_invited)
	NetTransport.online_notice.connect(_online_notice)
	%InviteFriends.pressed.connect(NetTransport.invite_friends)
	%SwitchWorld.confirmed.connect(_switch_world)
	%Transport.item_selected.connect(_select_transport)
	%FreshWorld.pressed.connect(func():
		if menu.visible and NetTransport.state == NetTransport.State.IDLE:
			%ConfirmFresh.popup_centered())
	%ConfirmFresh.confirmed.connect(_host.bind(true))
	%Host.pressed.connect(_host)
	%Join.pressed.connect(_join.bind(false))
	%Quit.pressed.connect(_quit)
	%CabinGallery.pressed.connect(func(): get_tree().change_scene_to_file("res://art/gallery/cabin_gallery.tscn"))
	%Leave.pressed.connect(_leave)
	%Resume.pressed.connect(_set_paused.bind(false))
	get_window().focus_entered.connect(_update_mouse)
	get_window().focus_exited.connect(_lose_focus)
	if SessionLog.arguments.autojoin and DisplayServer.get_name()=="headless":
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--roster-frames="):
				var check := preload("res://network/full_roster_check.gd").new()
				check.frames = maxi(1,int(arg.get_slice("=",1)))
				add_child(check)
	if SessionLog.arguments.autojoin:
		_load_name(false)
		if _slot == 1:
			_host()
		else:
			_join(true)
	else:
		%Transport.select(1)
		_select_transport(1)
		if SessionLog.arguments.steam_host:
			_host()
		elif SessionLog.arguments.invite_lobby:
			_enter_lobby(SessionLog.arguments.invite_lobby)
		elif not SessionLog.arguments.steam_join.is_empty():
			_remember_name()
			_busy("Checking your friend’s world…")
			NetTransport.join(SessionLog.arguments.steam_join, name_field.text, _slot, false, true)
		else:
			NetTransport.listen_for_invites()


func _load_name(use_steam: bool) -> void:
	var fallback := "Player %d" % _slot
	var path := "user://player-%d.cfg" % _slot
	if use_steam:
		var persona := NetTransport.online_persona()
		if not persona.is_empty():
			fallback = persona
		path = "user://steam-%d.cfg" % NetTransport.steam_id if NetTransport.steam_id > 0 else ""
	if path == _prefs_path and fallback == _default_name:
		return
	# Keep an edit made while Steam was starting, or while its persona changed.
	var edited := name_field.text.strip_edges()
	var keep_edit := (path == _prefs_path or (_prefs_path.is_empty() and use_steam)) and edited != _default_name
	_prefs_path = path
	_default_name = fallback
	var preferred := ""
	var config := ConfigFile.new()
	if not path.is_empty() and config.load(path) == OK:
		preferred = config.get_value("player", "name", "")
	if keep_edit:
		preferred = edited
	name_field.text = preferred if not preferred.is_empty() else fallback


func _remember_name() -> void:
	_load_name(%Transport.selected == 1)
	var value := name_field.text.strip_edges()
	name_field.text = value if not value.is_empty() else _default_name
	if _prefs_path.is_empty():
		return
	var config := ConfigFile.new()
	config.set_value("player", "name", name_field.text if name_field.text != _default_name else "")
	if config.save(_prefs_path) != OK:
		SessionLog.sink.write_line("WARN", "Could not remember player name.")


func _select_transport(index: int) -> void:
	var online := index == 1
	_load_name(online)
	%AddressLabel.visible = not online
	address_field.visible = not online
	%WorldScroll.hide()
	%Join.text = "Join"
	%Host.text = "Host Online" if online else "Host"
	status.text = ""


func _busy(message: String) -> void:
	%Transport.disabled = true
	%CabinGallery.disabled = true
	%FreshWorld.disabled = true
	%ConfirmFresh.hide()
	%Host.disabled = true
	%Join.disabled = true
	%WorldScroll.hide()
	status.text = message


func _host(fresh := false) -> void:
	if not menu.visible or NetTransport.state != NetTransport.State.IDLE:
		return
	_remember_name()
	_busy("Opening your world…")
	NetTransport.host(name_field.text, _slot, %Transport.selected == 1, fresh)


func _join(retry: bool) -> void:
	_remember_name()
	if %Transport.selected == 1:
		%WorldScroll.hide()
		status.text = "Looking for friends’ worlds…"
		NetTransport.browse_worlds()
	else:
		_busy("Connecting to host.")
		NetTransport.join(address_field.text, name_field.text, _slot, retry)


func _show_worlds(worlds: Dictionary, message: String) -> void:
	if not menu.visible or %Transport.selected != 1 or %Host.disabled:
		return
	for child in %WorldList.get_children():
		%WorldList.remove_child(child)
		child.queue_free()
	for id: int in worlds:
		var button := Button.new()
		button.text = worlds[id]
		button.pressed.connect(_enter_lobby.bind(id))
		%WorldList.add_child(button)
	%WorldScroll.visible = not worlds.is_empty()
	%Join.text = "Refresh"
	status.text = "Choose a world." if not worlds.is_empty() else message


func _enter_lobby(id: int) -> void:
	%Transport.select(1)
	_select_transport(1)
	_remember_name()
	_busy("Joining your friend’s world…")
	NetTransport.join_lobby(id, name_field.text, _slot)


func _invited(id: int) -> void:
	if NetTransport.state == NetTransport.State.IDLE:
		_enter_lobby(id)
	elif NetTransport.state in [NetTransport.State.HOST, NetTransport.State.CLIENT]:
		_invite_id = id
		_set_paused(true)
		%SwitchWorld.popup_centered()


func _switch_world() -> void:
	await _leave()
	_enter_lobby(_invite_id)


func _online_notice(message: String) -> void:
	SessionLog.sink.write_line("WARN", message)
	if menu.visible:
		status.text = message
	else:
		notice.text = message


func _enter_world() -> void:
	$World/Floor.refresh()
	$World/Objects.display(NetTransport.registry, NetTransport.gathering)
	%PickupHint.hide()
	%PickupHint.text = ""
	_show_stockpile()
	_sector_number = -1
	%Sector.text = ""
	%InviteFriends.visible = NetTransport.online and NetTransport.state == NetTransport.State.HOST
	menu.hide()
	$World.show()
	$HUD.show()
	_set_paused(false)
	_last_departure = ""
	notice.text = ""
	_start_story_if_clear()

func _start_story_if_clear() -> void:
	if not NetTransport.evening.sites_ready():
		notice.text = "The village is full. Reclaim pieces to make room for Bramble and the story sites."
		return
	notice.text = ""
	evening_view = EveningView.new()
	$World.add_child(evening_view)
	evening_view.set_stage($World)

func _gathered(event: Dictionary) -> void:
	$World/Objects.on_gather(event)
	if event.details.has("material"):
		_show_stockpile()


func _show_stockpile() -> void:
	var pile := NetTransport.gathering.stockpile
	%Stockpile.text = "Village stockpile   Wood %d   Stone %d" % [pile.wood, pile.stone]
	$World/Objects.show_stockpile(pile)


func _process(_delta: float) -> void:
	if not $HUD.visible or not NetTransport.registry:
		return
	if not evening_view and NetTransport.evening.sites_ready():
		_start_story_if_clear()
	var body := get_tree().get_first_node_in_group("local_player") as Node3D
	if body:
		$World/Objects.set_target(body.gather_target)
		var target: Dictionary = NetTransport.registry.objects.get(body.gather_target, {})
		var hint: String = PICKUP_HINTS.get(target.get("kind", ""), "")
		if evening_view and NetTransport.nearby_speaker(body.position) != "":
			hint = ""
		if %PickupHint.text != hint:
			%PickupHint.text = hint
			%PickupHint.visible = not hint.is_empty()
		var sector := NetTransport.registry.sector_at(body.global_position)
		var number: int = sector.get("number", 0)
		if number != _sector_number:
			_sector_number = number
			%Sector.text = "Sector %d · %s" % [number, sector.name] if number else ""


func _player_left(_peer: int, id: String, display_name: String) -> void:
	if not menu.visible:
		_last_departure = id
		notice.text = "%s left" % display_name
		SessionLog.sink.write_line("INFO", notice.text)


func _player_returned(_peer: int, id: String, _display_name: String) -> void:
	if id == _last_departure:
		_last_departure = ""
		notice.text = ""


func _show_menu(message: String) -> void:
	if is_instance_valid(evening_view):
		evening_view.free()
		evening_view = null
	construction.close()
	$World.hide()
	$Pause.hide()
	_release_mouse()
	$HUD.hide()
	menu.show()
	%SwitchWorld.hide()
	%WorldScroll.hide()
	%Join.text = "Join"
	%Transport.disabled = false
	%CabinGallery.disabled = false
	%FreshWorld.disabled = false
	%Host.disabled = false
	%Join.disabled = false
	status.text = message


func _input(event: InputEvent) -> void:
	if is_node_ready() and $World.visible and not $Pause.visible and evening_view:
		var body := get_tree().get_first_node_in_group("local_player")
		if body and (not body.building or (event is InputEventKey and event.keycode in [KEY_T,KEY_V,KEY_X])) and evening_view.handle(event, body.position):
			body.speaker_input_until = evening_view._skip_physics
			body.cancel_gather()
			get_viewport().set_input_as_handled()
			return
	if is_node_ready() and $World.visible and not $Pause.visible and construction.handle(event):
		get_viewport().set_input_as_handled()
		return
	if is_node_ready() and $World.visible and event.is_action_pressed("ui_cancel"):
		_set_paused(not $Pause.visible)
		get_viewport().set_input_as_handled()


func _set_paused(paused: bool) -> void:
	$Pause.visible = paused
	var body := get_tree().get_first_node_in_group("local_player")
	if body:
		body.controls_enabled = not paused
		if paused:
			body.cancel_gather()
	if paused:
		construction.close()
		%Resume.grab_focus()
	_update_mouse()


func _lose_focus() -> void:
	var body := get_tree().get_first_node_in_group("local_player")
	if body:
		body.cancel_gather()
	for action in ["walk_forward", "walk_back", "walk_left", "walk_right", "run", "jump", "gather_once", "gather_click", "build_pickup"]:
		Input.action_release(action)
	_release_mouse()


func _release_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _update_mouse() -> void:
	if $World.visible and not $Pause.visible and not construction.palette.visible and get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_release_mouse()


func _leave() -> void:
	if _leaving:
		await leave_finished
		return
	_leaving = true
	await NetTransport.announce_close()
	NetTransport.leave()
	_show_menu("")
	_leaving = false
	leave_finished.emit()


func _quit() -> void:
	_remember_name()
	await _leave()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_quit()
