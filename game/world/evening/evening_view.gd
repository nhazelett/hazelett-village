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
const SEAT_YAW := {"bramble": -1.82, "clem": .95}
const Framing = preload("res://world/evening/scene_framing.gd")
const Talk = preload("res://world/evening/talk_focus.gd")
## A19: story scenes play for everyone, no button. A scene can be skipped
## only on a device that has already seen it (Preferences "scenes").
const WAGON_SCENE := "wagon_arrival"
const WELCOME_SCENE := "mayor_welcome"
var talk := Talk.new()
## Story scenes shot like a show: closeups, letterbox, subtitles, Space = next.
const Shots = preload("res://world/evening/scene_shots.gd")
var cine := Shots.new()
var scene_skip := 0.0 # seconds this device has moved the arrival ahead with Space
var _scene_t := 0.0
var _advanced_at := -1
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
var wagon_parked := false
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
		actor.rotation.y = SEAT_YAW[id]
		positions[id] = actor.position
		actor.bench = Props.kit(self,"bench",actor.position)
		actor.bench.rotation.y = actor.rotation.y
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
	Props.box_collider(backing,bounds.get_center(),Vector3(bounds.size.x*.89,bounds.size.y,bounds.size.z*.66))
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
	add_child(cine)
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
	if not NetTransport.evening.data.town.welcomed:
		wagon.board_mayor()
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
	if arrived and not arriving and NetTransport.evening_time()-float(s.flags.wagon_arrived)>=Story.chain.scene.seat_seconds:
		_stage_wagon(trail.get_baked_length(),false)
		wagon_parked = true
		clem.position = clem.bench.position
		clem.seated = true
		clem.riding = false
		clem.seat_weight = 1.0
		clem.walking = false
		clem.rotation.y = SEAT_YAW.clem
		_snore()
	var m: Dictionary = model.mission()
	if s.town.welcomed:
		if not morning:
			morning = MorningView.new()
			if wagon:
				morning.mayor = wagon.disembark()
			morning.cine = cine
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
		var marker: Array = NetTransport.evening.road()[i]
		var mark := Node3D.new()
		markers.add_child(mark)
		mark.position = NetTransport.RoadPost.base(marker)
		mark.set_meta("marker",i)
		NetTransport.RoadPost.draw(mark)
		var glow := Props.cylinder(mark,Vector3(0,1.62,0),.107,.107,.042,"b99151")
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
		# Cover the host's return to the Hearth and the first camera cut.
		var fade := ColorRect.new()
		fade.color = Color("#19161b")
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(fade)
		fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var dissolve := fade.create_tween()
		dissolve.tween_property(fade,"modulate:a",0.0,.45)
		dissolve.tween_callback(fade.queue_free)
		camera.make_current()
		scene_line = 0
		scene_skip = 0.0
		_advanced_at = -1
		wagon_parked = false
		queue.clear()
		bubble_time = 0
	for entry: Dictionary in lines:
		if talk.active and not arriving and str(entry.get("speaker","")) == talk.who:
			talk.say(entry)
		else:
			queue.append(entry)
	refresh()

func _say(speaker: String, line: String,addressee := "",shade := "",mood := "",gesture := "") -> void:
	if not arriving and speaker in ["bramble","clem"]:
		var listener := get_tree().get_first_node_in_group("local_player") as Node3D
		if listener:
			var actor := clem if speaker == "clem" else bramble
			actor.audience = listener.global_position
	bubble_time = Framing.read_seconds(line)
	if arriving and watch:
		cine.line(speaker,line,mood,gesture,addressee,shade,bubble_time)
		return
	bubble.say(speaker,line,addressee,shade,mood,gesture)
	bubble.show()

func _settle() -> void:
	if arriving:
		Preferences.mark_seen(WAGON_SCENE)
	arriving = false
	watch = false
	bubble.hide()
	cine.hide_words()
	bubble_time = 0.0
	bramble.audience = Vector3.INF
	clem.audience = Vector3.INF
	if camera.current:
		camera.clear_current()
		var body := get_tree().get_first_node_in_group("local_player")
		if body and body.orbit:
			body.orbit.camera.make_current()
	refresh()

func _stage_wagon(along: float, driving: bool) -> void:
	var a := trail.sample_baked(maxf(0,along-1.3))
	var b := trail.sample_baked(minf(trail.get_baked_length(),along+1.3))
	wagon.position = trail.sample_baked(along)
	wagon.position.y = Home.Build.Ground.height_at(wagon.position.x,wagon.position.z)
	wagon.rotation.y = atan2(b.x-a.x,b.z-a.z)
	wagon.place_on_road(along,driving)

func _cinema(t: float) -> void:
	var scene: Dictionary = Story.chain.scene
	var drive := float(scene.drive_seconds)
	var sitting := float(scene.seat_seconds)
	if not wagon_parked:
		_stage_wagon(Wagon.road_distance(trail.get_baked_length(),t,drive),t<drive)
		_stage_clem(t,drive,sitting)
		wagon_parked = t>=sitting
	if t >= drive:
		_snore()
	if not arriving:
		return
	bramble.audience = clem.global_position
	clem.audience = bramble.global_position if not clem.walking and t>=drive else Vector3.INF
	_scene_t = t
	_film_arrival(t,drive)
	if scene_line < scene.lines.size() and t >= float(scene.lines[scene_line][0]):
		# If a peer receives the event late, show the line currently being spoken.
		while scene_line+1 < scene.lines.size() and t >= float(scene.lines[scene_line+1][0]):
			scene_line += 1
		var line: Array = scene.lines[scene_line]
		scene_line += 1
		var speaker: String = line[1]
		if speaker == "hint" and not (arriving and watch):
			speaker = "bramble"
		_say(speaker,line[2],"","",line[3],line[4])
		bubble_time = maxf(0.0,bubble_time-(t-float(line[0])))
	var last: Array = scene.lines.back()
	if t >= float(last[0])+Framing.read_seconds(last[2]):
		_settle()

## Show-style coverage for the arrival: once someone is talking, each line
## cuts to them. Closeups and over-the-shoulders alternate; both cameras stay
## on the same side of the line between Bramble and Clem so nobody seems to
## swap places. Moving people, pointing and the narrator stay on the wide shot.
func _film_arrival(t: float, drive: float) -> void:
	var lines: Array = Story.chain.scene.lines
	var index := scene_line-1
	if index < 0:
		_frame_arrival(t,drive)
		return
	var row: Array = lines[index]
	var who := str(row[1])
	var gesture := str(row[4]) if row.size() > 4 else ""
	if who == "hint" or clem.walking or clem.riding or not cine.on:
		cine.wide()
		_frame_arrival(t,drive)
		return
	var actor: Musician = clem if who == "clem" else bramble
	var other: Musician = bramble if who == "clem" else clem
	var face := Shots.face_of(actor,Shots.FACE.seat if actor.seated else Shots.FACE.stand)
	var them := Shots.face_of(other,Shots.FACE.seat if other.seated else Shots.FACE.stand)
	var side := 1.0 if who == "bramble" else -1.0
	var kind := "two" if gesture == "Point" else ("close" if index%2 == 0 or who != str(lines[index-1][1]) else "shoulder")
	var speakers := (clem.position+bramble.position)*.5+Vector3.UP*1.24
	# Best shot first, then the same idea from the other side, then the others.
	cine.film(camera,func() -> Array:
		# A closeup goes where the face points: seated players face the fire.
		var facing := face+Shots._flat(actor.global_basis.z) if actor.seated else them
		var close := [Shots.closeup(face,facing,side),Shots.closeup(face,facing,-side)]
		var shoulder := [Shots.over_shoulder(face,them,-side),Shots.over_shoulder(face,them,side)]
		if kind == "two":
			return [Shots.two_shot(face,them,side),Shots.two_shot(face,them,-side)]+close
		if kind == "close":
			return close+shoulder
		return shoulder+close,speakers,Vector3(.6,.85,4.5))

## Space during the arrival: jump ahead to the next line (or the end).
func _advance_arrival() -> void:
	var lines: Array = Story.chain.scene.lines
	if scene_line <= 0 or _advanced_at == scene_line:
		return # nothing said yet, or this press already moved us along
	_advanced_at = scene_line
	if scene_line < lines.size():
		scene_skip += maxf(0.0,float(lines[scene_line][0])-_scene_t)
	else:
		var last: Array = lines.back()
		scene_skip += maxf(0.0,float(last[0])+Framing.read_seconds(last[2])-_scene_t)

func _frame_arrival(t: float, drive: float) -> void:
	if t < drive-4.6:
		camera.fov = 46
		var lead := wagon.global_basis.z*1.15
		Framing.frame(camera,wagon.position+lead+Vector3.UP*1.2,Vector3(-3.1,1.24,6.4))
	elif wagon.sleeper and t < drive-2.0:
		# The open back and the ox are on opposite sides of the carriage.
		camera.fov = 45
		var rear := wagon.carriage.to_global(Vector3(.48,1.49,0))
		Framing.frame(camera,rear,-wagon.global_basis.z*2.85 + Vector3.UP*.05)
	elif t < drive:
		camera.fov = 36
		Framing.frame(camera,wagon.rider_position()+Vector3.UP*.79,Vector3(-3.8,.65,-1.4))
	else:
		# Stay on the clear side of the ox until Clem reaches the fire.
		var together := not clem.riding and clem.seated
		var speakers := (clem.position+bramble.position)*.5+Vector3.UP*1.24
		camera.fov = 43
		if together:
			Framing.frame(camera,speakers,Vector3(.6,.85,4.5))
		else:
			Framing.frame(camera,speakers,Vector3(.48,1.1,-6.5))

func _stage_clem(t: float, drive: float, sitting: float) -> void:
	var seat := clem.bench.position
	var step := wagon.to_global(Vector3(-1.25,0,.80))
	step.y = Home.Build.Ground.height_at(step.x,step.z)
	var rider := wagon.rider_position()
	# Follow the same route around the fire as on later Hearth nights.
	var path := Nights.route(Vector2(step.x,step.z),Vector2(seat.x,seat.z))
	var length := 0.0
	for i in path.size()-1:
		length += path[i].distance_to(path[i+1])
	var walk_time := maxf(1.0,length/1.45)
	var walking := clampf((t-(sitting-walk_time))/walk_time,0,1)
	var greeting := atan2(bramble.position.x-step.x,bramble.position.z-step.z)
	clem.riding = t<drive+1.2
	clem.walking = not clem.riding and walking>0 and t<sitting-.40
	clem.seated = t<drive+.6 or t>=sitting-.40
	clem.seat_weight = 1.0-smoothstep(drive,drive+.6,t) if t<drive+.6 else smoothstep(sitting-.40,sitting,t)
	if t<drive:
		clem.position = rider
		clem.rotation.y = wagon.rotation.y
	elif clem.riding:
		var down := smoothstep(drive,drive+1.2,t)
		clem.position = rider.lerp(step,down)+Vector3.UP*.12*sin(PI*down)
		clem.rotation.y = lerp_angle(wagon.rotation.y,greeting,down)
	else:
		var at := Nights.along(path,walking)
		clem.position = Vector3(at.x,0,at.y)
		clem.position.y = Home.Build.Ground.height_at(clem.position.x,clem.position.z)
		var tangent := Nights.along(path,walking+.04)-Nights.along(path,walking-.04)
		var heading := lerp_angle(greeting,atan2(tangent.x,tangent.y),smoothstep(0,.14,walking))
		clem.rotation.y = lerp_angle(heading,SEAT_YAW.clem,smoothstep(.85,1,walking))
	clem.set_pose(t)

func handle(event: InputEvent, at: Vector3) -> bool:
	if talk.active and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		talk.advance()
		_skip_physics = Engine.get_physics_frames()+2
		return true
	var next: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE,KEY_ENTER,KEY_KP_ENTER])
	if next and not talk.active:
		if arriving and watch:
			_advance_arrival()
			return true
		if morning and NetTransport.welcome_active() and not morning.skipped:
			if morning.watching:
				morning.advance()
			else:
				morning.watch()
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
	if state.flags.has("wagon_arrived") and (arriving or not wagon_parked):
		_cinema(maxf(0.0,clock-float(state.flags.wagon_arrived))+scene_skip)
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
		var was_watching := morning.watching
		morning.draw(state.town,clock,NetTransport.welcome_active(),wagon.position)
		if was_watching and not morning.watching:
			Preferences.mark_seen(WELCOME_SCENE)
	_lock_for_scene(welcome_live or (arriving and watch))
	var in_arrival := arriving and watch
	var in_welcome := welcome_live and morning.watching
	var was_on := cine.on
	cine.scene(in_arrival or in_welcome,Preferences.seen(WAGON_SCENE if in_arrival else WELCOME_SCENE))
	if cine.on != was_on:
		_clean_frame(cine.on)
	if cine.on:
		var me := get_tree().get_first_node_in_group("local_player") as Node3D
		var tag := me.get_node_or_null("Name") as Node3D if me else null
		if tag:
			tag.visible = false
	bubble_time -= delta
	if bubble_time <= 0:
		if queue.is_empty():
			bubble.hide()
			if arriving:
				cine.hide_words() # the Mayor's welcome times its own card
			if not arriving and not talk.active:
				bramble.audience = Vector3.INF
				clem.audience = Vector3.INF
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
			actor.audience = body.global_position
			if not actor.seated and not actor.walking:
				actor.rotation.y = atan2(body.position.x-actor.position.x,body.position.z-actor.position.z)
		elif talk.who == "mayor" and morning:
			talk.villager_moved(morning.mayor.position,morning.mayor.get_meta("seated",false))
	elif cine.on:
		prompt.text = "" # the subtitle card shows Space / X
		tracker.visible = false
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

## A clean picture during scenes: the controls card and combat HUD step away.
func _clean_frame(on: bool) -> void:
	var root := get_parent().get_parent() if get_parent() else null
	var hints := root.get_node_or_null("HintLayer") as CanvasLayer if root else null
	var pause := root.get_node_or_null("Pause") as CanvasItem if root else null
	if hints:
		hints.visible = not on and not (pause and pause.visible)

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
