extends Node3D
## Review scene only. No player, world save, combat controller or network session.
const Settler = preload("studio_settler.gd")
const Villager = preload("studio_villager.gd")
const Fit = preload("studio_fit.gd")
const Audit = preload("motion_audit.gd")
const Stage = preload("stage.gd")
const Desk = preload("desk.gd")
const BUILDS := ["Lean","Muscular","Large","Petite"]
const NATIVE := [184.,184.,184.,164.864,184.,184.,184.,160.08]
const WALK := [1.0284,1.0297,1.0272,.9214,1.0354,1.0277,1.029,.9036]
const RUN := [4.344,4.3479,4.3455,3.8919,4.3426,4.3481,4.3423,3.7775]
const MUSICAL := ["Two Old Friends","First Embers"]
const FPS := 60.
const HOME := "user://Studio"
var stage := Stage.new()
var desk := Desk.new()
var layer := CanvasLayer.new()
var cast := []
var lineup := []
var slots := []
var takes := []
var lead := 0
var second := 1
var twin := {}
var mode := "solo"
var motion := ""
var spot := ""
var other := ""
var playing := true
var rate := 1.
var duration := 1.
var clock := 0.
var left := 0.
var right := 1.
var yaw := .22
var prop := "None"
var marking := false
var bones := false
var sound := false
var audio := []
var playing_song := ""
var scanning := false
var cancel_scan := false
var flag_index := -1
var last_audit := {}
var live := false
var bulk := false
var batch_step := ""
var destination := ""
var job := OS.get_environment("HV_STUDIO_JOB")
var errors := 0
const MOODS := ["Auto","Quiet","Focused","Bright"]
var mood_index := 0
var strength := 100
var comparing := false
var has_acting := false


func _ready() -> void:
	get_tree().auto_accept_quit = true
	get_window().title = "Hazelett Village   /   Animation Studio"
	get_window().min_size = Vector2i(960,540)
	get_window().content_scale_size = Vector2i(1280,720)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	get_viewport().msaa_3d = Viewport.MSAA_4X
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(stage)
	add_child(layer)
	var loading := Label.new()
	layer.add_child(loading)
	loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading.add_theme_font_size_override("font_size",22)
	loading.text = "Opening the animation studio…"
	var folder := OS.get_environment("HV_CHARACTERS")
	if folder.is_empty():
		folder = OS.get_executable_path().get_base_dir().path_join("Characters")
	destination = ProjectSettings.globalize_path(HOME)
	if job != "" and OS.get_environment("HV_FRAMES") != "":
		destination = OS.get_environment("HV_FRAMES")
	DirAccess.make_dir_recursive_absolute(destination)
	await get_tree().process_frame
	for id: String in ["clem","bramble","mayor"]:
		var actor := Villager.new()
		add_child(actor)
		actor.setup(id)
		_register(actor,"Mayor Hale" if id=="mayor" else id.capitalize(),id,{"mayor":180.,"clem":175.,"bramble":165.}[id],-1)
	for i in 8:
		var stem := "HV_%s_%s" % ["M" if i < 4 else "F", BUILDS[i%4]]
		var file := folder.path_join(stem+".glb")
		if FileAccess.file_exists(file):
			loading.text = "Fitting the settlers     %d / 8" % (i+1)
			await get_tree().process_frame
			var actor := Settler.new()
			add_child(actor)
			if actor.setup(file):
				lineup.append(cast.size())
				_register(actor,("Male" if i<4 else "Female")+"   /   "+BUILDS[i%4],file,NATIVE[i],i)
			else:
				actor.free()
				push_warning("Could not open "+stem)
	# A previous or newly exported rig can be dropped here for an A/B review.
	var alternates := folder.path_join("Takes")
	if DirAccess.dir_exists_absolute(alternates):
		for file in DirAccess.get_files_at(alternates):
			if file.get_extension().to_lower() == "glb":
				var actor := Settler.new()
				add_child(actor)
				var path := alternates.path_join(file)
				if actor.setup(path):
					_register(actor,file.get_basename(),path,actor.profile.get("sourceHeightM",0.)*100.,-2)
				else:
					actor.free()
	loading.queue_free()
	for i in 2:
		var source := AudioStreamPlayer.new()
		add_child(source)
		source.volume_db = -9.
		audio.append(source)
	layer.add_child(desk)
	desk.action.connect(_action)
	var labels := cast.map(func(c): return c.label)
	desk.options("actor",labels,lead)
	desk.options("other",labels,second)
	desk.refs.line.disabled = lineup.is_empty()
	desk.refs.line.tooltip_text = "%d / 8 external rigs loaded" % lineup.size()
	has_acting = "movement_amount" in cast[0].node.get("_actor")
	live = true
	_rebuild(true)
	if lineup.size() < 8:
		_notice("Loaded %d / 8 core settlers. Check the Characters folder." % lineup.size())
	if job != "":
		call_deferred("_test")


func _register(actor: Node3D, label: String, source: String, cm: float, build: int) -> void:
	actor.hide()
	cast.append({"node":actor,"label":label,"source":source,"native":cm,"height":cm,"build":build,"fit":null})


func _duplicate_actor() -> Dictionary:
	if not twin.is_empty() and twin.source == cast[lead].source:
		return twin
	if not twin.is_empty():
		twin.node.free()
	twin = cast[lead].duplicate()
	var actor: Node3D = Villager.new() if twin.build==-1 else Settler.new()
	add_child(actor)
	actor.call("setup",twin.source)
	twin.node = actor
	twin.fit = null
	return twin


# Use property checks so the studio also runs against builds without profiles.
func _acting_controls() -> void:
	var show_controls := has_acting and lead == 0 and mode != "line"
	if not show_controls or mode != "pair" or second != lead or motion != other:
		comparing = false
	for key in ["acting_bar","acting_title","mood","gain_label","gain","amount","acting","cue"]:
		desk.refs[key].visible = show_controls
	desk.refs.hint.visible = not show_controls
	desk.options("mood", MOODS, mood_index)
	desk.refs.acting.text = "Back to solo" if comparing else "Compare original"
	desk.paint(desk.refs.acting, comparing)
	desk.refs.other.disabled = comparing
	desk.refs.otherclip.disabled = comparing
	_apply_acting()


func _apply_acting() -> void:
	desk.refs.gain.set_value_no_signal(strength)
	desk.refs.amount.text = str(strength) + "%"
	if not has_acting: return
	for i in slots.size():
		if slots[i].source != "clem": continue
		var human: Node = slots[i].node.get("_actor")
		var original := comparing and i == 0
		human.set("movement_amount", 0.0 if original else strength / 100.0)
		human.set("movement_mood", StringName(MOODS[mood_index].to_lower()))


func _rebuild(restart: bool) -> void:
	for c in slots:
		c.node.hide()
		if c.fit: c.fit.clear()
	slots = [cast[lead]]
	if mode == "pair":
		slots.append(cast[second] if second!=lead else _duplicate_actor())
	elif mode == "line":
		slots = lineup.map(func(i): return cast[i])
	var clips: Array = cast[lead].node.clips()
	if mode == "line":
		for c in slots:
			clips = clips.filter(func(s):return c.node.clips().has(s))
	if not clips.has(motion):
		motion = clips[0]
	desk.options("clip",clips,clips.find(motion))
	desk.refs.actor.select(lead)
	desk.refs.actor.disabled = mode=="line"
	if mode=="line": desk.refs.actor.text = "All settlers   /   %d" % slots.size()
	desk.refs.actor.tooltip_text = cast[lead].label
	if mode == "pair":
		var choices: Array = slots[1].node.clips()
		if not choices.has(other):
			other = motion if choices.has(motion) else choices[0]
		desk.refs.other.select(second)
		desk.options("otherclip",choices,choices.find(other))
	takes.clear()
	for i in slots.size():
		var c: Dictionary = slots[i]
		c.node.show()
		c.node.scale = Vector3.ONE * _ratio(c)
		takes.append(other if mode=="pair" and i==1 else motion)
		if not c.fit:
			c.fit = Fit.new()
			c.fit.configure(c.node.skeleton,c.node)
	var fits: Array = cast[lead].fit.options()
	if not fits.has(prop): prop = "None"
	desk.options("prop",fits,fits.find(prop))
	for c in slots:
		c.fit.select(prop)
	for key in ["other","otherclip","b"]:
		desk.refs[key].visible = mode=="pair"
	for key in ["height_label","height","cm","prop_label","prop"]:
		desk.refs[key].visible = mode!="pair"
	desk.refs.height.editable = mode=="solo" and cast[lead].build>=0
	desk.refs.height.set_value_no_signal(cast[lead].height)
	desk.refs.cm.text = "%d cm" % roundi(cast[lead].height) if mode=="solo" and cast[lead].native>0 else "Native"
	desk.refs.hint.text = "Drag to turn     ·     Scroll to zoom     ·     Right drag to pan     ·     H hides controls"
	desk.refs.height_label.text = "Height" if desk.refs.height.editable else "Rig height"
	desk.refs.view.text = "03    CAMERA" if mode=="pair" else "02    CAMERA"
	desk.refs.motion.text = "04    MOTION CHECK" if mode=="pair" else "03    MOTION CHECK"
	for key in ["solo","pair","line"]:
		desk.paint(desk.refs[key],key==mode)
	_acting_controls()
	stage.arrange(slots.size(),takes.all(func(s):return s in MUSICAL or s=="Sit"))
	if "Jump" in takes or "Fall" in takes:
		stage.extent = 3.05
		stage.focus = 1.14
		desk.refs.hint.text = "Airborne pose preview     ·     No controller trajectory or ground test"
	if "Gait changes" in takes:
		desk.refs.hint.text = "Stand    /    Walk    /    Run    /    Walk    /    Stand         ·         0.24 s studio blends"
	duration = cast[lead].node.duration(motion)
	if restart:
		clock = (36.5 if has_acting and lead==0 else 18.) if motion=="Two Old Friends" else 0.
		left = 0.
		right = duration
		stage.pan_x = 0.
		stage.offset = 0.
		stage.zoom = 1.
		desk.marker = Vector2(-1,-1)
		desk.input_note.clear()
		marking = false
		desk.paint(desk.refs.mark,false)
	desk.refs.audio.disabled = motion not in MUSICAL
	desk.refs.audio.tooltip_text = "Music is available at 1× on a song" if motion not in MUSICAL or rate!=1. else "Toggle the soundtrack"
	_invalidate()
	_display()
	_sound(true)


func _ratio(c: Dictionary) -> float:
	return c.height / c.native if c.build>=0 and mode!="line" else 1.


func _invalidate() -> void:
	spot = ""
	flag_index = -1
	desk.flags = []
	desk.refs.next.disabled = true
	last_audit = {}
	_notice("")


func _review_label(i: int) -> String:
	if comparing: return "Clem A" if i == 0 else "Clem B"
	return slots[i].label


func _display() -> void:
	var full := not layer.visible
	stage.frame(Vector2(1280,720),0 if full else Desk.WIDTH,0 if full else Desk.BOTTOM,0 if full else Desk.TOP)
	desk.shots = []
	desk.skeleton_lines.clear()
	for i in slots.size():
		var actor: Node3D = slots[i].node
		actor.position = stage.stands[i].position
		actor.rotation.y = yaw
		var len_s: float = actor.call("duration",takes[i])
		var phase := clock * len_s / duration if mode=="line" else fposmod(clock,len_s)
		if takes[i] == motion:
			phase = minf(clock,len_s-.00001) if mode!="line" else minf(phase,len_s-.00001)
		actor.call("seek",takes[i],phase)
		if takes[i] in ["Jump","Fall"]:
			# These clips are authored without controller lift. Leave room
			# to see the legs throughout the full airborne pose.
			actor.position.y += .24
		if bones: _lines(actor.get("skeleton"))
		if mode!="solo":
			var screen := stage.camera.unproject_position(actor.position) - desk.board.position
			var s: String = slots[i].label
			if comparing:
				s = "A    /    Original" if i==0 else "B    /    Clem   ·   %s   %d%%" % [MOODS[mood_index],strength]
			elif mode=="line":
				s = ("M" if slots[i].build < 4 else "F") + " · " + BUILDS[slots[i].build%4]
			else:
				s = ("A   " if i==0 else "B   ")+s+"   /   "+takes[i]
			desk.shots.append({"text":s,"pos":Vector2(screen.x,39),"focus":_review_label(i)==spot})
	desk.board.queue_redraw()
	desk.update_clock(clock,duration,left,right)
	desk.refs.play.text = "Pause" if playing else "Play"


func _lines(skeleton: Skeleton3D) -> void:
	for i in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(i)
		if parent < 0 or str(skeleton.get_bone_name(parent)).to_lower()=="root": continue
		for bone: int in [parent,i]:
			var world := skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)
			desk.skeleton_lines.append(stage.camera.unproject_position(world)-desk.board.position)


func _process(delta: float) -> void:
	if not live or scanning or bulk or not playing: return
	clock += delta * rate
	var loop := clock >= right
	if loop or clock < left:
		clock = left + fposmod(clock-left,maxf(right-left,.001))
	_display()
	_sound(loop)


func _sound(force := false) -> void:
	var next := motion if sound and rate==1. and playing and motion in MUSICAL and not scanning else ""
	if next==playing_song and not force:
		if next!="" and audio[0].playing and absf(audio[0].get_playback_position()-clock)>.16:
			for player in audio:
				if player.playing: player.seek(clock)
		return
	playing_song = next
	for i in 2:
		var player: AudioStreamPlayer = audio[i]
		player.stop()
		player.stream = null
		if next=="" or (next=="First Embers" and i==1):
			continue
		var path: String = "res://audio/music/"+Villager.SONGS[next]+"_"+("banjo" if i==0 else "fiddle")+".ogg"
		if ResourceLoader.exists(path):
			player.stream = load(path)
			if clock < player.stream.get_length(): player.play(clock)


func _action(key: String, value = null) -> void:
	if key=="exit":
		_quit()
		return
	if scanning:
		if key=="audit": cancel_scan = true
		return
	match key:
		"cue":
			motion = "Two Old Friends"
			if comparing: other = motion
			playing = true
			rate = 1.
			desk.refs.rate.select(3)
			_rebuild(true)
			left = 36.5
			right = 48.5
			clock = left
			_sound(true)
		"acting":
			comparing = not comparing
			mode = "pair" if comparing else "solo"
			second = lead
			other = motion
			_rebuild(false)
		"gain","mood":
			if key=="gain": strength = int(value)
			else:
				mood_index = int(value)
				desk.refs.mood.select(mood_index)
				desk.refs.mood.tooltip_text = MOODS[mood_index]
			_apply_acting()
			_invalidate()
		"solo","pair","line":
			comparing = false
			mode = key
			if mode=="line": lead = lineup[0]
			elif mode=="pair":
				second = 1-lead if lead < 2 else (lead+1)%cast.size()
				other = motion
			_rebuild(mode=="line")
		"actor","other":
			if comparing: mode = "solo"
			comparing = false
			if key=="actor": lead = value
			else:
				second = value
				other = motion
			_rebuild(key=="actor")
		"clip","otherclip":
			if key=="clip":
				motion = desk.refs.clip.get_item_text(value)
				other = motion
			else: other = desk.refs.otherclip.get_item_text(value)
			_rebuild(key=="clip")
		"height":
			cast[lead].height = float(value)
			_rebuild(false)
		"prop":
			prop = desk.refs.prop.get_item_text(value)
			_rebuild(false)
		"light": stage.light(value)
		"play","pause":
			playing = not playing if key=="play" else false
			if playing:
				marking = false
				desk.marker = Vector2(-1,-1)
				desk.paint(desk.refs.mark,false)
				if clock >= right or clock<left: clock = left
		"seek","prev","step":
			playing = false
			clock = clampf(float(value) if key=="seek" else (roundf(clock*FPS)+(1 if key=="step" else -1))/FPS,0.,duration)
		"rate":
			rate = .25 * (int(value)+1)
			desk.refs.audio.tooltip_text = "Music plays only at 1×" if rate!=1. else "Toggle the soundtrack"
			if sound and rate!=1.: _notice("Slow playback is silent.")
		"in": left = minf(clock, right-1./FPS)
		"out": right = maxf(clock,left+1./FPS)
		"clear":
			left = 0.
			right = duration
		"audio":
			sound = not sound
			desk.paint(desk.refs.audio,sound)
			if sound and rate!=1.: _notice("Music plays at 1×.")
		"orbit":
			if marking: return
			yaw += value.x*.009
			stage.pitch = clampf(stage.pitch+value.y*.005,-.18,1.26)
		"pan":
			stage.pan_x -= value.x * stage.camera.size / 720.
			stage.offset += value.y * stage.camera.size / 720.
		"zoom": stage.zoom = clampf(stage.zoom * float(value),.56,5.)
		"front","angle","side","reset":
			yaw = {"front":0.,"angle":.68,"side":PI*.5,"reset":.22}[key]
			stage.pitch = .11
			stage.pan_x = 0.
			stage.offset = 0.
			stage.zoom = 1.
			if key=="reset":
				for c in slots: c.height = c.native
				_rebuild(false)
		"face":
			stage.zoom = 2.18
			stage.offset = .34 if stage.focus<.9 else (.61*_ratio(cast[lead]))
			stage.pitch = .035
		"bones":
			bones = not bones
			desk.paint(desk.refs.bones,bones)
		"mark":
			marking = not marking
			playing = false
			desk.marker = Vector2(-1,-1)
			desk.paint(desk.refs.mark,marking)
			_notice("Click on the problem spot, add a note and save the frame." if marking else "")
		"pick":
			if marking: desk.marker = value
		"all":
			_batch()
			return
		"audit":
			_scan()
			return
		"next":
			if not desk.flags.is_empty():
				flag_index = (flag_index+1)%desk.flags.size()
				var f: Dictionary = desk.flags[flag_index]
				playing = false
				clock = clampf(f.get("peak_time",f.time),0,duration)
				spot = f.actor
				var value_text := "%.1f°" % f.value if f.code.ends_with("_deg") else "%.1f cm" % (f.value*100)
				_notice("%d / %d     %s    •    %s    •    %s  %s" % [flag_index+1,desk.flags.size(),spot,f.message,f.side,value_text])
		"capture":
			_capture()
			return
		"files": OS.shell_open(destination)
		"load":
			_select_frame()
			return
		"help":
			playing = false
			var help := AcceptDialog.new()
			help.title = "Review controls"
			help.dialog_text = "Choose a character and action on the left. Compare uses A’s clock.\nLineup aligns the settlers at the same point in each stride.\n\nSpace     Play or pause                 Left / Right     One frame\n[   ]          Set the loop range         H                       Hide controls\nWheel     Zoom                                Drag                 Turn and tilt\nRight drag     Pan vertically          Ctrl + S             Save review\n\nCheck clip measures the current action. Next jumps to a flag.\nMarks are suggestions for visual review. Song audio plays at 1×.\nReports opens your saved PNG and JSON files."
			desk.add_child(help)
			help.close_requested.connect(help.queue_free)
			help.confirmed.connect(help.queue_free)
			help.popup_centered()
	if key in ["seek","prev","step","next","orbit","pan","zoom","front","side","angle","reset","face","height"]:
		desk.marker = Vector2(-1,-1)
	_display()
	_sound()


func _input(e: InputEvent) -> void:
	if not live or not (e is InputEventKey and e.pressed): return
	if scanning and e.keycode!=KEY_ESCAPE: return
	if e.keycode==KEY_S and e.ctrl_pressed:
		_action("capture")
	elif desk.input_note.has_focus():
		if e.keycode==KEY_ESCAPE: desk.input_note.release_focus()
		else: return
	elif e.keycode==KEY_H:
		layer.visible = not layer.visible
		_display()
	elif e.keycode==KEY_ESCAPE:
		if scanning: cancel_scan = true
		elif not layer.visible:
			layer.show()
			_display()
		else: _quit()
	elif e.keycode in [KEY_SPACE,KEY_LEFT,KEY_RIGHT,KEY_BRACKETLEFT,KEY_BRACKETRIGHT]:
		if e.echo and e.keycode==KEY_SPACE: return
		_action({KEY_SPACE:"play",KEY_LEFT:"prev",KEY_RIGHT:"step",KEY_BRACKETLEFT:"in",KEY_BRACKETRIGHT:"out"}[e.keycode])
	else: return
	get_viewport().set_input_as_handled()


func _notice(message: String) -> void:
	desk.refs.notice.text = message
	desk.refs.notice.tooltip_text = message


func _metadata() -> Dictionary:
	var players := []
	for i in slots.size():
		var c: Dictionary = slots[i]
		players.append({"name":c.label,"source":c.source.get_file(),"clip":takes[i],"height_cm":c.native*_ratio(c),
			"seconds":clock*c.node.duration(takes[i])/duration if mode=="line" else (clock if takes[i]==motion else fposmod(clock,c.node.duration(takes[i])))})
	var lens := {"yaw":yaw,"pitch":stage.pitch,"zoom":stage.zoom,"pan":stage.offset,"pan_x":stage.pan_x,"light":desk.refs.light.text}
	return {"schema":1,"view":mode,"actors":players,"frame_60":roundi(clock*60),"time":clock,"length":duration,
		"rate":rate,"loop":[left,right],"prop":prop,"skeleton":bones,"camera":lens,"note":desk.input_note.text,
		"mark_1280x720":[desk.marker.x+Desk.WIDTH,desk.marker.y+Desk.TOP] if desk.marker.x>=0 else [],
		"acting":{"mood":MOODS[mood_index],"strength":strength if has_acting else 0,"compare":comparing},
		"engine":Engine.get_version_info().string}


func _filename(kind: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":","-")
	return destination.path_join("%s-%s-%s-%d" % [kind,cast[lead].label.validate_filename().replace(" ",""),stamp,Time.get_ticks_msec()])


func _json(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path+".json",FileAccess.WRITE)
	if not f: return false
	f.store_string(JSON.stringify(data,"  "))
	f.flush()
	return f.get_error()==OK


func _capture() -> void:
	_action("pause")
	desk.input_note.release_focus()
	var data := _metadata()
	var path := _filename("Frame")
	last_capture = path
	if not last_audit.is_empty(): data["review"] = last_audit
	await RenderingServer.frame_post_draw
	var ok := get_viewport().get_texture().get_image().save_png(path+".png")==OK and _json(path,data)
	_notice("Saved the frame and settings. Open Reports to find them." if ok else "Could not save. Check the review folder.")
	if not ok: errors += 1


func _speed(c: Dictionary, s: String) -> float:
	if c.build!=-1 and s in ["Walk","Run"]:
		var field := "walkMps" if s=="Walk" else "runMps"
		if c.node.profile.has(field): return float(c.node.profile[field])*_ratio(c)
	if c.build>=0:
		if s=="Walk": return WALK[c.build]*_ratio(c)
		if s=="Run": return RUN[c.build]*_ratio(c)
	if c.build==-1 and s=="Walk": return .82*c.native/180.
	return 0.


func _scan() -> void:
	scanning = true
	playing = false
	_sound(true)
	cancel_scan = false
	_invalidate()
	desk.refs.audit.text = "Cancel"
	for c in desk.refs.values():
		if c is BaseButton and c!=desk.refs.audit and c!=desk.refs.exit:
			c.set_meta("was_disabled",c.disabled)
			c.disabled = true
	desk.refs.height.editable = false
	desk.refs.gain.editable = false
	var reports := []
	var flags := []
	for i in slots.size():
		var c: Dictionary = slots[i]
		var actor: Node3D = c.node
		var clip: String = takes[i]
		var span: float = actor.call("duration",clip)
		if mode=="pair": span = minf(span,duration)
		var speed := _speed(c,clip)
		var audit := Audit.new()
		audit.configure(c.node.skeleton,actor,clip,c.node.guard)
		var ground := clip not in ["Jump","Fall","Gait changes"] and (clip not in ["Walk","Run"] or speed>0.)
		var n := ceili(span*FPS-.0001)
		if clip in ["Stand","Walk","Run"] and span>=actor.call("duration",clip): n += 1
		for j in n:
			if cancel_scan: break
			var t := j/FPS
			actor.position = stage.stands[i].position
			actor.call("seek",clip,fposmod(t,span) if t>=span-.000001 else t)
			# Virtual ground travel for in-place clips. Restore before draw.
			actor.position += actor.basis.z.normalized() * speed * t
			var grip: Dictionary = actor.call("grip")
			audit.sample(t,0. if ground else NAN,grip)
			actor.position = stage.stands[i].position
			if j%30==0:
				_notice(batch_step+"Checking %s   /   %s      %d%%" % [c.label,clip,roundi(100.*j/n)])
				await get_tree().process_frame
		if cancel_scan: break
		var report := audit.summary()
		report["actor"] = _review_label(i)
		if has_acting and c.source=="clem":
			report["acting"] = {"mood":MOODS[mood_index],"strength":0 if comparing and i==0 else strength}
		report["travel_mps"] = speed
		report["ground_checked"] = ground
		reports.append(report)
		for item in report.flags:
			var flag: Dictionary = item.duplicate()
			flag.actor = _review_label(i)
			var at: float = flag.get("peak_time",flag.time)
			if mode=="line": at *= duration/span
			if at<=duration:
				flag.peak_time = at
				flags.append(flag)
	for c in desk.refs.values():
		if c.has_meta("was_disabled"):
			c.disabled = c.get_meta("was_disabled")
			c.remove_meta("was_disabled")
	desk.refs.height.editable = mode=="solo" and cast[lead].build>=0
	scanning = false
	desk.refs.gain.editable = true
	desk.refs.audit.text = "Check clip"
	if cancel_scan:
		_notice("Check cancelled")
	else:
		flags.sort_custom(func(a,b):return a.peak_time<b.peak_time)
		desk.flags = flags
		desk.refs.next.disabled = flags.is_empty()
		last_audit = {"actors":reports,"configuration":_metadata()}
		if bulk or _json(_filename("Audit"),last_audit):
			_notice("Checked %d   •   %d flags for review.   %s" % [reports.size(),flags.size(),"Use Next to inspect." if not flags.is_empty() else "Details in Reports."])
		else:
			errors += 1
			_notice("Could not save the audit.")
	_display()


func _quit() -> void:
	live = false
	playing = false
	_sound(true)
	get_tree().quit(errors)


var last_capture := ""


func _select_frame() -> void:
	_action("pause")
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.current_dir = destination
	picker.title = "Open a saved studio frame"
	picker.add_filter("*.json","Studio settings")
	desk.add_child(picker)
	picker.file_selected.connect(func(path):
		if not _restore(path): _notice("Choose a frame JSON with matching actors and clips.")
		picker.queue_free())
	picker.canceled.connect(picker.queue_free)
	picker.popup_centered(Vector2i(775,454))


func _restore(path: String) -> bool:
	var saved = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _apply_frame(saved)


func _apply_frame(saved: Variant) -> bool:
	if not saved is Dictionary or saved.get("schema")!=1 or not saved.get("actors") is Array:
		return false
	var data: Dictionary = saved
	if not data.get("view") in ["solo","pair","line"] or not data.get("camera") is Dictionary:
		return false
	var required := 1 if data.view=="solo" else (2 if data.view=="pair" else lineup.size())
	if data.actors.size()!=required or required<1: return false
	var ids := []
	for part in data.actors:
		if not part is Dictionary: return false
		var id := -1
		for i in cast.size():
			if cast[i].source.get_file()==part.get("source") and cast[i].label==part.get("name"):
				id = i
				break
		if id<0 or not cast[id].node.clips().has(part.get("clip")): return false
		ids.append(id)
	if data.view=="line" and ids!=lineup: return false
	var lens: Dictionary = data.camera
	var light := ["Daylight","Firelight","Moonlight"].find(lens.get("light"))
	var speed := [.25,.5,.75,1.].find(data.get("rate"))
	if light<0 or speed<0 or not data.get("loop") is Array or data.loop.size()!=2: return false
	if not data.get("mark_1280x720") is Array or data.mark_1280x720.size() not in [0,2]: return false
	if not data.get("note") is String or not data.get("prop") is String: return false
	for number in data.loop + data.mark_1280x720 + [data.get("time"),lens.get("yaw"),lens.get("pitch"),lens.get("zoom"),lens.get("pan")]:
		if typeof(number) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(number)): return false
	for part in data.actors:
		if typeof(part.get("height_cm")) not in [TYPE_INT,TYPE_FLOAT]: return false
	var acting: Variant = data.get("acting",{"mood":"Auto","strength":0,"compare":false})
	if not acting is Dictionary or not MOODS.has(acting.get("mood")): return false
	if typeof(acting.get("strength")) not in [TYPE_INT,TYPE_FLOAT]: return false
	if not is_finite(acting.strength) or acting.strength<0 or acting.strength>100: return false
	if typeof(acting.get("compare"))!=TYPE_BOOL: return false
	if acting.compare and (not has_acting or data.view!="pair" or ids!=[0,0] or data.actors[0].clip!=data.actors[1].clip): return false
	comparing = acting.compare
	strength = roundi(acting.strength)
	mood_index = MOODS.find(acting.mood)
	mode = data.view
	lead = ids[0]
	motion = data.actors[0].clip
	if mode=="pair":
		second = ids[1]
		other = data.actors[1].clip
	for i in ids.size():
		if cast[ids[i]].build>=0: cast[ids[i]].height = clampf(data.actors[i].height_cm,135,215)
	prop = data.prop
	rate = data.rate
	playing = false
	bones = data.get("skeleton")==true
	desk.paint(desk.refs.bones,bones)
	desk.refs.light.select(light)
	desk.refs.rate.select(speed)
	stage.light(light)
	_rebuild(true)
	yaw = lens.yaw
	stage.pitch = clampf(lens.pitch,-.18,1.26)
	stage.zoom = clampf(lens.zoom,.56,5.)
	stage.offset = lens.pan
	if typeof(lens.get("pan_x")) in [TYPE_INT,TYPE_FLOAT]: stage.pan_x = lens.pan_x
	left = clampf(data.loop[0],0.,maxf(0.,duration-1./FPS))
	right = clampf(data.loop[1],left+1./FPS,duration)
	clock = clampf(data.time,0.,duration)
	desk.input_note.text = data.note
	if data.mark_1280x720.size()==2:
		desk.marker = Vector2(data.mark_1280x720[0]-Desk.WIDTH,data.mark_1280x720[1]-Desk.TOP)
	_notice("Reopened saved frame")
	_display()
	return true


func _shot(name_tag: String) -> void:
	for j in 4: await RenderingServer.frame_post_draw
	if get_viewport().get_texture().get_image().save_png(destination.path_join(name_tag+".png"))!=OK:
		errors += 1
	print("STUDIO shot ",name_tag," ",motion," @ ",clock)


func _test() -> void:
	_action("pause")
	if lineup.size()!=8: errors+=1
	if job=="person" or job=="actorproof":
		await _acting_review()
		return
	if job=="reel":
		await _reel()
		return
	if job=="benchmark":
		await _benchmark()
		return
	if job=="batch":
		await _batch()
		return
	for i in cast.size():
		for clip in cast[i].node.clips():
			cast[i].node.seek(clip,.02)
	_action("audio")
	_action("play")
	for j in 10: await get_tree().process_frame
	if not audio[0].playing: errors+=1
	_action("pause")
	_action("audio")
	_action("seek",18.)
	await _shot("start")
	_action("pair")
	_action("seek",20.25)
	await _shot("band")
	_action("solo")
	_action("actor",2)
	_action("clip",3)
	_action("seek",1.25)
	await _shot("hale")
	if lineup.size()==8:
		_action("actor",lineup[2])
		_action("clip",1)
		_action("seek",.33)
		_action("prop",3)
		await _shot("fit")
		_action("clip",5)
		_action("seek",3.12)
		await _shot("transition")
		_action("clip",1)
		_action("prop",0)
		_action("line")
		await _shot("lineup")
		await _scan()
		print("STUDIO checks ",desk.flags.size()," flags")
		if last_audit.get("actors",[]).size()!=8: errors+=1
		_action("next")
		await _shot("audit")
		_action("pair")
		_action("other",lineup[2])
		_action("light",1)
		_action("angle")
		_action("seek",.27)
		await _shot("pair")
		_action("other",lead)
		_action("otherclip",2)
		_action("bones")
		_action("step")
		await _shot("bones")
		_action("mark")
		_action("pick",Vector2(277,244))
		desk.input_note.text="Inspect the shoulder"
		await _capture()
		_action("bones")
		_action("solo")
		_action("actor",lineup[6])
		_action("height",170)
		_action("face")
		_action("light",2)
		await _shot("face")
		if not _restore(last_capture+".json") or mode!="pair" or desk.marker.x!=277 or not bones or not is_equal_approx(clock,17./60.):
			errors+=1
		await _shot("restored")
		print("RESTORE ",mode, " ",clock," marker ",desk.marker)
		_action("rate",1)
		_action("in")
		_action("step")
		_action("out")
		_action("play")
		for j in 10: await get_tree().process_frame
		if clock>right or clock<left: errors+=1
		_action("clear")
		_action("pause")
	print("STUDIO complete ",cast.size()," actors, ",errors," errors")
	_quit()

func _batch() -> void:
	if bulk: return
	_action("pause")
	var original := _metadata()
	bulk = true
	cancel_scan = false
	var plan := []
	var reports := []
	var warnings := 0
	if not lineup.is_empty():
		for s in ["Stand","Walk","Run","Jump","Fall","Gait changes"]:
			if lineup.all(func(i): return cast[i].node.clips().has(s)):
				plan.append([-1,s])
	for id in cast.size():
		if cast[id].build>=0: continue
		for s in cast[id].node.clips():
			plan.append([id,s])
	prop = "None"
	bones = false
	yaw = 0.
	for i in plan.size():
		batch_step = "%d / %d     " % [i+1,plan.size()]
		mode = "line" if plan[i][0]==-1 else "solo"
		lead = lineup[0] if mode=="line" else plan[i][0]
		motion = plan[i][1]
		_rebuild(true)
		await _scan()
		if cancel_scan: break
		reports.append_array(last_audit.actors)
		for report in last_audit.actors:
			warnings += report.flags.size()
		print("CHECK ",batch_step,cast[lead].label," ",motion," ",last_audit.actors.size()," reports")
	bulk = false
	batch_step = ""
	var ok := not cancel_scan and _json(_filename("Cast"),{"reports":reports,"flag_count":warnings,"sampling_hz":FPS})
	if not _apply_frame(original): errors+=1
	if not ok and not cancel_scan: errors+=1
	_notice("Check cancelled." if cancel_scan else ("Saved %d checks   •   %d flags. Open Reports for the cast summary." % [reports.size(),warnings] if ok else "Could not save the cast summary."))
	if job=="batch":
		print("BATCH COMPLETE ",reports.size()," reports, ",warnings," flags, ",errors," errors")
		_quit()


func _reel() -> void:
	var frame := 0
	for take in 6:
		match take:
			0: _action("pair")
			1:
				_action("solo")
				_action("face")
			2:
				_action("actor",2)
				_action("clip",3)
				_action("light",1)
			3:
				_action("light",0)
				_action("actor",lineup[0])
				_action("clip",1)
				_action("line")
			4:
				_action("pair")
				_action("other",lineup[2])
				_action("angle")
			5:
				_action("solo")
				_action("actor",lineup[5])
				_action("clip",1)
				_action("prop",3)
				_action("front")
		for i in 80:
			clock = fposmod((18. if take<2 else 0.)+(frame if take<2 else i)/30.,duration)
			if take>=3: yaw = (.44 if take==4 else -.33)+i*.012
			_display()
			await RenderingServer.frame_post_draw
			var err := get_viewport().get_texture().get_image().save_jpg(destination.path_join("studio-%04d.jpg"%frame),.96)
			if err!=OK: errors+=1
			frame+=1
	print("STUDIO FILM ",frame," ",errors)
	_quit()

func _benchmark() -> void:
	var measurements := []
	for view in ["solo","line"]:
		lead = lineup[0]
		motion = "Walk"
		_action(view)
		var times := []
		var previous := Time.get_ticks_usec()
		for i in 210:
			clock = fposmod(i/60.,duration)
			_display()
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if i>=30: times.append((now-previous)/1000.)
			previous = now
		times.sort()
		measurements.append({"actors":slots.size(),"median_ms":times[90],"p95_ms":times[170]})
	print("BENCH ",measurements)
	_json(_filename("Performance"),{"measurements":measurements,"viewport":get_viewport().get_texture().get_size()})
	_quit()


func _acting_review() -> void:
	if not has_acting:
		errors += 1
		_quit()
		return
	_action("cue")
	_action("pause")
	if not is_equal_approx(left,36.5) or not is_equal_approx(right,48.5): errors += 1
	_action("seek",38.0)
	_action("acting")
	var rig: Skeleton3D = slots[1].node.get("skeleton")
	var head := rig.find_bone("Head")
	var poses: Array[Quaternion] = []
	for i in MOODS.size():
		_action("mood",i)
		var current := rig.get_bone_pose_rotation(head)
		for previous in poses:
			if current.angle_to(previous) < .002: errors += 1
		poses.append(current)
	_action("gain",0)
	var original: Skeleton3D = slots[0].node.get("skeleton")
	if original.get_bone_pose_rotation(head).angle_to(rig.get_bone_pose_rotation(head)) > .002: errors += 1
	_action("mood",2)
	_action("gain",65)
	var saved := _metadata()
	_action("solo")
	_action("gain",0)
	_action("mood",3)
	if not _apply_frame(JSON.parse_string(JSON.stringify(saved))): errors += 1
	if not comparing or strength!=65 or mood_index!=2 or slots.size()!=2: errors += 1
	if slots[0].node.get("_actor").get("movement_amount")!=0.: errors += 1
	if slots[1].node.get("_actor").get("movement_amount")!=.65: errors += 1
	saved.erase("acting")
	if not _apply_frame(saved) or comparing or strength!=0: errors += 1
	_action("solo")
	_action("mood",0)
	_action("gain",100)
	_action("acting")
	_action("front")
	_action("seek",38.0)
	await _shot("acting")
	_action("seek",42.6)
	await _shot("perform")
	layer.hide()
	stage.pitch = .065
	stage.zoom = 1.16
	stage.offset = .22
	yaw = .23
	for i in [37.5,38.7,40.72,41.3,42.66,45.8]:
		clock = i
		_display()
		await _shot("acting-%d" % roundi(i*60.0))
	if job=="person":
		for i in 720:
			clock = 36.5 + i / FPS
			_display()
			await RenderingServer.frame_post_draw
			var shot := get_viewport().get_texture().get_image()
			if shot.save_jpg(destination.path_join("pair%04d.jpg" % i),.965)!=OK:
				errors += 1
				break
	print("ACTING COMPLETE ", errors, " errors")
	_quit()
