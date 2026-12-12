extends Node3D
const Town = preload("res://world/evening/village_morning.gd")
const Human = preload("res://characters/meshy_humanoid.gd")
const Fit = preload("res://art/meshy/meshy_model.gd")
const Props = preload("res://world/evening/evening_props.gd")
const Survey = preload("res://world/evening/town_survey.gd")
var mayor: Human
var _ride := Transform3D.IDENTITY
var _from_wagon := false
var baxter: Node3D
var clips: AnimationPlayer
var camera := Camera3D.new()
var music := AudioStreamPlayer.new()
var bubble := preload("res://world/evening/speech_bubble.gd").new()
var survey := Survey.new()
var ribbon := Node3D.new()
var scrapbook := Node3D.new()
var watching := false
## A19: while the local player talks with the Mayor he turns to face them.
var face_target := Vector3.INF
var skipped := false
## Closeups, letterbox and subtitles for the welcome (scene_shots.gd), set by
## evening_view. Space moves the Mayor on to his next line (skip_ahead).
var cine: CanvasLayer
var skip_ahead := 0.0
var _t := 0.0
var _cues := PackedFloat32Array()
var _line := -1
var _shown := false
var _thumped := false
var _dog_clip := ""
var _survey_key := ""
var _bench: Node3D

func _ready() -> void:
	_from_wagon = mayor != null
	if not mayor:
		mayor = Human.new()
	add_child(mayor)
	if _from_wagon:
		mayor.global_transform = mayor.transform
		_ride = mayor.transform
		mayor.animation.set_blend_time(&"Sit",&"Idle",.32)
	else:
		mayor.setup("res://art/meshy/characters/mayor.glb",1.8)
	mayor.add_child(ribbon)
	for i in 12:
		var a := TAU*i/6
		var b := TAU*(i+1)/6
		var here := Vector3(cos(a)*.29,.87+.028*i,sin(a)*.19)
		var next := Vector3(cos(b)*.29,.87+.028*(i+1),sin(b)*.19)
		Props.beam(ribbon,here,next,.035,"c69c69")
		var pennant := Props.box(ribbon,(here+next)*.5-Vector3.UP*.07,Vector3(.11,.13,.025),Survey.CLOTH[i%4])
		pennant.rotation = Vector3(0,-a,.3)
	mayor.add_child(scrapbook)
	scrapbook.position = Vector3(0,1.04,.31)
	scrapbook.rotation.x = -.36
	Props.box(scrapbook,Vector3.ZERO,Vector3(.32,.05,.22),"703e31")
	Props.box(scrapbook,Vector3.UP*.033,Vector3(.30,.025,.20),"e4cfa2")
	scrapbook.hide()
	baxter = Fit.fit(load("res://art/meshy/animals/baxter.glb"),.83)
	add_child(baxter)
	clips = baxter.find_children("*","AnimationPlayer",true,false)[0]
	clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	add_child(survey)
	add_child(bubble)
	add_child(camera)
	camera.current = false
	music.bus = &"Music"
	add_child(music)
	music.volume_db = -21
	var bed: String = Town.catalog.music+".ogg"
	if ResourceLoader.exists(bed):
		music.stream = load(bed)

## The welcome's camera. While he tumbles out of the wagon and walks over, a
## wide shot follows him; once he is talking to the family, each line cuts to a
## closeup or an over-the-shoulder from the local player. Pointing lines and
## the final "plant your flag" stay wide so you see what he means.
func _film(t: float, listener: Node3D) -> void:
	var target := mayor.position+Vector3.UP*1.52
	var offset := Vector3(-3.5,1.35,4.9).lerp(Vector3(-2.6,1.08,4.6),smoothstep(2,8,t))
	var row: Array = Town.catalog.speech[maxi(_line,0)]
	var gesture: String = str(row[3]) if row.size() > 3 else ""
	var last: bool = _line >= Town.catalog.speech.size()-1
	if not cine or t < 8.0 or gesture == "Point" or last or not listener:
		if cine:
			cine.wide()
		camera.fov = 44.0 if not last else 50.0
		Town.Framing.frame(camera,target,offset if not last else offset*1.45)
		return
	var face: Vector3 = cine.face_of(mayor,1.62)
	var head: Vector3 = cine.face_of(listener,.65) # the body origin sits ~.95 above the feet
	var close: bool = _line%2 == 0
	cine.film(camera,func() -> Array:
		var a: Array = [cine.closeup(face,head,1.0),cine.closeup(face,head,-1.0)]
		var b: Array = [cine.over_shoulder(face,head,-1.0),cine.over_shoulder(face,head,1.0)]
		return a+b if close else b+a,target,offset)

## Space during the welcome: jump to the Mayor's next line. Returns false when
## that was his last line and the scene is over for this device.
func advance() -> bool:
	if _cues.is_empty():
		return true
	for i in range(1,_cues.size()):
		if _cues[i] > _t+.05:
			if i >= _cues.size()-1:
				break
			skip_ahead += _cues[i]-_t
			return true
	skip()
	return false

func _sound() -> void:
	if DisplayServer.get_name()=="headless":
		return
	var source := AudioStreamPlayer3D.new()
	source.bus = &"Effects"
	add_child(source)
	source.position = mayor.position
	source.stream = preload("res://world/camp_sounds.gd").harvest("fall")
	source.volume_db = -8
	source.pitch_scale = .72
	source.finished.connect(source.queue_free)
	source.play()

func watch() -> void:
	watching = true
	camera.make_current()

func skip() -> void:
	skipped = true
	watching = false
	bubble.hide()
	if cine:
		cine.hide_words()
	if camera.current:
		camera.clear_current()
		var body = get_tree().get_first_node_in_group("local_player")
		if body and body.orbit:
			body.orbit.camera.make_current()

func _animate_dog(clip: String,phase: float,hold := false) -> void:
	if clip != _dog_clip:
		_dog_clip = clip
		clips.play(clip)
	var length := clips.current_animation_length
	clips.seek(clampf(phase,0,maxf(0,length-.001)) if hold else fposmod(phase,maxf(.001,length)),true)

func draw(town: Dictionary,clock: float,live: bool,park: Vector3) -> void:
	var t: float = maxf(0,clock-town.start)+skip_ahead
	var acting := live and not skipped
	var cues := Town.speech_times(town.facts)
	_t = t
	_cues = cues
	if acting and not _shown and music.stream:
		music.play(t)
	elif not acting and music.playing:
		music.stop()
	var landing := Vector2(park.x+.15,park.z-1.90)
	if _from_wagon:
		var back := _ride.basis.z
		landing = Vector2(park.x,park.z) + Vector2(back.x,back.z).normalized()*2.05
	var landing3 := Town.ground(landing)
	var speaking := Town.ground(Town.MAYOR)
	var heading := atan2(speaking.x-landing3.x,speaking.z-landing3.z)
	var walking := acting and t>=2.3 and t<8
	# One clip per frame: switching back and forth restarts the clip.
	var clip: StringName = &"Walk" if walking else &"Idle"
	mayor.rotation = Vector3.ZERO
	if acting and t<2.3:
		var f := clampf((t-.4)/1.9,0,1)
		if _from_wagon:
			clip = &"Sit" if f < .34 else &"Idle"
			mayor.position = _ride.origin.lerp(landing3,f)+Vector3.UP*(sin(PI*f)*.44)
			mayor.rotation.y = lerp_angle(_ride.basis.get_euler().y,heading,smoothstep(1.2,2.3,t))
			mayor.rotation.z = .32*sin(TAU*f)
		else:
			mayor.position = (park+Vector3(.13,.95,-.53)).lerp(landing3,f)+Vector3.UP*(sin(PI*f)*.38)
			mayor.rotation.y = lerp_angle(2.7,heading,smoothstep(1.2,2.3,t))
			mayor.rotation.z = lerpf(-1.25,0,f)+.37*sin(TAU*f)
		if not _thumped and t>1:
			_thumped = true
			_sound()
	elif walking:
		var f := (t-2.3)/5.7
		mayor.position = Town.ground(landing.lerp(Town.MAYOR,f))
		mayor.rotation.y = heading
	else:
		var state := Town.mayor_state(town,clock)
		var at: Vector2 = state.pos
		mayor.position = Town.ground(at)
		mayor.rotation.y = -.7
		if state.seated and not acting:
			# A16: his evening seat on the log bench by the fire.
			clip = &"Sit"
			mayor.rotation.y = float(state.yaw)
			mayor.seat_y = _bench_top()
		elif not acting and at.distance_to(Town.mayor_at(town,clock+.2))>.01:
			var d := Town.mayor_at(town,clock+.2)-at
			mayor.rotation.y = atan2(d.x,d.y)
			clip = &"Walk"
	var audience := face_target
	var listener := get_tree().get_first_node_in_group("local_player") as Node3D
	if acting and t >= 8.0 and listener:
		audience = listener.global_position
	if audience.is_finite() and clip == &"Idle":
		var turn := atan2(audience.x-mayor.position.x,audience.z-mayor.position.z)
		mayor.rotation.y = lerp_angle(heading,turn,smoothstep(8.0,8.6,t)) if acting else turn
	if clip != &"Sit":
		mayor.seat_y = NAN
	mayor.set_meta("seated",clip == &"Sit")
	mayor.play(clip)
	ribbon.visible = acting and t<8
	scrapbook.visible = acting and t>=cues[4] and t<cues[6]
	var dog: Dictionary = town.dog
	baxter.rotation = Vector3.ZERO
	baxter.visible = not acting or t>=1.7
	if acting and t<9.0:
		var dog_landing := landing+Vector2.RIGHT*.65
		var home := Town.dog_at(dog,clock)
		var travel := home-dog_landing
		if t<3.3:
			var f := clampf((t-2)/1.3,0,1)
			baxter.position = (park+Vector3(.45,.8,-.5)).lerp(Town.ground(dog_landing),f)+Vector3.UP*sin(f*PI)*.36
		else:
			baxter.position = Town.ground(dog_landing.lerp(home,smoothstep(3.3,9,t)))
		baxter.rotation.y = atan2(travel.x,travel.y)
		_animate_dog("Walking",t)
	else:
		baxter.position = Town.ground(Town.dog_at(dog,clock))
		baxter.rotation.y = float(dog.get("yaw",0))
		var phase := clock-float(dog.get("start",clock))
		if clock < float(dog.get("pet_end",0)):
			_animate_dog(dog.pet_pose,phase,true)
		elif clock < float(dog.get("end",0)):
			_animate_dog("Walking",phase)
		elif dog.get("resting",false):
			# The supplied idle clips all stand. Settle onto one flank in the
			# tucked petting pose, with the shoulder and haunch on the ground.
			var settle := smoothstep(0,1.0,clock-float(dog.end))
			_animate_dog("PettedSitting",2.0,true)
			baxter.rotate_object_local(Vector3.BACK,settle*1.43)
			baxter.position += Vector3.UP*settle*.265
		else:
			var lounge := "IdleSquat" if floori(t/40)%2 else "Idle"
			_animate_dog("WagTail" if t<11 else lounge,phase)
	if acting:
		var next := 0
		for i in Town.catalog.speech.size():
			if t>=cues[i]:
				next = i
		if _line != next:
			_line = next
			var words := Town.line_at(next,town.facts)
			if words.is_empty():
				bubble.hide()
				if cine:
					cine.hide_words()
			else:
				var row: Array = Town.catalog.speech[next]
				var mood := str(row[2]) if row.size() > 2 else ""
				var gesture: String = str(row[3]) if row.size() > 3 else ""
				if watching and cine:
					bubble.hide()
					cine.line("mayor",words,mood,gesture,"","",cues[next+1]-cues[next])
				else:
					bubble.say("mayor",words,"","",mood,gesture)
		bubble.position = mayor.position+Vector3.UP*1.97
		if watching:
			_film(t,listener)
	elif _shown:
		skip()
	_shown = acting
	var unveil := not acting or t>=cues[8]
	var level_up := not acting or t>=cues[8]+2.0
	# The Hearth pit grows on the Mayor's cue, not the moment points land.
	if acting and not is_in_group("hearth_director"):
		add_to_group("hearth_director")
	elif not acting and is_in_group("hearth_director"):
		remove_from_group("hearth_director")
	if acting:
		for fire in get_tree().get_nodes_in_group("hearth_fire"):
			fire.set_hearth_level(int(town.hearth.level) if level_up else 1)
	survey.visible = unveil
	var layout := str(town.claims.size())+str(town.stones)+str(NetTransport.registry.changes.size())+str(level_up)
	if unveil and layout!=_survey_key:
		_survey_key = layout
		survey.refresh(town,NetTransport.registry,level_up and town.hearth.level>=2)


## The Mayor's log bench (Hearth decor "bench_e"): its real top, so he sits on
## it instead of sinking in or hovering (Nick, clipping pass).
func _bench_top() -> float:
	if not is_instance_valid(_bench):
		_bench = get_tree().root.find_child("bench_e", true, false) as Node3D
	if _bench:
		return Human.seat_top(_bench)
	return mayor.global_position.y + .5 # no bench built yet: a stump-height seat
