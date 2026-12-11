extends Node3D
const Story = preload("res://world/evening/first_evening.gd")
const Home = Story.Home
const Props = preload("res://world/evening/evening_props.gd")
const Musician = preload("res://world/evening/musician.gd")
const MorningView = preload("res://world/evening/morning_view.gd")
var morning: MorningView
var _town_layout := ""
const SkyDriver = preload("res://world/sky/sky_driver.gd")
var sky := SkyDriver.new()
var ambience := preload("res://world/sky/ambience.gd").new()
var life := preload("res://world/sky/ambient_life.gd").new()
const Wagon = preload("res://world/evening/evening_wagon.gd")
const Board = preload("res://art/meshy/props/request_board.glb")
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Band = preload("res://world/evening/camp_band.gd")
const Nights = preload("res://world/evening/hearth_nights.gd")
const SEAT_YAW := {"bramble": -.72, "clem": .95}
const Talk = preload("res://world/evening/talk_focus.gd")
## A19: story scenes play for everyone, no button. A scene can be skipped
## only on a device that has already seen it (Preferences "scenes").
const WAGON_SCENE := "wagon_arrival"
const WELCOME_SCENE := "mayor_welcome"
var talk := Talk.new()
var _scene_lock := false
var bramble := Musician.new()
var clem := Musician.new()
var band := Band.new()
var board: Node3D
var wagon: Wagon
var snoring: AudioStreamPlayer3D
var markers := Node3D.new()
var bubble := preload("res://world/evening/speech_bubble.gd").new()
var camera := Camera3D.new()
var hud := CanvasLayer.new()
var tracker := PanelContainer.new()
var title := Label.new()
var objective := Label.new()
var tally := Label.new()
var prompt := Label.new()
var board_panel := PanelContainer.new()
var board_text := Label.new()
var trail := Curve3D.new()
var board_open := false
var watch := false
var arriving := false
var scene_line := 0
var queue := []
var bubble_time := 0.0
var last_stage := -2
var _layout := {}
var gap_ink: StandardMaterial3D
var guides := Node3D.new()
const Fence = preload("res://world/fence_line.gd")
var garden_guide := Node3D.new()
var guide_signature := []
var gap_message := Label.new()
var gap_beacons := MultiMeshInstance3D.new()
var beacon_spots := []
var _spots := []
var tracker_open := true
var fire: Node3D
var _night_env: Environment
var _sun: DirectionalLight3D
var _last_song := ""
var _pose_play := false
var _skip_physics := -1

func set_stage(world: Node3D) -> void:
	for actor in [bramble,clem]:
		add_child(actor)
	var positions := {}
	for id: String in ["bramble","clem"]:
		var actor := bramble if id == "bramble" else clem
		actor.position = Home.point(NetTransport.evening.position_of(id))
		actor.rotation.y = -.72 if id == "bramble" else .95
		if id == "bramble":
			actor.setup(id)
		positions[id] = actor.position
		var seat := Props.kit(self,"bench",actor.position)
		seat.rotation.y = actor.rotation.y
	clem.hide()
	board = Meshy.fit(Board,2.2)
	add_child(board)
	board.position = Home.point(NetTransport.evening.position_of("board"))
	board.rotation.y = .50
	add_child(gap_beacons)
	gap_beacons.multimesh = MultiMesh.new()
	gap_beacons.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var beacon := SphereMesh.new()
	beacon.radius = .115
	beacon.height = .23
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("#ffc878")
	ink.emission_enabled = true
	ink.emission = Color("#ffd081")
	beacon.material = ink
	gap_beacons.multimesh.mesh = beacon
	add_child(garden_guide)
	add_child(guides)
	add_child(markers)
	_build_trail()
	_road()
	add_child(band)
	band.setup(positions)
	add_child(bubble)
	add_child(camera)
	camera.current = false
	add_child(hud)
	_make_hud()
	add_child(talk)
	talk.setup(hud,self)
	fire = world.get_node_or_null("Objects/hearth-01")
	_sun = world.get_node_or_null("Lighting/LastLight")
	var light := world.get_node_or_null("Lighting/Environment") as WorldEnvironment
	if light:
		light.environment = light.environment.duplicate()
		_night_env = light.environment
	add_child(sky)
	sky.setup(_night_env,_sun)
	add_child(ambience)
	add_child(life)
	NetTransport.evening_changed.connect(changed)
	refresh()

func _prepare_arrival() -> void:
	clem.setup("clem")
	wagon = Wagon.new()
	add_child(wagon)
	snoring = AudioStreamPlayer3D.new()
	snoring.bus = &"Effects"
	wagon.add_child(snoring)
	snoring.position = Vector3(0,1,-.7)
	snoring.max_distance = 13
	snoring.unit_size = 2.4
	snoring.volume_db = -11

func _box(panel: PanelContainer, pos: Vector2, right := false) -> VBoxContainer:
	hud.add_child(panel)
	if right:
		panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = pos.x
	panel.offset_top = pos.y
	panel.offset_right = -16 if right else pos.x
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#242820e8")
	style.border_color = Color("#bba06d")
	style.border_width_left = 3
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 9
	style.content_margin_bottom = 10
	style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel",style)
	var v := VBoxContainer.new()
	panel.add_child(v)
	return v

func _make_hud() -> void:
	var v := _box(tracker,Vector2(-352,14),true)
	for label in [title,objective,tally]:
		v.add_child(label)
	title.modulate = Color("#f5d89c")
	title.add_theme_font_size_override("font_size",19)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.custom_minimum_size.x = 294
	tally.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tally.modulate = Color("#c5d6af")
	var list := _box(board_panel,Vector2(25,130))
	list.add_child(board_text)
	board_panel.hide()
	hud.add_child(gap_message)
	gap_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	gap_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	gap_message.offset_top = -122
	gap_message.offset_bottom = -100
	gap_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gap_message.add_theme_constant_override("outline_size",4)
	gap_message.text = "Almost! There's a gap here"
	gap_message.hide()
	hud.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.offset_top = -78
	prompt.offset_bottom = -42
	prompt.add_theme_font_size_override("font_size",19)
	prompt.add_theme_constant_override("outline_size",6)

func refresh() -> void:
	var model := NetTransport.evening
	var s: Dictionary = model.data
	if _layout != s.get("fixture_positions",{}):
		_layout = s.get("fixture_positions",{}).duplicate(true)
		var objects := get_parent().get_node_or_null("Objects")
		var forest := get_parent().get_node_or_null("Forest")
		if forest:
			forest.refresh_scatter(NetTransport.registry)
		if objects:
			objects.refresh_resources(NetTransport.registry.objects.keys())
	if fire:
		fire.fire_strength = 1.2 if s.flags.has("bright_fire") else .33
	var arrived: bool = s.flags.has("wagon_arrived")
	# Get the visiting cast ready during the garden mission, ahead of the
	# lantern scene. A fresh join only needs the board and Bramble at the fire.
	if not wagon and (s.index >= 2 or arrived):
		_prepare_arrival()
	if wagon:
		wagon.visible = arrived
	clem.visible = arrived
	if arrived and not arriving:
		wagon.position = Home.point(NetTransport.evening.position_of("park"))
		wagon.rotation.y = -1.74
		wagon.place_on_road(0,false)
		clem.position = Home.point(NetTransport.evening.position_of("clem"))
		clem.seated = true
		clem.walking = false
		clem.rotation.y = .95
		_snore()
	var m: Dictionary = model.mission()
	if s.town.welcomed:
		if not morning:
			morning = MorningView.new()
			add_child(morning)
		var footprint := str(s.town.claims.keys())+str(s.town.stones)
		if footprint != _town_layout:
			_town_layout = footprint
			get_parent().get_node("Objects").refresh_resources(NetTransport.registry.objects.keys())
			get_parent().get_node("Forest").refresh_scatter(NetTransport.registry)
	tracker.visible = tracker_open and not m.is_empty()
	draw_garden_guide(false)
	var remaining: Array = s.get("feedback",{}).get("spots",[]) if s.index==2 else []
	if remaining!=beacon_spots:
		beacon_spots = remaining.duplicate(true)
		gap_beacons.multimesh.instance_count = remaining.size()
		for i in remaining.size():
			var p := Fence.flat(Home.Build.point(remaining[i]))
			var y := Fence.footing(p,NetTransport.registry,[])
			gap_beacons.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(p.x,y+.52,p.y)))
	show_feedback(s.get("feedback",{}) if tracker.visible else {})
	if tracker.visible:
		title.text = m.title
		objective.text = m.objective
		var report: Dictionary = s.get("feedback",{})
		if report.has("floors"):
			tally.text = "Floor %s · Walls %d/%d · Door %s · Roof %d/%d tiles" % ["✓" if report.floors else "—",report.walls,report.perimeter,"✓" if report.door else "—",report.roof,report.floors]
		elif report.has("bed"):
			tally.text = "Garden bed %s" % ("placed" if report.bed else "needed")
		else:
			tally.text = "%d / %d" % [s.amount,s.goal]
		if not report.get("reasons",[]).is_empty():
			objective.text = " ".join(report.reasons)
	if last_stage != int(s.index):
		last_stage = int(s.index)
	for marker in markers.get_children():
		if marker.has_meta("marker"):
			marker.get_node("Glow").visible = s.index == 3 and not s.lit.has(marker.get_meta("marker"))
	var lines := PackedStringArray(["Village requests",""])
	var i := 1
	for id: String in Story.requests:
		var q: Dictionary = Story.requests[id]
		var receipt: Dictionary = s.board.get(id,{})
		var status := "Accepted  %d / %d" % [receipt.get("amount",0),q.amount] if not receipt.is_empty() else "Press %d to accept" % i
		if receipt.get("done",false):
			status = "Complete"
		lines.append("%s   ·   %s" % [q.title,status])
		lines.append("%s   ·   Reward: %s" % [q.objective,Story.chain.items[q.reward][0]])
		lines.append("")
		i += 1
	var local := get_tree().get_first_node_in_group("local_player")
	if local:
		var items: Dictionary = s.people.get(local.stable_id,{}).get("items",{})
		if not items.is_empty():
			lines.append("Your keepsakes")
			for item: String in items:
				var definition: Array = Story.chain.items[item]
				lines.append("%s   ·   %s" % definition)
			lines.append("")
	lines.append("E or Esc  ·  Close")
	board_text.text = "\n".join(lines)

func draw_garden_guide(enabled: bool) -> void:
	var world := NetTransport.registry
	var beds := []
	if enabled:
		for part: Dictionary in world.objects.values():
			if part.get("piece")=="garden_bed":
				beds.append(Fence.guide(part,world))
	if beds==guide_signature:
		return
	guide_signature = beds
	for child in garden_guide.get_children():
		garden_guide.remove_child(child)
		child.queue_free()
	if beds.is_empty():
		return
	var dots := []
	for corners: Array in beds:
		for i in 4:
			var a: Vector2 = corners[i]
			var b: Vector2 = corners[(i+1)%4]
			var steps := ceili(a.distance_to(b)/.27)
			for j in steps:
				var p := a.lerp(b,float(j)/steps)
				if i==0 and p.distance_to((a+b)*.5)<.55:
					continue
				dots.append(Vector3(p.x,Fence.footing(p,world,[])+.055,p.y))
		var gate: Vector2 = (corners[0]+corners[1])*.5
		var label := Label3D.new()
		label.text = "Gate here"
		label.font_size = 28
		label.pixel_size = .009
		label.visibility_range_end = 22.0
		label.modulate = Color("#f5d49b")
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		garden_guide.add_child(label)
		label.position = Vector3(gate.x,Fence.footing(gate,world,[])+1.28,gate.y)
	var dot := CylinderMesh.new()
	dot.top_radius = .075
	dot.bottom_radius = .075
	dot.height = .025
	dot.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(.98,.83,.56,.73)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot.material = mat
	var view := MultiMeshInstance3D.new()
	view.multimesh = MultiMesh.new()
	view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	view.multimesh.mesh = dot
	view.multimesh.instance_count = dots.size()
	for i in dots.size():
		view.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,dots[i]))
	garden_guide.add_child(view)

func show_feedback(report: Dictionary) -> void:
	var spots: Array = report.get("spots",[])
	if spots == _spots:
		return
	_spots = spots.duplicate(true)
	gap_ink = null
	for old in guides.get_children():
		guides.remove_child(old)
		old.queue_free()
	if report.get("spots",[]).is_empty():
		return
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1,.76,.38,.78)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if report.has("bed"):
		gap_ink = mat
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,mat)
	var count := 0
	for mark: Dictionary in report.spots:
		var p := Home.Build.point(mark)+Vector3.UP*.045
		var size := Vector2(.87,.87) if mark.kind == "roof" else Vector2(.38,.38)
		if mark.kind in ["wall","door","fence"]:
			size = Vector2(.085,.88) if mark.side in ["east","west"] else Vector2(.88,.085)
		var a := Vector3(size.x,0,0)
		var b := Vector3(0,0,size.y)
		var corners := [p-a-b,p+a-b,p+a+b,p-a+b]
		if mark.kind == "roof":
			for index in [0,1,2,0,2,3]:
				mesh.surface_set_color(Color(1,1,1,.23))
				mesh.surface_add_vertex(corners[index])
		mesh.surface_set_color(Color.WHITE)
		for i in 4:
			var first: Vector3 = corners[i]
			var last: Vector3 = corners[(i+1)%4]
			var inset := (p-(first+last)/2).normalized()*.065
			for v: Vector3 in [first,last,last+inset,first,last+inset,first+inset]:
				mesh.surface_add_vertex(v)
		count += 1
	if count:
		mesh.surface_end()
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		guides.add_child(view)

func _build_trail() -> void:
	var route: Array = Story.chain.track.duplicate()
	route[0] = NetTransport.evening.position_of("park")
	route.reverse()
	for pair: Array in route:
		trail.add_point(Home.point(pair))
	var distance := trail.get_baked_length()
	var steps := ceili(distance*2)
	# A10: the road is painted by the meadow ground shader (soft edges, ruts)
	# instead of a flat dirt strip mesh.
	var road := PackedVector2Array()
	for i in steps+1:
		var q := trail.sample_baked(distance*i/steps)
		if road.is_empty() or road[-1].distance_to(Vector2(q.x,q.z)) > 4.0 or i == steps:
			road.append(Vector2(q.x,q.z))
	road.append(Vector2(2.6,1.6)) # on into the Hearth clearing
	Home.Build.Ground.set_paths(road)

func _road() -> void:
	for i in NetTransport.evening.road().size():
		var p := Home.point(NetTransport.evening.road()[i])
		var mark := Node3D.new()
		markers.add_child(mark)
		mark.position = Home.point([p.x-.34,p.z])
		mark.set_meta("marker",i)
		Props.cylinder(mark,Vector3.UP*.73,.075,.063,1.46,"78644e")
		Props.beam(mark,Vector3(0,1.38,0),Vector3(.27,1.38,0),.052,"514e49")
		Props.beam(mark,Vector3(.27,1.38,0),Vector3(.27,1.24,0),.047,"514e49")
		Props.beam(mark,Vector3(.27,1.24,0),Vector3(.21,1.20,0),.045,"514e49")
		var glow := Props.cylinder(mark,Vector3(0,1.28,0),.078,.073,.065,"b99151")
		var patina := Props.material("b99151",true).duplicate() as StandardMaterial3D
		patina.emission_energy_multiplier = .55
		glow.material_override = patina
		glow.name = "Glow"
		glow.hide()

func _snore() -> void:
	if NetTransport.evening.data.town.welcomed:
		if snoring.playing:
			snoring.stop()
		return
	if DisplayServer.get_name() != "headless" and not snoring.playing:
		if not snoring.stream:
			snoring.stream = Props.snore()
		snoring.play()

func changed(lines: Array, arrival: bool) -> void:
	if arrival:
		arriving = true
		watch = true
		talk.end()
		camera.make_current()
		scene_line = 0
		bramble.seated = false
		bramble.set_pose(0)
		queue.clear()
		bubble_time = 0
	for entry: Dictionary in lines:
		if talk.active and not arriving and str(entry.get("speaker","")) == talk.who:
			talk.say(entry)
		else:
			queue.append(entry)
	refresh()

func _say(speaker: String, line: String,addressee := "",shade := "",mood := "",gesture := "") -> void:
	bubble.say(speaker,line,addressee,shade,mood,gesture)
	bubble_time = clampf(1.25+line.length()*.041,2.2,6.0)
	bubble.show()

func _settle() -> void:
	if arriving:
		Preferences.mark_seen(WAGON_SCENE)
	arriving = false
	watch = false
	if camera.current:
		camera.clear_current()
		var body := get_tree().get_first_node_in_group("local_player")
		if body and body.orbit:
			body.orbit.camera.make_current()
	bramble.seated = true
	bramble.rotation.y = -.72
	bramble.set_pose(0)
	refresh()
	clem.set_pose(0)

func _cinema(t: float) -> void:
	var scene: Dictionary = Story.chain.scene
	var length := trail.get_baked_length()
	var along := clampf(t/float(scene.drive_seconds),0,1)*length
	var a := trail.sample_baked(maxf(0,along-.4))
	var b := trail.sample_baked(minf(length,along+.4))
	wagon.position = trail.sample_baked(along)
	wagon.position.y = Home.Build.Ground.height_at(wagon.position.x,wagon.position.z)
	wagon.rotation.y = atan2(b.x-a.x,b.z-a.z)
	wagon.place_on_road(along,t < float(scene.drive_seconds))
	var at_fire := t >= float(scene.seat_seconds)
	if bramble.seated != at_fire:
		bramble.seated = at_fire
		bramble.set_pose(t)
	bramble.rotation.y = -.72 if at_fire else 1.4
	var riding := t < float(scene.drive_seconds)+1
	clem.seated = t < float(scene.drive_seconds)-2 or t >= float(scene.seat_seconds)
	if riding:
		clem.position = wagon.rider_position()
		clem.rotation.y = wagon.rotation.y
	else:
		var from := wagon.to_global(Vector3(-1.40,0,.88))
		var to := Home.point(NetTransport.evening.position_of("clem"))
		var fraction := clampf((t-35)/8,0,1)
		clem.walking = fraction > 0 and fraction < 1
		clem.rotation.y = atan2(to.x-from.x,to.z-from.z) if clem.walking else .95
		clem.position = from.lerp(to,fraction)
		clem.position.y = Home.Build.Ground.height_at(clem.position.x,clem.position.z)
	clem.set_pose(t)
	if t >= 12:
		_snore()
	if watch:
		var target := wagon.position+Vector3.UP*1.4 if riding else (clem.position+bramble.position)*.5+Vector3.UP*1.05
		camera.position = target + (Vector3(-4,2.0,6.5) if riding else Vector3(2.1,1.5,6.2))
		camera.look_at(target)
	while scene_line < scene.lines.size() and t >= float(scene.lines[scene_line][0]):
		var line: Array = scene.lines[scene_line]
		scene_line += 1
		if line[1] == "hint":
			_say("bramble",line[2])
		else:
			_say(line[1],line[2],"","",str(line[3]) if line.size() > 3 else "",str(line[4]) if line.size() > 4 else "")
	if t > 56:
		_settle()

func handle(event: InputEvent, at: Vector3) -> bool:
	if talk.active and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		talk.advance()
		_skip_physics = Engine.get_physics_frames()+2
		return true
	if not event is InputEventKey or not event.pressed or event.echo:
		return false
	if talk.active:
		if event.keycode == KEY_ESCAPE:
			talk.end()
		elif event.keycode in [KEY_E,KEY_SPACE,KEY_ENTER,KEY_KP_ENTER] or event.is_action_pressed("gather_once"):
			talk.advance()
		else:
			return false
		_skip_physics = Engine.get_physics_frames()+2
		return true
	if morning and NetTransport.welcome_active() and not morning.skipped:
		if event.keycode == KEY_X:
			# Only a scene this device has already seen can be skipped.
			if Preferences.seen(WELCOME_SCENE):
				morning.skip()
			else:
				morning.watch()
			return true
	if event.keycode == KEY_T and not board_open:
		tracker_open = not tracker_open
		refresh()
		return true
	if arriving and event.keycode == KEY_X:
		if Preferences.seen(WAGON_SCENE):
			_settle()
		return true
	if board_open:
		if event.keycode in [KEY_1,KEY_2,KEY_3]:
			var index: int = event.keycode-KEY_1
			if index < Story.requests.size():
				NetTransport.converse("board",Story.requests.keys()[index])
		elif event.keycode in [KEY_E,KEY_ESCAPE]:
			board_open = false
			board_panel.hide()
		_skip_physics = Engine.get_physics_frames()+2
		return true
	if event.is_action_pressed("gather_once"):
		var speaker := NetTransport.nearby_speaker(at)
		if speaker == "":
			return false
		_skip_physics = Engine.get_physics_frames()+2
		if speaker == "board":
			board_open = true
			board_panel.show()
			var bell := AudioStreamPlayer3D.new()
			bell.bus = &"Effects"
			board.add_child(bell)
			bell.stream = preload("res://world/camp_sounds.gd").harvest("pickup")
			bell.finished.connect(bell.queue_free)
			bell.play()
		else:
			if speaker in Talk.NAMES:
				var spot := _villager(speaker)
				talk.begin(speaker,get_tree().get_first_node_in_group("local_player"),spot.pos,spot.seated)
			NetTransport.converse(speaker)
		return true
	return false

## Where a villager stands right now, for the conversation camera.
func _villager(id: String) -> Dictionary:
	if id == "mayor" and morning:
		return {"pos":morning.mayor.position,"seated":morning.mayor.get_meta("seated",false)}
	var actor: Musician = bramble if id == "bramble" else clem
	return {"pos":actor.position,"seated":actor.seated}

func _process(delta: float) -> void:
	if gap_ink:
		gap_ink.albedo_color.a = .58 + .32*sin(Time.get_ticks_msec()*.004)
	if not is_visible_in_tree() or not NetTransport.gathering:
		return
	var state: Dictionary = NetTransport.evening.data
	var clock := NetTransport.evening_time()
	_update_sky(state,clock,delta)
	_nightly(state,clock)
	# A16: after the welcome the band plays on Hearth nights, not all day.
	var gathered := Nights.gather(state.town,clock) >= 1.0
	band.update(state.flags if gathered else {},clock)
	if band.active != _last_song or (not arriving and not _pose_play and band.active != ""):
		_last_song = band.active
		_pose_play = true
		bramble.playing = _last_song != ""
		clem.playing = _last_song == "two_old_friends"
	if arriving:
		_cinema(clock-float(state.flags.wagon_arrived))
	if morning and NetTransport.welcome_active() and not morning.skipped and not morning.watching:
		talk.end()
		morning.watch()
	var welcome_live := morning != null and NetTransport.welcome_active() and not morning.skipped
	if morning:
		morning.face_target = Vector3.INF
		if talk.active and talk.who == "mayor":
			var me := get_tree().get_first_node_in_group("local_player") as Node3D
			if me:
				morning.face_target = me.position
		var was_live := welcome_live
		morning.draw(state.town,clock,NetTransport.welcome_active(),wagon.position)
		if was_live and not (NetTransport.welcome_active() and not morning.skipped):
			Preferences.mark_seen(WELCOME_SCENE)
	_lock_for_scene(welcome_live or (arriving and watch))
	bubble_time -= delta
	if bubble_time <= 0:
		if queue.is_empty():
			bubble.hide()
		else:
			var entry: Dictionary = queue.pop_front()
			_say(entry.speaker,entry.text,entry.get("addressee",""),entry.get("color",""),str(entry.get("mood","")),str(entry.get("gesture","")))
	if bubble.visible:
		if bubble.get_meta("speaker") == "mayor" and morning:
			bubble.position = morning.mayor.position + Vector3.UP*1.95
		else:
			var who := clem if bubble.get_meta("speaker") == "clem" else bramble
			bubble.position = who.position + Vector3.UP * (1.37 if who.seated else 1.91)
	var body := get_tree().get_first_node_in_group("local_player") as Node3D
	if not body:
		return
	gap_message.visible = false
	if state.index==2:
		for mark: Dictionary in beacon_spots:
			if mark.kind=="gap" and body.position.distance_to(Home.Build.point(mark))<2.7:
				gap_message.show()
				break
	var speaker := NetTransport.nearby_speaker(body.position)
	if morning:
		var claim: Dictionary = state.town.claims.get(body.stable_id,{})
		tracker.visible = tracker_open and morning.survey.visible and claim.is_empty()
		if tracker.visible:
			title.text = "A place to call your own"
			objective.text = "Walk to a gold flag on the homestead ring. Press E to claim your plot."
			tally.text = ""
	if speaker != "board" and board_open:
		board_open = false
		board_panel.hide()
	if talk.active:
		prompt.text = ""
		tracker.visible = false
		if talk.who in ["bramble","clem"]:
			var actor: Musician = bramble if talk.who == "bramble" else clem
			talk.villager_moved(actor.position,actor.seated)
			if not actor.seated and not actor.walking:
				actor.rotation.y = atan2(body.position.x-actor.position.x,body.position.z-actor.position.z)
		elif talk.who == "mayor" and morning:
			talk.villager_moved(morning.mayor.position,morning.mayor.get_meta("seated",false))
	elif morning and NetTransport.welcome_active() and not morning.skipped:
		prompt.text = "X  ·  Skip" if Preferences.seen(WELCOME_SCENE) else ""
	elif arriving:
		prompt.text = "X  ·  Skip" if Preferences.seen(WAGON_SCENE) else ""
	elif not board_open and speaker != "" and not body.building:
		prompt.text = {"bramble":"E · Talk to Old Bramble","clem":"E · Talk to Clem","board":"E · Read village requests","mayor":"E · Talk to Mayor Hale","baxter":"E · Pet Baxter"}.get(speaker,"E · Plant your homestead flag")
	else:
		prompt.text = ""

## A16: Bramble and Clem spend the day at the garden and the wagon, then
## walk back to their seats for the night (hearth_nights.gd).
func _nightly(state: Dictionary, clock: float) -> void:
	if not state.town.welcomed or arriving:
		return
	for id: String in ["bramble","clem"]:
		var actor: Musician = bramble if id == "bramble" else clem
		if id == "clem" and not clem.visible:
			continue
		var spot := Nights.live(id,NetTransport.evening,NetTransport.registry,clock)
		actor.position = Home.point([spot.pos.x,spot.pos.y])
		actor.rotation.y = SEAT_YAW[id] if spot.seated else float(spot.yaw)
		if actor.seated != bool(spot.seated) or actor.walking != bool(spot.walking):
			actor.seated = spot.seated
			actor.walking = spot.walking
			actor.set_pose(clock)

func _update_sky(state: Dictionary, clock: float, delta: float) -> void:
	# Dusk until the lanterns, then night; after the Mayor's morning, the full day/night cycle.
	var target: Dictionary
	if state.get("town",{}).get("welcomed",false):
		target = SkyDriver.look(clock-float(state.town.start))
	elif last_stage >= 3:
		target = SkyDriver.night_look(clock)
	else:
		target = SkyDriver.dusk_look()
	sky.apply(target,delta,clock)
	ambience.set_night(float(sky.current.get("night",0.0)))
	var me := get_tree().get_first_node_in_group("local_player") as Node3D
	life.update(me.global_position if me else Vector3.ZERO,float(sky.current.get("night",0.0)))

## A19: while a story scene plays, the local player stands still and watches.
func _lock_for_scene(on: bool) -> void:
	var body := get_tree().get_first_node_in_group("local_player")
	if not body:
		return
	if on:
		body.controls_enabled = false
		body.cancel_gather()
	elif _scene_lock:
		var root := get_parent().get_parent() if get_parent() else null
		var pause := root.get_node_or_null("Pause") as CanvasItem if root else null
		body.controls_enabled = not (pause and pause.visible)
	_scene_lock = on
