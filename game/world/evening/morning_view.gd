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
## A19: while the local player talks with the Mayor he turns to face them.
var face_target := Vector3.INF
var skipped := false
var _line := -1
var _shown := false
var _thumped := false
var _dog_clip := ""
var _survey_key := ""
var _bench: Node3D
var _seat_edge := Vector3.ZERO
var _last_clock := -INF
# Hale's 1.8 m rig: planted toes travel about .82 m/s in the shared Walk.
const WALK_SPEED := .82
const SAMPLE := .04

# Hale's imported rest angles tip his boots up and point his chin at the sky.
# A skeleton modifier runs after animation, gestures and additive breathing.
# Godot restores the underlying pose each frame, so these offsets never stack.
class HalePosture extends SkeletonModifier3D:
	var actor: Human
	var rest := 0.0

	# Sample once per animated pose. Release within the existing .20 s walk
	# and .30 s gesture blends, so the arms never snap back in one frame.
	func sample_rest() -> void:
		var clip := actor.animation.assigned_animation
		var free := (clip == &"Idle" and actor.unfocused and actor.alive
			and not actor.arms_busy and not actor.dancing and actor.groove <= 0.0)
		if clip == &"Sit" or actor.arms_busy or actor.dancing:
			rest = 0.0
		else:
			rest = move_toward(rest, 1.0 if free else 0.0, actor._elapsed_last * (1.1 if free else 5.0))


	func _process_modification() -> void:
		var rig := get_skeleton()
		for joint: StringName in [&"LeftFoot", &"RightFoot", &"Head"]:
			var bone := rig.find_bone(joint)
			if bone < 0:
				continue
			var parent := rig.get_bone_parent(bone)
			var axis := rig.get_bone_global_pose(parent).basis.orthonormalized().inverse() * Vector3.RIGHT
			var pitch := deg_to_rad(19.0 if joint == &"Head" else 26.0)
			var rotation := Quaternion(axis.normalized(), pitch) * rig.get_bone_pose_rotation(bone)
			rig.set_bone_pose_rotation(bone, rotation.normalized())
		if rest > 0.0:
			var weight := smoothstep(0.0, 1.0, rest)
			_rest_arms(rig, weight)
			# Lower the raised toes and turn the rear boot in, pivoting at the ankles.
			_adjust(rig, &"LeftFoot", Vector3(10, 0, 5), weight)
			_adjust(rig, &"RightFoot", Vector3(9, 14, 8), weight)


	# Ease the shoulders down and let the forearms hang by the vest. The right
	# arm trails further back in the source pose, so it needs more correction.
	func _rest_arms(rig: Skeleton3D, weight: float) -> void:
		for side: String in ["Left", "Right"]:
			var left := side == "Left"
			var sign_x := 1.0 if left else -1.0
			_adjust(rig, side + "Shoulder", Vector3(0, 0, -sign_x * 2.5), weight)
			_adjust(rig, side + "UpperArm", Vector3(3 if left else -8, 0, -1 if left else -3), weight)
			_adjust(rig, side + "LowerArm", Vector3(-3, 0, -6 if left else 15), weight)
			_adjust(rig, side + "Hand", Vector3(7, sign_x * 5, sign_x * 5), weight)
		if actor.guard and actor.keep_clear:
			actor.guard.apply()


	func _adjust(rig: Skeleton3D, joint: StringName, degrees: Vector3, weight: float) -> void:
		var bone := rig.find_bone(joint)
		if bone < 0:
			return
		var parent := rig.get_bone_parent(bone)
		var axes := rig.get_bone_global_pose(parent).basis.orthonormalized()
		var local := axes.inverse() * Basis.from_euler(degrees * (PI / 180.0) * weight) * axes
		rig.set_bone_pose_rotation(bone, (local.get_rotation_quaternion() * rig.get_bone_pose_rotation(bone)).normalized())


func _ready() -> void:
	add_child(mayor)
	mayor.setup("res://art/meshy/characters/mayor.glb",1.8)
	var posture := HalePosture.new()
	posture.actor = mayor
	mayor.pose_sampled.connect(posture.sample_rest)
	mayor.skeleton.add_child(posture)
	for rest: StringName in [&"Idle", &"Sit"]:
		mayor.animation.set_blend_time(rest, &"Walk", .20)
		mayor.animation.set_blend_time(&"Walk", rest, .24)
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
	_place_mayor(town, clock, acting, park, landing)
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
			else:
				var row: Array = Town.catalog.speech[next]
				bubble.say("mayor",words,"","",str(row[2]) if row.size() > 2 else "",str(row[3]) if row.size() > 3 else "",{"id":"welcome.%d"%next,"facts":town.facts})
		bubble.position = mayor.position+Vector3.UP*1.97
		if watching:
			var target := mayor.position+Vector3.UP*1.52
			var offset := Vector3(-3.5,1.35,4.9).lerp(Vector3(-2.6,1.08,4.6),smoothstep(2,8,t))
			Town.Framing.frame(camera,target,offset)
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


## Presentation only. The scene clock and shared town data still own his exact position.
func _place_mayor(town: Dictionary, clock: float, acting: bool, park: Vector3, landing: Vector2) -> void:
	var t := maxf(0,clock-town.start)
	var landing3 := Town.ground(landing)
	var speaking := Town.ground(Town.MAYOR)
	var heading := atan2(speaking.x-landing3.x,speaking.z-landing3.z)
	var walking := acting and t>=2.3 and t<8
	var speed := 0.0
	var previous_yaw := mayor.rotation.y
	# One clip per frame: switching back and forth restarts the clip.
	var clip: StringName = &"Walk" if walking else &"Idle"
	mayor.rotation = Vector3.ZERO
	if acting and t<2.3:
		var f := clampf((t-.4)/1.9,0,1)
		mayor.position = (park+Vector3(.13,.95,-.53)).lerp(landing3,f)+Vector3.UP*(sin(PI*f)*.38)
		mayor.rotation.y = lerp_angle(2.7,heading,smoothstep(1.2,2.3,t))
		mayor.rotation.z = lerpf(-1.25,0,f)+.37*sin(TAU*f)
		if not _thumped and t>1:
			_thumped = true
			_sound()
	elif walking:
		var f := (t-2.3)/5.7
		speed = landing.distance_to(Town.MAYOR) / 5.7
		mayor.position = Town.ground(landing.lerp(Town.MAYOR,f))
		mayor.rotation.y = heading
	else:
		var state := Town.mayor_state(town,clock)
		var at: Vector2 = state.pos
		mayor.position = Town.ground(at)
		mayor.rotation.y = float(state.yaw) if not acting else -.7
		if state.seated and not acting:
			# A16: his evening seat on the log bench by the fire.
			clip = &"Sit"
			mayor.rotation.y = float(state.yaw)
			mayor.seat_y = _bench_top()
			if town.get("letter",false) and int(town.chapter)==2 and town.has("dusk_at"):
				mayor.rotation.z = -.43*smoothstep(62,64,clock-float(town.dusk_at))
		elif town.has("brace"):
			mayor.rotation.x = -.24*absf(sin((clock-town.braced_at)*7))
		elif not acting:
			# A short sample follows his real route, including bends near the fire.
			# Ignore discontinuities such as the first transition to his night seat.
			var d := Town.mayor_at(town, clock + SAMPLE) - at
			speed = d.length() / SAMPLE
			if speed > .025 and speed < 3.0:
				mayor.rotation.y = atan2(d.x,d.y)
				clip = &"Walk"
			elif not face_target.is_finite():
				# Begin facing the next stop while the feet are still at rest.
				var ahead := Town.mayor_at(town, clock + .4) - at
				if ahead.length() > .01 and ahead.length() < 1.2:
					mayor.rotation.y = atan2(ahead.x, ahead.y)
	var audience := face_target
	var listener := get_tree().get_first_node_in_group("local_player") as Node3D
	if acting and t >= 8.0 and listener:
		audience = listener.global_position
	if audience.is_finite() and clip == &"Idle":
		var turn := atan2(audience.x-mayor.position.x,audience.z-mayor.position.z)
		mayor.rotation.y = turn
	var dt := clock - _last_clock
	_last_clock = clock
	if acting and t >= 8.0:
		mayor.rotation.y = lerp_angle(heading, mayor.rotation.y, smoothstep(8.0, 8.6, t))
	elif not acting and clip != &"Sit" and dt >= 0.0 and dt < .5:
		# Blend the shortest turn, independent of frame rate. Snap on reload/seek.
		var eased := lerp_angle(previous_yaw, mayor.rotation.y, 1.0 - exp(-9.0 * dt))
		mayor.rotation.y = rotate_toward(previous_yaw, eased, deg_to_rad(270.0) * dt)
	if clip != &"Sit":
		mayor.seat_y = NAN
	mayor.set_meta("seated",clip == &"Sit")
	mayor.unfocused = not acting and not audience.is_finite()
	mayor.animation.speed_scale = clampf(speed / WALK_SPEED, .18, 2.1) if clip == &"Walk" else 1.0
	mayor.play(clip)


## The Mayor's log bench (Hearth decor "bench_e"): its real top, so he sits on
## it instead of sinking in or hovering (Nick, clipping pass).
func _bench_top() -> float:
	if not is_instance_valid(_bench):
		_bench = get_tree().root.find_child("bench_e", true, false) as Node3D
		if _bench:
			_seat_edge = Human.seat_edge(_bench)
	if _bench:
		mayor.seat_depth = _seat_edge.z
		return _bench.to_global(_seat_edge).y
	return mayor.global_position.y + .5 # no bench built yet: a stump-height seat
