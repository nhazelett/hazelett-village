extends Node3D
const Story = preload("res://world/evening/first_evening.gd")
const Home = Story.Home
const Props = preload("res://world/evening/evening_props.gd")
const Musician = preload("res://world/evening/musician.gd")
const MorningView = preload("res://world/evening/morning_view.gd")
var morning: MorningView
var _town_layout := ""
var _daylight := -1
const Wagon = preload("res://world/evening/evening_wagon.gd")
const Board = preload("res://art/meshy/props/request_board.glb")
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Band = preload("res://world/evening/camp_band.gd")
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
var skipped_arrival := false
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
		actor.rotation.y = -1.82 if id == "bramble" else .95
		positions[id] = actor.position
		var seat := Props.kit(self,"bench",actor.position)
		seat.rotation.y = actor.rotation.y
		actor.bench = seat
		if id == "bramble":
			actor.setup(id)
	clem.hide()
	board = Meshy.fit(Board,2.2)
	add_child(board)
	board.position = Home.point(NetTransport.evening.position_of("board"))
	board.rotation.y = .50
	var backing := StaticBody3D.new()
	backing.name = "BoardBody"
	backing.collision_layer = 5
	board.add_child(backing)
	var board_mesh := board.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var bounds := board.global_transform.affine_inverse()*board_mesh.global_transform*board_mesh.mesh.get_aabb()
	Props.box_collider(backing,bounds.get_center(),Vector3(bounds.size.x*.88,bounds.size.y,bounds.size.z*.65))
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
	camera.fov = 57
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

func _prepare_arrival() -> void:
	clem.setup("clem")
	wagon = Wagon.new()
	add_child(wagon)
	snoring = AudioStreamPlayer3D.new()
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
	if arrived and not arriving and NetTransport.evening_time()-float(s.flags.wagon_arrived)>=Story.chain.scene.seat_seconds:
		wagon.position = Home.point(NetTransport.evening.position_of("park"))
		var end := trail.get_baked_length()
		var direction := trail.sample_baked(end)-trail.sample_baked(end-.4)
		wagon.rotation.y = atan2(direction.x,direction.z)
		wagon.place_on_road(0,false)
		clem.position = Home.point(NetTransport.evening.position_of("clem"))
		clem.seated = true
		clem.riding = false
		clem.seat_weight = 1.0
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
		var marker: Array = NetTransport.evening.road()[i]
		var mark := Node3D.new()
		markers.add_child(mark)
		mark.position = NetTransport.RoadPost.base(marker)
		mark.set_meta("marker",i)
		NetTransport.RoadPost.draw(mark)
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
		scene_line = 0
		skipped_arrival = false
		queue.clear()
		bubble_time = 0
	queue.append_array(lines)
	refresh()

func _say(speaker: String, line: String) -> void:
	var listener := get_tree().get_first_node_in_group("local_player") as Node3D
	if arriving:
		bramble.audience = clem.global_position
		clem.audience = bramble.global_position
	elif listener:
		var actor := clem if speaker=="clem" else bramble
		actor.audience = listener.global_position
	bubble.say(speaker,line)
	bubble_time = Story.Morning.Framing.read_seconds(line)
	bubble.show()

func _dismiss() -> void:
	queue.clear()
	bubble.hide()
	bubble_time = 0
	bramble.audience = Vector3.INF
	clem.audience = Vector3.INF
	watch = false
	if camera.current:
		camera.clear_current()
		var body := get_tree().get_first_node_in_group("local_player")
		if body and body.orbit:
			body.orbit.camera.make_current()

func _settle() -> void:
	arriving = false
	_dismiss()
	refresh()
	clem.set_pose(0)

func _cinema(t: float) -> void:
	var scene: Dictionary = Story.chain.scene
	var length := trail.get_baked_length()
	var phase := clampf(t/float(scene.drive_seconds),0,1)
	# A short braking distance eases the wheels and walking ox to rest together.
	var travel := (phase if phase<=.85 else .85+(phase-.85)*(1.0-(phase-.85)/.30))/.925
	var along := travel*length
	var a := trail.sample_baked(maxf(0,along-.4))
	var b := trail.sample_baked(minf(length,along+.4))
	wagon.position = trail.sample_baked(along)
	wagon.position.y = Home.Build.Ground.height_at(wagon.position.x,wagon.position.z)
	wagon.rotation.y = atan2(b.x-a.x,b.z-a.z)
	wagon.place_on_road(along,t < float(scene.drive_seconds))
	var drive := float(scene.drive_seconds)
	var sitting := float(scene.seat_seconds)
	var riding := t < drive
	var bench := Home.point(NetTransport.evening.position_of("clem"))
	var step := wagon.to_global(Vector3(-1.25,0,.80))
	step.y = Home.Build.Ground.height_at(step.x,step.z)
	var depart := wagon.rider_position()
	var walk_time := maxf(1,step.distance_to(bench)/1.45)
	var walking := clampf((t-(sitting-walk_time))/walk_time,0,1)
	clem.riding = riding or t<drive+1.2
	clem.walking = walking>0 and walking<1
	clem.seated = t<drive+.6 or t>=sitting-.40
	clem.seat_weight = 1.0-smoothstep(drive,drive+.6,t) if t<drive+.6 else smoothstep(sitting-.40,sitting,t)
	if riding:
		clem.position = depart
		clem.rotation.y = wagon.rotation.y
	elif t<drive+1.2:
		var down := smoothstep(drive,drive+1.2,t)
		clem.position = depart.lerp(step,down)+Vector3.UP*.12*sin(PI*down)
		clem.rotation.y = lerp_angle(wagon.rotation.y,atan2(bramble.position.x-step.x,bramble.position.z-step.z),down)
	else:
		clem.position = step.lerp(bench,walking)
		clem.position.y = Home.Build.Ground.height_at(clem.position.x,clem.position.z)
		var greeting := atan2(bramble.position.x-step.x,bramble.position.z-step.z)
		var heading := lerp_angle(greeting,atan2(bench.x-step.x,bench.z-step.z),smoothstep(0,.14,walking))
		clem.rotation.y = lerp_angle(heading,.95,smoothstep(.85,1,walking))
	clem.set_pose(t)
	if t >= drive:
		_snore()
	var speakers := (clem.position+bramble.position)*.5+Vector3.UP*1.08
	if watch:
		var mix := smoothstep(drive,drive+4,t)
		var target := (wagon.position+Vector3.UP*1.35).lerp(speakers,mix)
		Story.Morning.Framing.frame(camera,target,Vector3(-4,1.8,6.5).lerp(Vector3(1.2,1.15,5.4),mix))
	if not arriving or skipped_arrival:
		if arriving and t>=sitting:
			_settle()
		return
	while scene_line < scene.lines.size() and t >= float(scene.lines[scene_line][0]):
		var line: Array = scene.lines[scene_line]
		scene_line += 1
		if line[1] == "hint":
			_say("bramble",line[2])
		else:
			_say(line[1],line[2])
	var last: Array = scene.lines.back()
	if t >= float(last[0])+Story.Morning.Framing.read_seconds(last[2]):
		_settle()

func handle(event: InputEvent, at: Vector3) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo:
		return false
	if morning and NetTransport.welcome_active() and not morning.skipped:
		if event.keycode == KEY_V:
			morning.watch()
			return true
		if event.keycode == KEY_X or (morning.watching and event.keycode == KEY_ESCAPE):
			morning.skip()
			return true
	if event.keycode == KEY_T and not board_open:
		tracker_open = not tracker_open
		refresh()
		return true
	if arriving and not skipped_arrival and event.keycode in [KEY_V,KEY_X] or watch and event.keycode == KEY_ESCAPE:
		if event.keycode == KEY_V:
			watch = true
			camera.make_current()
		else:
			skipped_arrival = true
			_dismiss()
		return true
	if event.keycode == KEY_X and (bubble.visible or not queue.is_empty()):
		_dismiss()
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
	if gap_ink:
		gap_ink.albedo_color.a = .58 + .32*sin(Time.get_ticks_msec()*.004)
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
	if state.flags.has("wagon_arrived"):
		var elapsed := clock-float(state.flags.wagon_arrived)
		if arriving or elapsed<=Story.chain.scene.seat_seconds+.2:
			_cinema(elapsed)
	if morning:
		var is_night := Story.Morning.night(state.town,clock)
		if int(is_night) != _daylight:
			_daylight = int(is_night)
			if _sun:
				_sun.light_energy = .22 if is_night else .88
				_sun.light_color = Color("#9da9cf") if is_night else Color("#ffe5bb")
			if _night_env:
				_night_env.ambient_light_energy = .45 if is_night else .81
				_night_env.background_energy_multiplier = .40 if is_night else .95
				_night_env.fog_light_color = Color("#47485c") if is_night else Color("#a3a6a0")
		morning.draw(state.town,clock,NetTransport.welcome_active(),wagon.position)
	bubble_time -= delta
	if bubble_time <= 0:
		if queue.is_empty():
			if bubble.visible and not arriving:
				bramble.audience = Vector3.INF
				clem.audience = Vector3.INF
			bubble.hide()
		else:
			var entry: Dictionary = queue.pop_front()
			_say(entry.speaker,entry.text)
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
	if morning and NetTransport.welcome_active() and not morning.skipped:
		prompt.text = "X · Skip" if morning.watching else "The Mayor is speaking at the fire, come listen?   V · Watch     X · Skip"
	elif arriving and not skipped_arrival:
		prompt.text = "X  ·  Skip" if watch else "Come watch?   V  ·  Watch     X  ·  Skip"
	elif bubble.visible:
		prompt.text = "X · Skip"
	elif not board_open and speaker != "" and not body.building:
		prompt.text = {"bramble":"E · Talk to Old Bramble","clem":"E · Talk to Clem","board":"E · Read village requests","mayor":"E · Talk to Mayor Hale","baxter":"E · Pet Baxter"}.get(speaker,"E · Plant your homestead flag")
	else:
		prompt.text = ""
