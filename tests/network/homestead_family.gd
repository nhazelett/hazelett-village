extends Node
## The driver stages player positions. Every interaction goes through the same
## authority, RPCs, save and late-join snapshot as pressing E in the clearing.
const Town = preload("res://world/evening/village_morning.gd")
var directory := OS.get_environment("HV_FAMILY_COMMANDS")
var serial := int(OS.get_environment("HV_FAMILY_START"))
var seat := 0
var busy := false
var denial := ""
var combat_clips: Array[String] = []
var foe_phases := {}

var smoke_probe
var red_box_events := []

func _red_box_seen(finder: String, mine: bool) -> void:
	red_box_events.append({"finder":finder,"mine":mine})

func _enter_tree() -> void:
	# Seed a saved card for a real first connection in the front-door regression.
	if OS.get_environment("HV_FAMILY_CARD")=="1":
		var prefs := preload("res://ui/preferences.gd").new()
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--instance="):
				var slot := int(arg.get_slice("=",1))
				prefs.load_file("user://front-door-%d.cfg"%slot)
				if not prefs.load_card("player-%d"%slot).ready:
					prefs.save_card("Camper %d"%slot,1)
		prefs.free()

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--instance="):
			seat = int(arg.get_slice("=",1))
	NetTransport.build_hint.connect(func(words): denial = words)
	NetTransport.critters.foe_phase_changed.connect(_record_foe_phase)

func _record_foe_phase(id: String, attack: String, phase: String, peer: int, glow: String) -> void:
	var target = NetTransport._bodies.get(peer)
	if not foe_phases.has(id):
		foe_phases[id] = []
	foe_phases[id].append([attack,phase,target.slot if target else 0,glow])

func _process(_dt: float) -> void:
	if busy or NetTransport.state not in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
		return
	if not NetTransport._bodies.has(NetTransport._local_peer) or not $Session.evening_view:
		return
	var file := directory.path_join("%03d-command-%d.json"%[serial+1,seat])
	var reader := FileAccess.open(file,FileAccess.READ)
	if not reader:
		return
	var command: Dictionary = JSON.parse_string(reader.get_as_text())
	reader.close()
	serial += 1
	busy = true
	apply(command)

func apply(command: Dictionary) -> void:
	var town: Dictionary = NetTransport.evening.data.town
	var body = NetTransport._bodies[NetTransport._local_peer]
	var extra := {}
	match str(command.action):
		"gear_pick":
			var choice: Dictionary = command.choices.get(str(seat), {})
			if not choice.is_empty():
				NetTransport.select_gear(choice.kind, choice.get("pick", {}))
		"gear_hits":
			if seat == 1:
				for player in NetTransport._bodies.values():
					if player.stable_id == "local-2":
						# Inject only the host callback, never a client hit RPC.
						for i in 10:
							NetTransport.landed_hit(player.peer_id, "hammer")
						NetTransport.landed_hit(player.peer_id, "sword")
		"gear_progress":
			extra = {"hits":body.gear.hits, "toast":$Session.testing_notice.text}
		"gear_state":
			for player in NetTransport._bodies.values():
				var visual = player.get_node("Settler")
				extra[player.stable_id] = [player.sword.weapon, visual.sword_pick]
		"fitting_room":
			if seat==1:
				var key := InputEventKey.new()
				key.physical_keycode = KEY_F5
				key.pressed = true
				$Session._input(key)
				var room = $Session.fitting_room
				if room:
					room.select(1)
					room.show_pose(6)
					room.use.pressed.emit()
					var site := NetTransport.evening.position_of("board")
					if not site.is_empty():
						var p := NetTransport.Evening.Home.point(site)+Vector3.UP*.9
						extra["board"] = NetTransport.nearby_speaker(p+Vector3.RIGHT*.85)
					extra["height"] = body.get_node("Settler").shape.height
		"choose_porch":
			var card = $Session.panels
			card.open_card(seat)
			card.name_field.text = "Porch %d" % seat
			card.creator.porch_button.pressed.emit()
			card.creator.fields.height[0].value = [155,172,181,195][seat-1]
			card.apply_card.pressed.emit()
		"porch_roster":
			for player in NetTransport._bodies.values():
				var actor = player.get_node("Settler")
				if actor.porch and actor.porch.visible and not actor.mesh.visible and actor.porch.skin == actor.mesh.skin:
					extra[player.stable_id] = actor.appearance
		"leave_fourth":
			pass
		"shapes":
			for player in NetTransport._bodies.values():
				extra[player.stable_id] = player.get_node("Settler").appearance
		"cards":
			var roster := {}
			for player in NetTransport._bodies.values():
				roster[player.stable_id] = [player.player_name,player.color.to_html(false)]
			extra = {"roster":roster,"first":body.first_visit,"note":$Session.notice.text}
		"edit_card":
			if command.seat==seat:
				Preferences.save_card(command.label,command.shade)
				NetTransport.edit_card(command.label,command.shade,command.get("look",{}))
		"inspect":
			var candidates := {}
			for id: String in Town.plots(town):
				var bounds: Array = Town.plots(town)[id]
				if Town.free_plot(town,bounds,NetTransport.registry):
					var p := Town.marker(bounds)
					candidates[id] = [p.x,p.y]
			extra = {"candidates":candidates}
		"prompt":
			var view = $Session.evening_view
			# A19: scenes play by themselves; X skips only a scene this
			# device has seen before. Even seats have seen the welcome.
			if seat%2==0:
				Preferences.mark_seen("mayor_welcome")
			var input := InputEventKey.new()
			input.keycode = KEY_X
			input.pressed = true
			extra.handled = view.handle(input,body.position)
			extra.watching = view.morning.watching
			extra.skipped = view.morning.skipped
		"move":
			if seat == 1:
				for peer: int in NetTransport._bodies:
					var player = NetTransport._bodies[peer]
					if command.targets.has(player.stable_id):
						var coords: Array = command.targets[player.stable_id]
						var p := Town.ground(Town.point(coords))+Vector3.UP*.95
						NetTransport._motion[peer].position = p
						player.correct_pose(p,0)
						if peer != 1:
							NetTransport.correct_move.rpc_id(peer,p,0)
			await get_tree().create_timer(.65).timeout
		"talk":
			if command.targets.has(body.stable_id):
				NetTransport.converse(command.targets[body.stable_id])
		"forest_targets":
			var wild: bool = command.wild
			var targets := {}
			for occupant in int(command.count):
				var angle := TAU*occupant/float(command.count)
				var aim := Vector2.RIGHT.rotated(angle)*(225.0 if wild else 30.0)
				var closest := INF
				for id: String in NetTransport.registry.objects:
					var tree: Dictionary = NetTransport.registry.objects[id]
					if tree.kind!="pine" or id.begins_with("wild-")!=wild or NetTransport.gathering.blocked(tree):
						continue
					var pos := Vector2(tree.pos[0],tree.pos[2])
					var distance := pos.distance_squared_to(aim)
					if distance<closest:
						closest = distance
						targets["local-%d"%(occupant+1)] = {"id":id,"position":[pos.x+1.4,pos.y]}
			extra = targets
		"chop":
			var id: String = command.ids[body.stable_id]
			for i in 6:
				NetTransport.gather(id)
				await get_tree().create_timer(preload("res://world/gathering.gd").swing_ms() / 1000.0 + .05).timeout
			extra["at"] = [body.position.x,body.position.z]
		"forest_state":
			extra = {"sites":NetTransport.gathering.sites,"stockpile":NetTransport.gathering.stockpile}
		"garden_start":
			if seat==1:
				NetTransport.evening.data.index = 2
				NetTransport.gathering.stockpile = {"wood":100,"stone":40}
				NetTransport.evening.configure_sites(NetTransport.registry)
				NetTransport.evening.recheck(NetTransport.registry,body.stable_id,[body.stable_id],0,[0,0,0],1)
				NetTransport._publish_evening()
		"garden_bed":
			if seat==command.seat:
				var p := Town.ground(Town.point(command.aim))
				NetTransport.build("place","garden_bed",p,0,"")
		"garden_line","garden_gate":
			if seat==command.seat:
				var world := NetTransport.registry
				for part: Dictionary in world.objects.values():
					if part.get("piece")!="garden_bed":
						continue
					var corners := NetTransport.FenceLine.guide(part,world)
					if command.action=="garden_line":
						var side := int(command.side)
						NetTransport.draw_fence(corners[side],corners[(side+1)%4])
					else:
						for id: String in world.objects:
							if world.objects[id].get("piece")=="fence":
								NetTransport.build("place","gate",Town.ground(Town.point(command.aim)),0,id)
								break
					break
		"road_lantern":
			if seat==command.seat:
				var aim := Town.ground(Town.point(command.aim))
				NetTransport.build("place","hanging_lantern",aim,0,"")
		"garden_state":
			var records := {}
			for id: String in NetTransport.registry.changes:
				records[id] = NetTransport.registry.objects[id]
			extra = {"pieces":records,"stockpile":NetTransport.gathering.stockpile,"stage":NetTransport.evening.data.index,
				"lit":NetTransport.evening.data.lit,"road":NetTransport.evening.road()}
		"wait_claims":
			while NetTransport.evening.data.town.claims.size() < int(command.count):
				await get_tree().create_timer(.08).timeout
		"night":
			if seat==1:
				# The existing night test exercises the repeating cycle. It begins
				# on the first morning without an authored chapter.
				town.chapter = NetTransport.Days.chapters.size()+1
				NetTransport.gathering.play_seconds = town.start+310
				NetTransport._next_dog_check = 0
				NetTransport._update_dog()
				NetTransport._publish_evening()
		"wait_dog":
			while true:
				var dog: Dictionary = NetTransport.evening.data.town.dog
				if dog.get("resting",false) and dog.who=="local-1" and NetTransport.evening_time()>float(dog.end)+1:
					break
				await get_tree().create_timer(.08).timeout
		"wait_pet":
			while NetTransport.evening.data.town.dog.get("pet_pose","")=="":
				await get_tree().create_timer(.08).timeout
		"build":
			if command.actor==body.stable_id:
				denial = ""
				var aim := Town.ground(Town.point(command.aim))
				NetTransport.build("place","floor",aim,0,"")
				await get_tree().create_timer(.5).timeout
				extra.denied = denial
		"watch_combat":
			for player in NetTransport._bodies.values():
				if player.slot==command.target:
					var animator: AnimationPlayer = player.get_node("Settler").animation
					animator.animation_started.connect(func(clip: StringName): combat_clips.append(String(clip)))
		"combat_damage":
			if seat==1:
				for player in NetTransport._bodies.values():
					if player.slot==command.target:
						extra.hit = NetTransport.apply_hit(player.peer_id,command.amount,"family-probe",command.get("kind","heavy"))
		"combat_hold":
			if seat==command.actor:
				for player in NetTransport._bodies.values():
					if player.slot==command.target:
						NetTransport.combat.request_hold.rpc_id(1,command.kind,player.peer_id)
		"combat_state":
			var target := 0
			for player in NetTransport._bodies.values():
				if player.slot==int(command.get("target",2)):
					target = player.peer_id
					extra.down = player.downed
					extra.position = [player.position.x,player.position.y,player.position.z]
					extra.fall = player._down_fall
					extra.action = str(player.get_node("Settler").action)
			var c := NetTransport.combat
			extra.health = c.get_vitals(target).health
			extra.bags = c.bags
			extra.clips = combat_clips
			extra.prompt = $Session.combat_hud.help.text
			if c.world:
				extra.carried = c.world.carried.get("local-2",[])
				if NetTransport._links.has(target):
					extra.corrections = NetTransport._links[target].corrections
		"combat_loot":
			if seat==1:
				var c := NetTransport.combat
				c.set_drop_collected(true)
				for player in NetTransport._bodies.values():
					if player.slot==2:
						c.add_collected(player.peer_id,{"id":"wood","kind":"material","count":2})
						c.add_collected(player.peer_id,{"id":"axe","kind":"tool","count":1})
		"combat_bag":
			if seat==command.actor:
				NetTransport.combat.take_bag(command.id)
		"combat_testing":
			if seat==1:
				var panels = $Session.panels
				panels.open_settings()
				await get_tree().process_frame
				if command.unlock and not Preferences.testing_enabled():
					panels.testing_unlock.pressed.emit()
				panels.inputs.invulnerable.button_pressed = command.protected
				await get_tree().process_frame
				extra.unlocked = Preferences.testing_enabled()
				extra.protected = Preferences.values.invulnerable
				extra.world_setting = panels.world_options.is_visible_in_tree()
				extra.done_visible = panels.frame.get_global_rect().encloses(panels.settings.get_child(-1).get_global_rect())
				panels.back()
		"red_box_drop":
			if not NetTransport.combat.red_box_found.is_connected(_red_box_seen):
				NetTransport.combat.red_box_found.connect(_red_box_seen)
			if seat==command.actor:
				NetTransport.combat.testing_red_box()
			await get_tree().create_timer(.5).timeout
		"red_box_take":
			if command.actors.any(func(a): return int(a)==seat):
				var id: String = NetTransport.combat.nearby_red_box(body)
				extra.id = id
				extra.feet = [body.position.x,body.position.y,body.position.z]
				if not id.is_empty():
					NetTransport.combat.take_red_box(id)
			await get_tree().create_timer(.8).timeout
		"red_box_read":
			extra.boxes = NetTransport.combat.red_boxes.duplicate(true)
			extra.seen = red_box_events.duplicate(true)
			extra.near = NetTransport.combat.nearby_red_box(body)
			if seat==1:
				extra.held = {}
				for peer: int in NetTransport._bodies:
					var id: String = NetTransport._bodies[peer].stable_id
					extra.held[id] = NetTransport.combat.world.red_boxes_held(id)
		"critters_enable":
			Preferences.set_option("testing_unlocked",true)
		"critter_find":
			if seat==1:
				var critters = NetTransport.critters
				for model in critters.brains.values():
					if model.species==command.species and model.zone==command.zone and model.health>0:
						extra = {"id":model.id,"at":[model.position.x,model.position.z]}
						for i in 12:
							var direction := Vector3.FORWARD.rotated(Vector3.UP,TAU*i/12.0)
							var from: Vector3 = critters._ground(model.position+direction*3.6)
							if critters._valid_place(from):
								extra.approach = [from.x,from.z]
								break
						break
		"critter_key":
			if seat==command.actor:
				var key := InputEventKey.new()
				key.physical_keycode = KEY_F11 if command.get("spawn",false) else KEY_F10
				key.pressed = true
				$Session._input(key)
		"critter_read":
			var model = NetTransport.critters.views.get(command.id)
			if model:
				var target = NetTransport._bodies.get(model.target)
				extra = {"species":model.species,"state":model.state,"target":target.slot if target else 0,
					"health":model.health,"hostile":model.is_in_group("hostile"),"critter":model.is_in_group("critter"),
					"at":[model.position.x,model.position.z],"action":model.latest_action}
			extra.loot = {}
			for id: String in NetTransport.registry.objects:
				var record: Dictionary = NetTransport.registry.objects[id]
				if record.kind=="critter_loot":
					extra.loot[id] = {"at":[record.pos[0],record.pos[2]],"items":record.loot}
			if seat==1:
				extra.carried = NetTransport.combat.world.carried.get("local-2",[])
		"critter_hit":
			if seat==1:
				for player in NetTransport._bodies.values():
					if player.slot==command.actor:
						extra.hit = NetTransport.damage_critter(command.id,command.damage,player.peer_id,command.get("kind","heavy"))
		"critter_take":
			if seat==command.actor:
				extra.position = [body.position.x,body.position.y,body.position.z]
				extra.nearby = NetTransport.registry.nearby(body.position)
				extra.took = NetTransport.critters.take_nearby(body)
		"foe_roster":
			var foes := {}
			for id: String in NetTransport.critters.views:
				var view = NetTransport.critters.views[id]
				if id.begins_with("test-") and view.species in ["thornling","mossback"]:
					foes[id] = {"species":view.species,"health":view.health,"variant":view.variant_path,
						"hostile":view.is_in_group("hostile"),"critter":view.is_in_group("critter"),
						"at":[view.position.x,view.position.z],"phases":foe_phases.get(id,[])}
			var health := {}
			for player in NetTransport._bodies.values():
				health[player.stable_id] = NetTransport.combat.get_vitals(player.peer_id).health
			extra = {"foes":foes,"health":health,"notice":$Session.testing_notice.text}
		"woods_roster":
			var roster := {}
			for id: String in NetTransport.critters.views:
				if not id.begins_with("whisperwood-"):
					continue
				var view = NetTransport.critters.views[id]
				var target = NetTransport._bodies.get(view.target)
				roster[id] = {"species":view.species,"health":view.health,"state":view.state,
					"target":target.slot if target else 0,"at":[view.position.x,view.position.z]}
			extra = {"roster":roster,"at":[body.position.x,body.position.z]}
		"woods_walk":
			if seat==command.actor:
				body.orbit.yaw = 0.0
				var sign_z := signf(float(command.z)-body.position.z)
				var key := "walk_forward" if sign_z < 0.0 else "walk_back"
				var deadline := Time.get_ticks_msec()+8000
				Input.action_press(key)
				if command.get("run",false):
					Input.action_press("run")
				while sign_z*(float(command.z)-body.position.z)>0.0 and Time.get_ticks_msec()<deadline and not body.downed:
					# C4b auto lock-on turns the camera toward a foe; a player walking
					# past keeps steering, so hold the camera straight down the trail.
					body.orbit.yaw = 0.0
					await get_tree().physics_frame
				Input.action_release(key)
				Input.action_release("run")
				extra = {"z":body.position.z,"down":body.downed}
		"woods_strike":
			if seat==command.actor:
				extra = {"pressed":await _woods_strike(body)}
		"combat_f9":
			if seat==command.actor:
				var key := InputEventKey.new()
				key.physical_keycode = KEY_F9
				key.pressed = true
				for i in int(command.count):
					$Session._input(key)
		"combat_spend":
			if seat==1:
				for i in int(command.count):
					NetTransport.spend_stamina(body.peer_id,command.cost)
		"combat_photo":
			if seat==command.actor:
				extra = await _combat_photo(body,command.file)
		"combat_camera":
			if seat==command.actor:
				var before: float = body.orbit.yaw
				var old_mode := Input.mouse_mode
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				var motion := InputEventMouseMotion.new()
				motion.relative = Vector2(25,0)
				motion.screen_relative = motion.relative
				get_viewport().push_input(motion,true)
				await get_tree().process_frame
				Input.mouse_mode = old_mode
				extra.moved = not is_equal_approx(before,body.orbit.yaw)
		"whales":
			extra = load("res://tests/network/whale_probe.gd").run(command, seat)
		"migration":
			extra = load("res://tests/network/firefly_probe.gd").run(command, seat)
		"stag":
			extra = load("res://tests/network/stag_probe.gd").run(command, seat)
		"smoke":
			# Other standalone CI probes copy only this driver.
			if smoke_probe == null:
				smoke_probe = load("res://tests/network/smoke_probe.gd").new()
			extra = smoke_probe.run(command, seat)
		"finish":
			pass
	town = NetTransport.evening.data.town
	var report := {"action":command.action,"seat":seat,"claims":town.claims,"level":town.hearth.level,"points":town.hearth.points,
		"live":NetTransport.welcome_active(),"dog":town.dog,"builds":NetTransport.registry.changes.size(),"extra":extra}
	var name := directory.path_join("%03d-%d.json"%[serial,seat])
	var f := FileAccess.open(name+".tmp",FileAccess.WRITE)
	f.store_string(JSON.stringify(report))
	f.close()
	DirAccess.rename_absolute(name+".tmp",name)
	if command.action=="leave_fourth" and seat==4:
		NetTransport.leave()
		await get_tree().create_timer(.25).timeout
		get_tree().quit()
	if command.action=="finish":
		# Every peer must acknowledge its last snapshot before anyone departs.
		while not FileAccess.file_exists(directory.path_join("close-session")):
			await get_tree().create_timer(.03).timeout
		if seat==1:
			while NetTransport._motion.size()>1:
				await get_tree().create_timer(.05).timeout
		NetTransport.leave()
		$Session._show_menu("")
		await get_tree().create_timer(.15).timeout
		get_tree().quit()
	busy = false

func _woods_strike(body) -> bool:
	body.orbit.yaw = 0.0
	var deadline := Time.get_ticks_msec()+4400
	var keys := ["walk_left","walk_right","walk_forward","walk_back"]
	var reach := false
	while Time.get_ticks_msec()<deadline and not body.downed:
		var gap := INF
		var heading := Vector3.ZERO
		for id: String in NetTransport.critters.views:
			var foe = NetTransport.critters.views[id]
			if id.begins_with("whisperwood-gate-") and foe.health>0.0:
				var delta: Vector3 = foe.position-body.position
				var distance := Vector2(delta.x,delta.z).length()
				if distance < gap:
					gap = distance
					heading = delta
		if gap < 2.75:
			reach = true
			break
		for key in keys:
			Input.action_release(key)
		if absf(heading.x)>0.2:
			Input.action_press("walk_left" if heading.x<0 else "walk_right")
		if absf(heading.z)>0.2:
			Input.action_press("walk_forward" if heading.z<0 else "walk_back")
		await get_tree().physics_frame
	for key in keys:
		Input.action_release(key)
	if reach:
		var input := InputEventKey.new()
		input.physical_keycode = KEY_F10
		input.pressed = true
		$Session._input(input)
	return reach

func _combat_photo(viewer, filename: String) -> Dictionary:
	var target: Vector3 = viewer.position
	var friend: int = NetTransport.combat.nearby_friend(viewer)
	if friend!=0 and not viewer.downed:
		target = NetTransport._bodies[friend].position
	var camera := Camera3D.new()
	add_child(camera)
	camera.fov = 54
	camera.global_position = target+Vector3(-2.7,1.65,3.2)
	camera.look_at(target+Vector3.DOWN*.23)
	get_window().size = Vector2i(1280,720)
	camera.make_current()
	for frame in 10:
		await RenderingServer.frame_post_draw
	var hud = $Session.combat_hud
	var folder := OS.get_environment("HV_C3_CAPTURES")
	var saved := get_viewport().get_texture().get_image().save_png(folder.path_join(filename+".png"))
	camera.queue_free()
	return {"saved":saved==OK,"prompt":hud.help.text,"health_visible":hud.health.modulate.a,"stamina_visible":hud.stamina.modulate.a}
