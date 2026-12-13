extends Node

const PICKUP_HINTS := {"fallen_stick":"E · Pick up fallen stick", "loose_stone":"E · Pick up loose stone"}

@onready var menu: Control = $Menu
@onready var name_field: LineEdit = %PlayerName
@onready var address_field: LineEdit = %Address
@onready var status: Label = %Status
@onready var notice: Label = %Notice
@onready var testing_notice: Label = %TestingNotice
const EveningView = preload("res://world/evening/evening_view.gd")
var evening_view: EveningView
var construction := preload("res://world/build_controls.gd").new()
## F7 feel lab (testing tools): live sliders + move picker.
var feel_lab := preload("res://ui/feel_lab.gd").new()
## C4 F6 Combo Studio (testing tools): time hits, pose them, play them back.
var combo_studio := preload("res://ui/combo_studio.gd").new()
var gear_panel := preload("res://ui/gear_panel.gd").new()
var gear_rack := preload("res://world/gear_rack.gd").new()
var forge_bench := preload("res://ui/forge_bench.gd").new()
## Map and wayfinding: M opens the valley map, the compass strip sits on top.
var wayfinder := preload("res://ui/wayfinder.gd").new()
var valley_map := preload("res://ui/valley_map.gd").new()
var compass := preload("res://ui/compass_strip.gd").new()
var corner_map := preload("res://ui/corner_map.gd").new()
const Styling = preload("res://ui/village_theme.gd")
const TitleClearing = preload("res://ui/title_clearing.gd")
var title_camera: Camera3D
@onready var panels = $Overlay/FrontPanels
var album := preload("res://memories/smoke_album.gd").new()
var combat_hud := preload("res://ui/combat_hud.gd").new()
var hint := preload("res://ui/controls_hint.gd").new()
var identity_label := Label.new()
var _pending := Callable()
var _card_ready := false
var _entered_id := ""
var _color_note := ""
var _color_note_until := 0
var _sector_number := -1
var _sector_name := ""
var _slot: int
var _prefs_path := ""
var _default_name := ""
var _last_departure := ""
var _invite_id := 0
signal leave_finished
var _leaving := false
var _quitting := false
var _testing_notice_serial := 0


func _ready() -> void:
	add_child(album)
	album.setup(self)
	add_child(construction)
	add_child(feel_lab)
	feel_lab.visibility_changed_by_user.connect(func(_open): _update_mouse())
	add_child(combo_studio)
	combo_studio.visibility_changed_by_user.connect(func(_open): _update_mouse())
	add_child(gear_panel)
	gear_panel.closed.connect(_update_mouse)
	$World.add_child(gear_rack)
	gear_rack.hide()
	NetTransport.mastery_notice.connect(_show_testing_notice)
	add_child(forge_bench)
	forge_bench.visibility_changed_by_user.connect(func(_open): _update_mouse())
	wayfinder.players_root = $World/Players
	wayfinder.world_root = $World
	add_child(wayfinder)
	compass.finder = wayfinder
	compass.hud = $HUD
	add_child(compass)
	valley_map.finder = wayfinder
	add_child(valley_map)
	valley_map.visibility_changed_by_user.connect(_map_toggled)
	corner_map.finder = wayfinder
	corner_map.hud = $HUD
	corner_map.source = valley_map
	corner_map.blocked = func(): return construction.palette.visible or valley_map.visible
	add_child(corner_map)
	_setup_front()
	get_tree().auto_accept_quit = false
	%Version.text = SessionLog.build_label
	_slot = SessionLog.arguments.instance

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
	NetTransport.critters.testing_notice.connect(_show_testing_notice)
	%InviteFriends.pressed.connect(NetTransport.invite_friends)
	%SwitchWorld.confirmed.connect(_switch_world)
	%Transport.item_selected.connect(_select_transport)
	%FreshWorld.pressed.connect(func():
		if menu.visible and NetTransport.state == NetTransport.State.IDLE:
			%ConfirmFresh.popup_centered())
	%ConfirmFresh.confirmed.connect(_begin.bind(_host.bind(true)))
	%Host.pressed.connect(_begin.bind(_host))
	%Join.pressed.connect(_begin.bind(_join.bind(false)))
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
		var launch := _host if _slot == 1 else _join.bind(true)
		if DisplayServer.get_name() == "headless":
			launch.call()
		else:
			_begin(launch)
	else:
		var start_online := not NetTransport.online_persona().is_empty() or SessionLog.arguments.steam_host or SessionLog.arguments.invite_lobby or not SessionLog.arguments.steam_join.is_empty()
		%Transport.select(1 if start_online else 0)
		_select_transport(%Transport.selected)
		if SessionLog.arguments.steam_host:
			_begin(_host)
		elif SessionLog.arguments.invite_lobby:
			_enter_lobby(SessionLog.arguments.invite_lobby)
		elif not SessionLog.arguments.steam_join.is_empty():
			_begin(_join_steam_address)
		else:
			NetTransport.listen_for_invites()
			_title_view()


func _load_name(use_steam: bool) -> void:
	var fallback := "Player %d" % _slot
	var path := "user://player-%d.cfg" % _slot
	if use_steam:
		var persona := NetTransport.online_persona()
		if not persona.is_empty():
			fallback = persona
		if not persona.is_empty() and NetTransport.steam_id>0:
			path = "user://steam-%d.cfg" % NetTransport.steam_id
	var card := Preferences.load_card(path.get_file().get_basename())
	_card_ready = card.ready
	if path == _prefs_path and fallback == _default_name:
		return
	# Keep an edit made while Steam was starting, or while its persona changed.
	var edited := name_field.text.strip_edges()
	var keep_edit := (path == _prefs_path or (_prefs_path.is_empty() and use_steam)) and edited != _default_name
	_prefs_path = path
	_default_name = fallback
	var preferred: String = card.name
	if use_steam and Preferences.config.get_value(Preferences.card_key,"follow_persona",false):
		preferred = ""
	var config := ConfigFile.new()
	if not card.ready and not path.is_empty() and config.load(path) == OK:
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
	%Host.text = "Play"
	status.text = ""


func _busy(message: String) -> void:
	%More.disabled = true
	%Settings.disabled = true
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
		Styling.button(button)
		button.pressed.connect(_enter_lobby.bind(id))
		%WorldList.add_child(button)
	%WorldScroll.visible = not worlds.is_empty()
	%Join.text = "Refresh"
	status.text = "Choose a world." if not worlds.is_empty() else message


func _enter_lobby(id: int) -> void:
	%Transport.select(1)
	_select_transport(1)
	_begin(_start_lobby.bind(id))

func _join_steam_address() -> void:
	_remember_name()
	_busy("Checking your friend’s world…")
	NetTransport.join(SessionLog.arguments.steam_join,name_field.text,_slot,false,true)

func _start_lobby(id: int) -> void:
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


func _show_testing_notice(message: String, seconds: float) -> void:
	_testing_notice_serial += 1
	var serial := _testing_notice_serial
	testing_notice.text = message
	await get_tree().create_timer(seconds).timeout
	if serial == _testing_notice_serial:
		testing_notice.text = ""


func _online_notice(message: String) -> void:
	SessionLog.sink.write_line("WARN", message)
	if menu.visible:
		status.text = message
	else:
		notice.text = message


var garden: Node3D
var shown_food := 0

func _enter_world() -> void:
	gear_rack.set_available(not NetTransport.Opening.locked(NetTransport.evening.data.town))
	_end_title()
	_entered_id = ""
	if is_instance_valid(garden):
		garden.queue_free()
	garden = preload("res://world/farm_view.gd").new()
	$World.add_child(garden)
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
	wayfinder.evening_view = evening_view
	# Fingerposts live with the story stage so they leave with the world.
	evening_view.add_child(preload("res://world/trail_signs.gd").new())
	evening_view.add_child(preload("res://world/landmarks.gd").new())
	# Paint the parchment a moment after arrival, once joining has settled.
	get_tree().create_timer(4.0).timeout.connect(func():
		if is_instance_valid(evening_view):
			valley_map.prepare())

func _gathered(event: Dictionary) -> void:
	$World/Objects.on_gather(event)
	if event.details.has("material"):
		_show_stockpile()


func _show_stockpile() -> void:
	var pile := NetTransport.gathering.stockpile
	%Stockpile.text = "Village stockpile   Wood %d   Stone %d" % [pile.wood, pile.stone]
	shown_food = int(pile.get("food",0))
	if shown_food>0:
		%Stockpile.text += "   Food %d"%shown_food
	$World/Objects.show_stockpile(pile)


func _process(_delta: float) -> void:
	if not $HUD.visible or not NetTransport.registry:
		return
	if not _color_note.is_empty() and Time.get_ticks_msec()>_color_note_until:
		if notice.text==_color_note:
			notice.text = ""
		_color_note = ""
	if not evening_view and NetTransport.evening.sites_ready():
		_start_story_if_clear()
	var body := get_tree().get_first_node_in_group("local_player") as Node3D
	if body:
		if _entered_id!=body.stable_id:
			_entered_id = body.stable_id
			_refresh_identity(body.peer_id)
			hint.start(body.world_stamp,body.stable_id)
			body.performed.connect(hint.record)
			if body.first_visit:
				_welcome(body)
		if not $Pause.visible:
			hint.advance(_delta)
		$World/Objects.set_target(body.gather_target)
		var target: Dictionary = NetTransport.registry.objects.get(body.gather_target, {})
		var pickup_text: String = PICKUP_HINTS.get(target.get("kind", ""), "")
		if shown_food!=int(NetTransport.gathering.stockpile.get("food",0)):
			_show_stockpile()
		if garden:
			garden.update_view(body)
			body.garden_view = garden
			if garden.prompt!="":
				pickup_text = garden.prompt
		if evening_view and NetTransport.nearby_speaker(body.position) != "":
			pickup_text = ""
		if %PickupHint.text != pickup_text:
			%PickupHint.text = pickup_text
			%PickupHint.visible = not pickup_text.is_empty()
		var sector := NetTransport.registry.sector_at(body.global_position)
		var number: int = sector.get("number", 0)
		var sector_name: String = sector.get("name", "")
		if number != _sector_number or sector_name != _sector_name:
			_sector_number = number
			_sector_name = sector_name
			%Sector.text = "Sector %d · %s" % [number, sector_name] if number else ""


func _player_left(_peer: int, id: String, display_name: String) -> void:
	if not menu.visible:
		_last_departure = id
		notice.text = "%s left" % display_name
		SessionLog.sink.write_line("INFO", notice.text)


func _player_returned(_peer: int, id: String, _display_name: String) -> void:
	if id == _last_departure:
		_last_departure = ""
		notice.text = ""


var fitting_room: Control

func _close_room(look: Dictionary) -> void:
	if not is_instance_valid(fitting_room):
		return
	fitting_room.queue_free()
	fitting_room = null
	var body := get_tree().get_first_node_in_group("local_player")
	if not look.is_empty() and body:
		var shade := NetTransport.Slots.color_index(body.color.to_html(false))
		Preferences.save_look(body.look.merged(look,true))
		NetTransport.edit_card(body.player_name,shade,look)
	_set_paused(false)


func _show_menu(message: String) -> void:
	album.close()
	gear_panel.close()
	gear_rack.hide()
	_close_room({})
	feel_lab.visible = false
	combo_studio.toggle(false)
	forge_bench.toggle(false)
	hint.persist()
	hint.hide()
	hint.identity = ""
	_entered_id = ""
	panels.hide()
	if is_instance_valid(evening_view):
		evening_view.free()
		evening_view = null
	valley_map.close()
	construction.close()
	$World.hide()
	$Pause.hide()
	_release_mouse()
	$HUD.hide()
	menu.show()
	%SwitchWorld.hide()
	%WorldScroll.hide()
	%Join.text = "Join"
	%More.disabled = false
	%Settings.disabled = false
	%Transport.disabled = false
	%CabinGallery.disabled = false
	%FreshWorld.disabled = false
	%Host.disabled = false
	%Join.disabled = false
	status.text = message
	_title_view()


func _input(event: InputEvent) -> void:
	if not is_node_ready():
		return
	if gear_panel.visible:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("gather_once"):
			gear_panel.close()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and typing(get_viewport()):
		# A text box (F8 report, chat, names) owns the keyboard: letters like
		# T (tracker) and B (build) must reach it, not the game (Nick 2026-12-11).
		return
	if album.handle(event):
		return
	if is_instance_valid(fitting_room):
		if event.is_action_pressed("ui_cancel"):
			_close_room({})
			get_viewport().set_input_as_handled()
		return
	if panels.visible:
		if event.is_action_pressed("ui_cancel"):
			panels.back()
			get_viewport().set_input_as_handled()
		return
	if $HUD.visible and not $Pause.visible:
		var own = get_tree().get_first_node_in_group("local_player")
		if own and own.downed and event is InputEventMouseMotion:
			# Let the player's orbit handle mouse look even while actions are locked.
			return
		if own and own.controls_enabled and not own.building and not own.downed and event.is_action_pressed("gather_once"):
			if gear_rack.visible and NetTransport.Gear.near_rack(own.position) and not own.sword.busy(own._clock) and not own._guarding and not (evening_view and evening_view.talk.active):
				gear_panel.open(own)
				_update_mouse()
				get_viewport().set_input_as_handled()
				return
		if garden and garden.prompt.contains("Wheel") and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			garden.choice = posmod(garden.choice+(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1),maxi(1,NetTransport.seed_choices.size()))
			get_viewport().set_input_as_handled()
			return
		if own and event.is_action_pressed("open_map") and not own.building and not own.downed and not (evening_view and evening_view.talk.active):
			valley_map.open()
			get_viewport().set_input_as_handled()
			return
		if own and event.is_action_pressed("corner_map"):
			corner_map.toggle()
			get_viewport().set_input_as_handled()
			return
		if own and _combat_input(event,own):
			get_viewport().set_input_as_handled()
			return
	if is_node_ready() and $HUD.visible and not $Pause.visible and evening_view:
		var body := get_tree().get_first_node_in_group("local_player")
		if body and (not body.building or (event is InputEventKey and event.keycode == KEY_T)) and evening_view.handle(event, body.position):
			if event.is_action_pressed("gather_once"):
				hint.record("gather_once")
			body.speaker_input_until = evening_view._skip_physics
			body.cancel_gather()
			get_viewport().set_input_as_handled()
			return
	if $HUD.visible and not $Pause.visible and construction.handle(event):
		if event is InputEventKey and event.physical_keycode==KEY_B and construction.palette.visible:
			hint.record("build")
		get_viewport().set_input_as_handled()
		return
	if $HUD.visible and event.is_action_pressed("ui_cancel"):
		if not $Pause.visible:
			hint.record("menu")
		_set_paused(not $Pause.visible)
		get_viewport().set_input_as_handled()


## True while a text box has keyboard focus.
static func typing(viewport: Viewport) -> bool:
	var focus := viewport.gui_get_focus_owner() if viewport else null
	return focus is LineEdit or focus is TextEdit


func _combat_input(event: InputEvent, body) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and event.shift_pressed and event.physical_keycode == KEY_I and Preferences.testing_enabled():
		if NetTransport.migration.preview():
			_show_testing_notice("Firefly preview  ·  Follow the lights toward the Hearth.", 4.0)
		else:
			_show_testing_notice("The host can preview between sightings and recordings.", 3.5)
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.shift_pressed and event.physical_keycode == KEY_L and Preferences.testing_enabled():
		if NetTransport.stag.preview():
			var keys := preload("res://ui/bindings.gd")
			var key := keys.caption(keys.snapshot().stag_crouch[0])
			_show_testing_notice("Stag preview  ·  Keep still. Hold %s as it comes close." % key, 5.0)
		else:
			_show_testing_notice("The host needs open ground and a quiet moment to preview the stag.", 4.0)
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.shift_pressed and event.physical_keycode == KEY_J and Preferences.testing_enabled():
		if NetTransport.whales.preview():
			_show_testing_notice("Sky whales  ·  Look up from the Hearth. Preview only.", 4.0)
		else:
			_show_testing_notice("Host preview unavailable during or just before another sighting.", 3.0)
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F5:
		_set_paused(true)
		fitting_room = preload("res://ui/body_room.gd").new()
		$Pause.add_child(fitting_room)
		fitting_room.finished.connect(_close_room)
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F7 and Preferences.testing_enabled():
		feel_lab.toggle()
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F6 and Preferences.testing_enabled():
		combo_studio.toggle()
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F12 and Preferences.testing_enabled():
		forge_bench.toggle()
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F9:
		NetTransport.combat.testing_hit()
		return true
	if body.downed:
		if construction.active:
			construction.close()
		if evening_view and evening_view.talk.active:
			evening_view.talk.end()
		return not event.is_action_pressed("ui_cancel")
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_F10,KEY_F11]:
		NetTransport.critters.debug_action(event.physical_keycode==KEY_F11)
		return true
	if event.is_action_pressed("gather_once"):
		return (NetTransport.combat.nearby_friend(body)!=0 or not NetTransport.combat.nearby_bag(body).is_empty()
			or not NetTransport.critters.nearby_loot(body.position).is_empty())
	return false

func _set_paused(paused: bool) -> void:
	if paused:
		album.close()
	$Pause.visible = paused
	$HintLayer.visible = not paused
	var body := get_tree().get_first_node_in_group("local_player")
	if body:
		body.controls_enabled = not paused
		if paused:
			body.cancel_gather()
	if paused:
		construction.close()
		feel_lab.toggle(false)
		combo_studio.toggle(false)
		forge_bench.toggle(false)
		valley_map.close()
		%Resume.grab_focus()
	_update_mouse()


func _lose_focus() -> void:
	var body := get_tree().get_first_node_in_group("local_player")
	if body:
		body.cancel_gather()
	for action in ["walk_forward", "walk_back", "walk_left", "walk_right", "run", "jump", "gather_once", "gather_click", "build_pickup", "block", "spell"]:
		Input.action_release(action)
	_release_mouse()


func _map_toggled(open: bool) -> void:
	var body := get_tree().get_first_node_in_group("local_player")
	if body and not $Pause.visible:
		body.controls_enabled = not open
		if open:
			body.cancel_gather()
			for action in ["walk_forward", "walk_back", "walk_left", "walk_right", "run", "jump", "gather_once", "gather_click", "block"]:
				Input.action_release(action)
	_update_mouse()


func _release_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _update_mouse() -> void:
	if not album.opened and $HUD.visible and not $Pause.visible and not construction.palette.visible and not feel_lab.visible and not combo_studio.visible and not forge_bench.visible and not gear_panel.visible and not valley_map.visible and get_window().has_focus():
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
	_quitting = true
	hint.persist()
	await _leave()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_quit()

func _setup_front() -> void:
	for node: Button in [%Host,%Join,%Settings,%Quit,%CabinGallery,%FreshWorld,%PauseSettings,%Resume,%Leave,%InviteFriends]:
		Styling.button(node,node==%Host or node==%Resume)
	%More.modulate = Styling.GOLD
	%More.pressed.connect(func():
		%MoreOptions.visible = not %MoreOptions.visible
		%Host.get_parent().visible = not %MoreOptions.visible
		%More.text = "Back  ▴" if %MoreOptions.visible else "More  ▾")
	%Settings.pressed.connect(panels.open_settings)
	%PauseSettings.pressed.connect(panels.open_settings)
	panels.card_saved.connect(_card_saved)
	panels.closed.connect(func(): _pending = Callable())
	NetTransport.card_changed.connect(_refresh_identity)
	NetTransport.combat.vitals_changed.connect(func(peer: int):
		if NetTransport.is_local_player(peer) and NetTransport.combat.is_down(peer):
			if construction.active:
				construction.close()
				_update_mouse()
			if evening_view and evening_view.talk.active:
				evening_view.talk.end())
	$HUD/Messages.add_child(identity_label)
	$HUD/Messages.move_child(identity_label,0)
	identity_label.add_theme_constant_override("outline_size",4)
	$HintLayer.add_child(combat_hud)
	$HintLayer.add_child(hint)
	combat_hud.session = self
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.offset_left = 12
	hint.offset_bottom = -14
	Preferences.changed.connect(func(key):
		if key=="hint" and not _entered_id.is_empty():
			var body := get_tree().get_first_node_in_group("local_player")
			if body:
				hint.start(body.world_stamp,body.stable_id))
	menu.resized.connect(_size_title)
	_size_title()

func _size_title() -> void:
	var scroll: ScrollContainer = $Menu/Scroll
	var small := menu.size.y<500
	scroll.offset_left = clampf(menu.size.x*.055,16,84)
	scroll.offset_right = scroll.offset_left+clampf(menu.size.x*.29,190,310)
	scroll.offset_top = 7 if small else 18
	var heading: Label = %Fields.get_node("Heading")
	heading.add_theme_font_size_override("font_size",46 if small else clampi(int(menu.size.y*.123),60,100))
	heading.add_theme_constant_override("line_spacing",-22 if small else -35)
	for control: Button in [%Host,%Join,%Settings,%Quit]:
		control.custom_minimum_size.y = 32 if small else 42

func _begin(action: Callable) -> void:
	if NetTransport.state!=NetTransport.State.IDLE:
		return
	_load_name(%Transport.selected==1)
	if _card_ready or (%Transport.selected == 1 and NetTransport.online_persona().is_empty()):
		action.call()
		return
	_pending = action
	_title_view()
	panels.open_card(Preferences.requested_color if Preferences.requested_color>0 else _slot)

func _card_saved(label: String,shade: int) -> void:
	Preferences.save_look(panels.creator.look,not $HUD.visible)
	Preferences.save_card(label,shade,_prefs_path.get_file().begins_with("steam-") and label==_default_name)
	_card_ready = true
	_remember_name()
	if $HUD.visible:
		NetTransport.edit_card(label,shade,panels.creator.look)
	elif _pending.is_valid():
		var next := _pending
		_pending = Callable()
		next.call()

func _title_view() -> void:
	if _quitting or DisplayServer.get_name()=="headless" or not menu.visible:
		return
	if title_camera:
		$World.show()
		title_camera.make_current()
		return
	var sample := preload("res://world/world_registry.gd").new()
	if not sample.load_layers():
		return
	$World/Objects.display(sample)
	for label in $World/Objects.find_children("*","Label3D",true,false):
		label.hide()
	$World.show()
	title_camera = TitleClearing.new()
	title_camera.setup($World)
	_release_mouse()

func _end_title() -> void:
	if title_camera:
		title_camera.free()
		title_camera = null
	var body := get_tree().get_first_node_in_group("local_player")
	if body and body.orbit:
		body.orbit.camera.make_current()

func _refresh_identity(peer: int) -> void:
	if not NetTransport.is_local_player(peer) or not NetTransport._bodies.has(peer):
		return
	var body: Node = NetTransport._bodies[peer]
	identity_label.text = "●  "+str(body.player_name)
	Preferences.save_look(body.look)
	identity_label.modulate = body.color.lightened(.25)
	if body.requested_color>0 and body.color!=NetTransport.Slots.color_for(body.requested_color):
		var shade := NetTransport.Slots.color_index(body.color.to_html(false))
		var requested := NetTransport.Slots.color_for(body.requested_color)
		var taken := false
		for other in $World/Players.get_children():
			if other != body and other.color == requested:
				taken = true
				break
		var message := "That color is taken. Your village color is %s." if taken else "Your saved village color is %s."
		_color_note = message % panels.COLORS[shade-1]
		_color_note_until = Time.get_ticks_msec()+6500
		notice.text = _color_note
	elif notice.text==_color_note:
		notice.text = ""
		_color_note = ""

func _welcome(body: Node) -> void:
	var line := Label3D.new()
	line.name = "FirstWelcome"
	line.text = "Welcome to the village, %s."%body.player_name
	line.modulate = body.color.lightened(.35)
	line.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	line.no_depth_test = true
	line.font_size = 42
	line.pixel_size = .009
	line.outline_size = 10
	var hearth := $World/Objects.get_node_or_null("hearth-01")
	if not hearth:
		line.free()
		return
	hearth.add_child(line)
	line.position = Vector3.UP * 3.1
	var arrival := ColorRect.new()
	$Overlay.add_child(arrival)
	arrival.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	arrival.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrival.color = Color("#18221ce0")
	var fade := arrival.create_tween()
	fade.tween_property(arrival,"modulate:a",0.0,.65)
	fade.tween_callback(arrival.queue_free)
	line.modulate.a = 0
	var welcome := line.create_tween()
	welcome.tween_property(line,"modulate:a",1.0,.5)
	welcome.tween_interval(4)
	welcome.tween_property(line,"modulate:a",0.0,.8)
	welcome.tween_callback(line.queue_free)
