extends Node3D
const Town = preload("res://world/evening/village_morning.gd")
const Human = preload("res://characters/meshy_humanoid.gd")
const Fit = preload("res://art/meshy/meshy_model.gd")
const Props = preload("res://world/evening/evening_props.gd")
const Survey = preload("res://world/evening/town_survey.gd")
var mayor := Human.new()
var baxter: Node3D
var clips: AnimationPlayer
var camera := Camera3D.new()
var music := AudioStreamPlayer.new()
var bubble := preload("res://world/evening/speech_bubble.gd").new()
var survey := Survey.new()
var ribbon := Node3D.new()
var scrapbook := Node3D.new()
var watching := false
var skipped := false
var _line := -1
var _shown := false
var _thumped := false
var _dog_clip := ""
var _survey_key := ""

func _ready() -> void:
	add_child(mayor)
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
	add_child(music)
	music.volume_db = -21
	var bed: String = Town.catalog.music+".ogg"
	if ResourceLoader.exists(bed):
		music.stream = load(bed)

func _sound() -> void:
	if DisplayServer.get_name()=="headless":
		return
	var source := AudioStreamPlayer3D.new()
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
	var t: float = maxf(0,clock-town.start)
	var acting := live and not skipped
	var cues := Town.speech_times(town.facts)
	if acting and not _shown and music.stream:
		music.play(t)
	elif not acting and music.playing:
		music.stop()
	var landing := Vector2(park.x+.15,park.z-1.90)
	var landing3 := Town.ground(landing)
	var speaking := Town.ground(Town.MAYOR)
	var walking := acting and t>=3 and t<8
	mayor.play(&"Walk" if walking else &"Idle")
	mayor.rotation = Vector3.ZERO
	if acting and t<3:
		var f := clampf((t-.4)/1.9,0,1)
		mayor.position = (park+Vector3(.13,.95,-.53)).lerp(landing3,f)+Vector3.UP*(sin(PI*f)*.38)
		mayor.rotation.y = 2.7
		mayor.rotation.z = lerpf(-1.25,0,f)+.37*sin(TAU*f)
		if not _thumped and t>1:
			_thumped = true
			_sound()
	elif walking:
		var f := (t-3)/5
		mayor.position = Town.ground(landing.lerp(Town.MAYOR,f))
		mayor.rotation.y = atan2(speaking.x-landing3.x,speaking.z-landing3.z)
	else:
		var at := Town.mayor_at(town,clock)
		mayor.position = Town.ground(at)
		var audience := Vector3.ZERO
		var listener := get_tree().get_first_node_in_group("local_player") as Node3D
		if listener and listener.position.distance_to(mayor.position)<7:
			audience = listener.position
		mayor.rotation.y = atan2(audience.x-mayor.position.x,audience.z-mayor.position.z)
		if not acting and at.distance_to(Town.mayor_at(town,clock+.2))>.01:
			var d := Town.mayor_at(town,clock+.2)-at
			mayor.rotation.y = atan2(d.x,d.y)
			mayor.play(&"Walk")
	ribbon.visible = acting and t<8
	scrapbook.visible = acting and t>=cues[4] and t<cues[6]
	var dog: Dictionary = town.dog
	baxter.rotation = Vector3.ZERO
	baxter.visible = not acting or t>=1.7
	if acting and t<5:
		var f := clampf((t-2)/1.3,0,1)
		baxter.position = (park+Vector3(.45,.8,-.5)).lerp(landing3+Vector3.RIGHT*.65,f)+Vector3.UP*sin(f*PI)*.36
		baxter.rotation.y = -.95
		_animate_dog("Walking" if f<1 else "WagTail",t)
	else:
		var spot := Town.dog_at(dog,clock)
		if acting and t<9:
			var start := landing+Vector2.RIGHT*.65
			spot = start.lerp(spot,smoothstep(5,9,t))
		baxter.position = Town.ground(spot)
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
			_animate_dog("Walking" if acting and t<9 else ("WagTail" if t<11 else lounge),phase)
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
			else:
				bubble.say("mayor",words)
		bubble.position = mayor.position+Vector3.UP*1.97
		if watching:
			var target := mayor.position+Vector3.UP*1.15
			var offset := Vector3(-3.5,1.35,4.9).lerp(Vector3(-2.6,1.08,4.6),smoothstep(2,8,t))
			Town.Framing.frame(camera,target,offset)
	elif _shown:
		skip()
	_shown = acting
	var unveil := not acting or t>=cues[8]
	var level_up := not acting or t>=cues[8]+2
	survey.visible = unveil
	var layout := str(town.claims.size())+str(town.stones)+str(NetTransport.registry.changes.size())+str(level_up)
	if unveil and layout!=_survey_key:
		_survey_key = layout
		survey.refresh(town,NetTransport.registry,level_up and town.hearth.level>=2)
