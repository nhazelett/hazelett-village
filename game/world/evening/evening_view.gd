extends Node3D
const Story = preload("res://world/evening/first_evening.gd")
const Home = Story.Home
const Props = preload("res://world/evening/evening_props.gd")
const Musician = preload("res://world/evening/musician.gd")
const Band = preload("res://world/evening/camp_band.gd")
var bramble := Musician.new()
var clem := Musician.new()
var band := Band.new()
var board: Node3D
var wagon: Node3D
var snoring := AudioStreamPlayer3D.new()
var patch := Node3D.new()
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
var guides := Node3D.new()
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
		actor.setup(id)
		positions[id] = actor.position
		var seat := Props.kit(self,"bench",actor.position)
		seat.rotation.y = actor.rotation.y
	clem.hide()
	board = Props.kit(self,"request_board",Home.point(NetTransport.evening.position_of("board")))
	board.rotation.y = .50
	wagon = Props.wagon(self)
	wagon.hide()
	wagon.add_child(snoring)
	snoring.position = Vector3(0,1,-.7)
	snoring.max_distance = 13
	snoring.unit_size = 2.4
	snoring.volume_db = -11
	add_child(guides)
	add_child(markers)
	_build_trail()
	add_child(patch)
	add_child(band)
	band.setup(positions)
	add_child(bubble)
	add_child(camera)
	camera.current = false
	add_child(hud)
	_make_hud()
	fire = world.get_node_or_null("Objects/hearth-01")
	_sun = world.get_node_or_null("Lighting/LastLight")
	var light := world.get_node_or_null("Lighting/Environment") as WorldEnvironment
	if light:
		light.environment = light.environment.duplicate()
		_night_env = light.environment
	NetTransport.evening_changed.connect(changed)
	refresh()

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
	wagon.visible = s.flags.has("wagon_arrived")
	clem.visible = wagon.visible
	if wagon.visible and not arriving:
		wagon.position = Home.point(NetTransport.evening.position_of("park"))
		wagon.rotation.y = -1.74
		clem.position = Home.point(NetTransport.evening.position_of("clem"))
		clem.seated = true
		_snore()
	var m: Dictionary = model.mission()
	tracker.visible = tracker_open and not m.is_empty()
	show_feedback(s.get("feedback",{}) if tracker.visible else {})
	if tracker.visible:
		title.text = m.title
		objective.text = m.objective
		var report: Dictionary = s.get("feedback",{})
		if report.has("floors"):
			tally.text = "Floor %s · Walls %d/%d · Door %s · Roof %d/%d tiles" % ["✓" if report.floors else "—",report.walls,report.perimeter,"✓" if report.door else "—",report.roof,report.floors]
		else:
			tally.text = "%d / %d" % [s.amount,s.goal]
		if not report.get("reasons",[]).is_empty():
			objective.text = " ".join(report.reasons)
	if last_stage != int(s.index):
		if s.index >= 2 and patch.get_child_count() == 0 and not s.patch.is_empty():
			_garden(s.patch)
		if s.index >= 3 and markers.get_child_count() == 0:
			_road()
		last_stage = int(s.index)
		if _sun:
			_sun.light_energy = .26 if last_stage >= 3 else .56
			_sun.light_color = Color("#acafcb") if last_stage >= 3 else Color(.98,.80,.72)
		if _night_env:
			_night_env.ambient_light_color = Color("#8792b6") if last_stage >= 3 else Color(.76,.75,.85)
			_night_env.background_energy_multiplier = .37 if last_stage >= 3 else 1.0
			_night_env.ambient_light_energy = .40 if last_stage >= 3 else .59
			_night_env.fog_light_color = Color("#454557") if last_stage >= 3 else Color(.42,.43,.55)
	for marker in markers.get_children():
		if marker.has_meta("marker"):
			marker.visible = not s.lit.has(marker.get_meta("marker"))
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

func show_feedback(report: Dictionary) -> void:
	var spots: Array = report.get("spots",[])
	if spots == _spots:
		return
	_spots = spots.duplicate(true)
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

func _garden(pair: Array) -> void:
	var center := Home.point(pair)
	for i in 7:
		var p := center + Vector3((i-3)*.24,0,0)
		Props.beam(patch,Home.point([p.x,p.z-.78])+Vector3.UP*.045,Home.point([p.x,p.z+.78])+Vector3.UP*.045,.12,["614b33","795d40"][i%2])
	for x: float in [-1,1]:
		for z: float in [-1,1]:
			var post := Home.point([center.x+x,center.z+z])
			Props.cylinder(patch,post+Vector3.UP*.19,.036,.028,.38,"deb071")

func _build_trail() -> void:
	var route: Array = Story.chain.track.duplicate()
	route[0] = NetTransport.evening.position_of("park")
	route.reverse()
	for pair: Array in route:
		trail.add_point(Home.point(pair))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var distance := trail.get_baked_length()
	var steps := ceili(distance*2)
	var previous := []
	for i in steps+1:
		var d := distance*i/steps
		var p := trail.sample_baked(d)
		var forward := trail.sample_baked(minf(distance,d+.18))-trail.sample_baked(maxf(0,d-.18))
		var across := forward.cross(Vector3.UP).normalized()
		var row := []
		for lane: float in [-1.0,0.0,1.0]:
			var v := p + across*lane*(1.30+.10*sin(d*1.3))
			v.y = Home.Build.Ground.height_at(v.x,v.z)+.029
			row.append(v)
		if i:
			for j in 2:
				for v: Vector3 in [previous[j],row[j+1],row[j],previous[j],previous[j+1],row[j+1]]:
					surface.add_vertex(v)
		previous = row
	surface.generate_normals()
	var dirt := Props.material("786345").duplicate() as StandardMaterial3D
	dirt.cull_mode = BaseMaterial3D.CULL_DISABLED
	var path := MeshInstance3D.new()
	path.mesh = surface.commit()
	path.material_override = dirt
	path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(path)

func _road() -> void:
	for i in NetTransport.evening.road().size():
		var p := Home.point(NetTransport.evening.road()[i])
		var mark := Node3D.new()
		markers.add_child(mark)
		mark.position = p
		mark.set_meta("marker",i)
		var ring := TorusMesh.new()
		ring.inner_radius = .34
		ring.outer_radius = .39
		ring.rings = 16
		ring.ring_segments = 5
		Props.mesh(mark,ring,Vector3.UP*.09,"e2ad68",true)
		Props.cylinder(mark,Vector3.UP*.3,.045,.034,.6,"98754f")
		Props.mesh(mark,BoxMesh.new(),Vector3.UP*.61,"edbe72",true).scale = Vector3(.12,.12,.12)

func _snore() -> void:
	if DisplayServer.get_name() != "headless" and not snoring.playing:
		if not snoring.stream:
			snoring.stream = Props.snore()
		snoring.play()

func changed(lines: Array, arrival: bool) -> void:
	if arrival:
		arriving = true
		scene_line = 0
		bramble.seated = false
		bramble.set_pose(0)
		queue.clear()
		bubble_time = 0
	queue.append_array(lines)
	refresh()

func _say(speaker: String, line: String) -> void:
	bubble.say(speaker,line)
	bubble_time = clampf(1.25+line.length()*.041,2.2,6.0)
	bubble.show()

func _settle() -> void:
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
	clem.set_pose(0)
	refresh()

func _cinema(t: float) -> void:
	var scene: Dictionary = Story.chain.scene
	var length := trail.get_baked_length()
	var along := clampf(t/float(scene.drive_seconds),0,1)*length
	var a := trail.sample_baked(maxf(0,along-.4))
	var b := trail.sample_baked(minf(length,along+.4))
	wagon.position = trail.sample_baked(along)
	wagon.position.y = Home.Build.Ground.height_at(wagon.position.x,wagon.position.z)
	wagon.rotation.y = atan2(b.x-a.x,b.z-a.z)
	for wheel in get_tree().get_nodes_in_group("evening_wheels"):
		wheel.rotation.x = minf(t,float(scene.drive_seconds))*6
	var at_fire := t >= float(scene.seat_seconds)
	if bramble.seated != at_fire:
		bramble.seated = at_fire
		bramble.set_pose(t)
	bramble.rotation.y = -.72 if at_fire else 1.4
	var riding := t < float(scene.drive_seconds)+1
	clem.seated = t < float(scene.drive_seconds)-2 or t >= float(scene.seat_seconds)
	if riding:
		clem.position = wagon.to_global(Vector3(0,1.10,1.02))
	else:
		var from := wagon.to_global(Vector3(-1.40,0,.88))
		var to := Home.point(NetTransport.evening.position_of("clem"))
		clem.position = from.lerp(to,clampf((t-35)/8,0,1))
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
			_say(line[1],line[2])
	if t > 56:
		_settle()

func handle(event: InputEvent, at: Vector3) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo:
		return false
	if event.keycode == KEY_T and not board_open:
		tracker_open = not tracker_open
		refresh()
		return true
	if arriving and event.keycode in [KEY_V,KEY_X] or watch and event.keycode == KEY_ESCAPE:
		if event.keycode == KEY_V:
			watch = true
			camera.make_current()
		else:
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
			board.add_child(bell)
			bell.stream = preload("res://world/camp_sounds.gd").harvest("pickup")
			bell.finished.connect(bell.queue_free)
			bell.play()
		else:
			NetTransport.converse(speaker)
		return true
	return false

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not NetTransport.gathering:
		return
	var state: Dictionary = NetTransport.evening.data
	var clock := NetTransport.evening_time()
	band.update(state.flags,clock)
	if band.active != _last_song or (not arriving and not _pose_play and band.active != ""):
		_last_song = band.active
		_pose_play = true
		bramble.playing = _last_song != ""
		clem.playing = _last_song == "two_old_friends"
	if arriving:
		_cinema(clock-float(state.flags.wagon_arrived))
	bubble_time -= delta
	if bubble_time <= 0:
		if queue.is_empty():
			bubble.hide()
		else:
			var entry: Dictionary = queue.pop_front()
			_say(entry.speaker,entry.text)
	if bubble.visible:
		var who := clem if bubble.get_meta("speaker") == "clem" else bramble
		bubble.position = who.position + Vector3.UP * (1.37 if who.seated else 1.91)
	var body := get_tree().get_first_node_in_group("local_player") as Node3D
	if not body:
		return
	var speaker := NetTransport.nearby_speaker(body.position)
	if speaker != "board" and board_open:
		board_open = false
		board_panel.hide()
	if arriving:
		prompt.text = "X  ·  Skip" if watch else "Come watch?   V  ·  Watch     X  ·  Skip"
	elif not board_open and speaker != "" and not body.building:
		prompt.text = {"bramble":"E  ·  Talk to Old Bramble","clem":"E  ·  Talk to Clem","board":"E  ·  Read village requests"}[speaker]
	else:
		prompt.text = ""
