extends Node3D

const Band = preload("res://world/evening/camp_band.gd")
const Human = preload("res://characters/meshy_humanoid.gd")
const Props = preload("res://world/evening/evening_props.gd")
const BANJO := "res://art/meshy/props/banjo.glb"
const FIDDLE := "res://art/meshy/props/fiddle.glb"
var who: String
var seated := true
var walking := false
var playing := false
var _mapped_stroke := NAN
var _score_lift := NAN
var _lift := 0.0
var _has_live_frame := false
var _listening := false
const SOLO_BPM := 85.0 # First Embers, measured from the banjo stem.
const SOLO_OFFSET := .25
var model: Human
var skeleton: Skeleton3D
var instrument: Node3D
var bow: Node3D
var _chest: int
var bench: MeshInstance3D
var riding := false
var seat_weight := 1.0
var _bench_top := 0.0
var _bench_front := 0.0
var _palm_frames := {}
var _thumb_rest := {}
var _pick_tip: String
var _thumb_tip := {}
var _phase := 0.0
var audience := Vector3.INF
var _bone := {}
var _rig: Transform3D
var _left_grip: Vector3
var _bridge: Vector3
var _carry: Transform3D
## Where the strings sit under the bow, in the fiddle's own units.
const STRINGS := Vector3(0,-.11,.072)
## The imported banjo leans back 28 degrees in its own coordinate system.
const NECK_TILT := .49
const DRUM := Vector3(0, -.29, .15)
# After undoing the baked neck tilt: +X across the strings, +Y along
# the neck and +Z out of the soundboard. Bridge at -.04, neck at .20.
const PICK := Vector3(0, -.20348, .17412) # (.0, .065, .062) relative to the drum, before baking

func setup(id: String) -> void:
	who = id
	model = Human.new()
	add_child(model)
	model.setup("res://art/meshy/characters/%s.glb" % id,1.65 if id=="bramble" else 1.75)
	skeleton = model.skeleton
	model.arms_busy = true
	if id == "clem":
		model.movement_profile = &"clem"
	model.animation.set_blend_time(&"Walk",&"Idle",.28)
	model.animation.set_blend_time(&"Walk",&"Sit",.28)
	model.animation.set_blend_time(&"Idle",&"Walk",.28)
	model.animation.set_blend_time(&"Sit",&"Walk",.28)
	model.animation.set_blend_time(&"Idle",&"Sit",.28)
	model.animation.set_blend_time(&"Sit",&"Idle",.28)
	for i in skeleton.get_bone_count():
		_bone[skeleton.get_bone_name(i)] = i
	_chest = _bone[&"UpperChest"]
	_rig = global_transform.affine_inverse()*skeleton.global_transform
	var chest := _rig*skeleton.get_bone_global_rest(_chest)
	var hip := _rig*skeleton.get_bone_global_rest(_bone[&"Hips"]).origin
	var wood := bench.mesh if bench else preload("res://world/build_mesh.gd").mesh("bench")
	# The seat plank is the uppermost part of the backless log bench.
	_bench_top = wood.get_aabb().end.y
	_bench_front = wood.get_aabb().end.z
	for side: String in ["Left","Right"]:
		var wrist := skeleton.get_bone_global_rest(_bone[side+"Hand"])
		var tip := skeleton.get_bone_global_rest(_bone[side+"MiddleProximal"])
		var axis := wrist.origin.direction_to(tip.origin)
		_palm_frames[side] = wrist.basis.orthonormalized().inverse()*Basis.looking_at(axis,Vector3.UP)
	var banjo := id=="bramble"
	if banjo:
		_pick_tip = _finger_end("Right", "Middle")
		for side in ["Right", "Left"]:
			_thumb_tip[side] = _finger_end(side, "Thumb")
		# Thumb tracks are absent from the carry clips.
		for joint in ["RightThumbProximal", "RightThumbDistal", "LeftThumbMetacarpal", "LeftThumbProximal", "LeftThumbDistal"]:
			var index: int = _bone[joint]
			_thumb_rest[index] = skeleton.get_bone_pose_rotation(index)
	instrument = (load(BANJO if banjo else FIDDLE) as PackedScene).instantiate()
	_attach(instrument,&"UpperChest")
	# Carried (walking, riding): the old chest-fixed placement.
	var carry := _held(Vector3(.86,.47,.17),Vector3.BACK) if banjo else _held(Vector3(.94,.26,.18),Vector3(-.14,.60,.79))
	var carry_at := Vector3(-.11,hip.y+.13,.22) if banjo else Vector3(-.17,hip.y+.22,.30)
	_carry = chest.affine_inverse()*Transform3D(carry,carry_at-carry*_body())
	instrument.transform = _carry
	_left_grip = DRUM + Vector3(0, .55, .02).rotated(Vector3.RIGHT, -NECK_TILT) if banjo else Vector3(0,.30,-.035)
	_bridge = DRUM + Vector3(0, -.04, .064).rotated(Vector3.RIGHT, -NECK_TILT) if banjo else Vector3(0,-.17,.065)
	if not banjo:
		# The bow is its own solid stick: it lies on the strings and the
		# right hand follows its frog, so it can never cut through the fiddle.
		bow = Node3D.new()
		add_child(bow)
		Props.beam(bow,Vector3.ZERO,Vector3.RIGHT*.54,.013,"65462e")
		Props.beam(bow,Vector3(0,-.017,0),Vector3(.54,-.011,0),.006,"eedfc4")
		Props.box(bow,Vector3(.035,-.009,0),Vector3(.05,.018,.016),"393327")
	model.pose_sampled.connect(_pose)
	set_pose(0)

func _finger_end(side: String, finger: String) -> String:
	var end := "mixamorig_" + side + "Hand" + finger + "4"
	return end if _bone.has(end) else side + finger + "Distal"


func _body() -> Vector3:
	return DRUM if who=="bramble" else Vector3(0,-.29,0)

## Instrument axes: neck along `neck`, strings facing `face`, scaled to size.
func _held(neck: Vector3, face: Vector3) -> Basis:
	var banjo := who=="bramble"
	neck = neck.normalized()
	var across := neck.cross(face.normalized()).normalized()
	var orientation := Basis(across,neck,across.cross(neck))
	return orientation*Basis(Vector3.RIGHT,NECK_TILT if banjo else .06)*(.70 if banjo else .60)

## Playing: the instrument has its own place on the body (banjo drum on the
## right thigh, fiddle tucked under the chin) and the hands reach for it.
func _play_place() -> Transform3D:
	# Follow the tilt and turn of the shoulder line. Rotate around the
	# supported end BEFORE solving the fingers, bow contact and elbows.
	var shoulders := _joint("RightUpperArm").direction_to(_joint("LeftUpperArm"))
	var roll := clampf(shoulders.y, -.15, .15)
	var yaw := clampf(-shoulders.z, -.17, .17)
	var weight := model.body_motion * minf(1.0, model.groove)
	if who=="bramble":
		var axes := _held(Vector3(.89,.49,.326),Vector3(-.43,.17,1))
		if not is_nan(model.banjo_time):
			axes = Basis(Vector3.BACK, roll * weight * .50) * Basis(Vector3.UP, yaw * weight * .42) * axes
		# Follow the thigh, not a point between the two knees. The trouser
		# surface here is 15 cm above the bone and the pot radius is 16 cm.
		var thigh := _joint("RightUpperLeg").lerp(_joint("RightLowerLeg"), .72)
		var drum := thigh + Vector3(-.013, .314, .004)
		return Transform3D(axes,drum-axes*_body())
	var axes := _held(Vector3(.72,.10,.69),Vector3(-.55,.83,0))
	if model.fiddle_expression:
		var beat := (model.beat_time if not is_nan(model.beat_time) else _phase) * model.bpm / 60.0 * TAU
		var nod := .056 * cos(.5 * beat - .7)
		axes = Basis(Vector3.BACK, roll * weight * .80) * Basis(Vector3.UP, yaw * weight * .65) * Basis(Vector3.RIGHT, nod * weight) * axes
	# Share the support between shoulder and jaw. Ease back to a fixed
	# shoulder hold on short rests so that a head turn cannot pull the bow.
	var support := _joint("Neck") + Vector3(.064, -.028, .118)
	if model.fiddle_expression and playing:
		var head := _rig * skeleton.get_bone_global_pose(_bone["Head"])
		var jaw := head * Vector3(.024, .045, .094)
		var chin_rest := Vector3(0, -.354, .065)
		var adjust := jaw - axes * (chin_rest - _body()) - support
		support += adjust.limit_length(.058) * .88 * model.body_motion
	return Transform3D(axes, support - axes * _body())

func _attach(prop: Node3D, joint: StringName) -> void:
	var mount := BoneAttachment3D.new()
	skeleton.add_child(mount)
	mount.bone_name = joint
	mount.add_child(prop)

func _joint(joint: String) -> Vector3:
	return _rig*skeleton.get_bone_global_pose(_bone[joint]).origin

func _aim(joint: String, child: String, toward: Vector3) -> void:
	var index: int = _bone[joint]
	var pose := skeleton.get_bone_global_pose(index)
	var axis := pose.origin.direction_to(skeleton.get_bone_global_pose(_bone[child]).origin)
	var direction := (_rig.basis.inverse()*toward).normalized()
	# Change only rotation. Repeatedly decomposing an entire global transform
	# writes tiny errors back into the imported bone scales over long takes.
	var parent := skeleton.get_bone_parent(index)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var rotation := Quaternion(axis,direction)*pose.basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(index,(parent_rotation.inverse()*rotation).normalized())

# Analytic two-bone reach. Leave the shoulder and the lengths from the UAL pose
# intact, then turn the palm toward the contact instead of folding the wrist.
func _reach(side: String, grip: Vector3, fingers: Vector3, sign_x: float, elbow_guide := Vector3.ZERO) -> void:
	var hand := side+"Hand"
	var elbow := Vector3(sign_x*.45,-1,-.23) if elbow_guide==Vector3.ZERO else elbow_guide
	var desired := fingers.normalized()
	for pass_index in 2:
		_bend(side+"UpperArm",side+"LowerArm",hand,grip-desired*.075,elbow)
		_orient_hand(side,fingers)
		desired = _joint(hand).direction_to(_joint(side+"MiddleProximal"))

func _orient_hand(side: String,fingers: Vector3) -> void:
	var hand := side+"Hand"
	# Align both the finger axis and palm plane, so elbow motion cannot roll the wrist.
	var palm_up := Vector3.DOWN if side=="Left" else Vector3.UP
	var axes := Basis.looking_at((_rig.basis.inverse()*fingers).normalized(),(_rig.basis.inverse()*palm_up).normalized())
	var wrist: int = _bone[hand]
	var parent := skeleton.get_bone_parent(wrist)
	var desired := axes*Basis(_palm_frames[side]).inverse()
	var forearm := skeleton.get_bone_global_pose(parent)
	var axis := forearm.origin.direction_to(skeleton.get_bone_global_pose(wrist).origin)
	var rest := skeleton.get_bone_rest(wrist).basis.orthonormalized()
	var neutral := forearm.basis.orthonormalized()*rest
	var back := Basis(_palm_frames[side]).y
	var from := (neutral*back).slide(axis)
	var to := (desired*back).slide(axis)
	if from.length_squared()>.001 and to.length_squared()>.001:
		var roll := clampf(from.signed_angle_to(to,axis),-1.45,1.45)
		var elbow := skeleton.get_bone_parent(parent)
		var upper := skeleton.get_bone_global_pose(elbow).basis.orthonormalized()
		var rotated := Basis(axis,roll)*forearm.basis.orthonormalized()
		skeleton.set_bone_pose_rotation(parent,(upper.inverse()*rotated).get_rotation_quaternion())
	var parent_basis := skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	var goal := (parent_basis.inverse()*desired).orthonormalized().get_rotation_quaternion()
	var relaxed := rest.get_rotation_quaternion()
	var angle := relaxed.angle_to(goal)
	skeleton.set_bone_pose_rotation(wrist,relaxed.slerp(goal,minf(1.0,.76/maxf(.001,angle))))

## Hold a particular point of a curled hand against a prop. Use the knuckles
## to measure the palm plane, then subtract the rotated fingertip offset
## before solving the elbow. This also works with the wrist as the contact.
func _contact(side: String, target: Vector3, tip: String, fingers: Vector3, palm: Vector3, guide: Vector3) -> void:
	var hand := side + "Hand"
	var knuckles := _joint(hand).direction_to(_joint(side+"MiddleProximal"))
	var across := _joint(side+"IndexProximal").direction_to(_joint(side+"LittleProximal"))
	var inside := across.cross(knuckles) * (1 if side=="Left" else -1)
	var turn := Basis.looking_at(fingers, palm) * Basis.looking_at(knuckles, inside).inverse()
	var goal := target - turn * (_joint(tip) - _joint(hand))
	var wrist: int = _bone[hand]
	var desired := _rig.basis.inverse() * turn * _rig.basis * skeleton.get_bone_global_pose(wrist).basis
	_bend(side+"UpperArm",side+"LowerArm",hand,goal,guide)
	var parent := skeleton.get_bone_parent(wrist)
	var relative := skeleton.get_bone_global_pose(parent).basis.inverse() * desired
	skeleton.set_bone_pose_rotation(wrist, relative.orthonormalized().get_rotation_quaternion())

func _play_banjo(prop: Transform3D, stroke: float) -> void:
	var face := (prop.basis * Basis(Vector3.RIGHT, -NECK_TILT)).orthonormalized()
	# Let the collarbone follow the reach. With the shoulder held back the
	# only way to reach the strings is straight through the pot.
	var shoulder: int = _bone["RightShoulder"]
	var rest := skeleton.get_bone_rest(shoulder).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(shoulder, rest)
	_aim("RightShoulder", "RightUpperArm", Vector3(-1, 0, .65))
	var reach := skeleton.get_bone_pose_rotation(shoulder)
	var weight := deg_to_rad(15.0) / maxf(.001, rest.angle_to(reach))
	skeleton.set_bone_pose_rotation(shoulder, rest.slerp(reach, minf(1.0, weight)))
	# The pad extends about 2 cm past the tip joint. Strum across the
	# strings while keeping the back of the hand toward the audience.
	var pick := prop * PICK + face * Vector3(.011 * stroke, 0, .020)
	_contact("Right", pick, _pick_tip,
		face * Vector3(1, .04, -.30), -face.z + face.y*.015, Vector3(-1, .58, -.12))
	_aim("RightThumbProximal", "RightThumbDistal", face.x*.64 + face.y*.66 - face.z*.62)
	if _thumb_tip.Right != "RightThumbDistal":
		_aim("RightThumbDistal", _thumb_tip.Right, face.x*.9 - face.z*.83)
	# Cup the neck from below. The thumb opposes the four fingers.
	var grip := prop * _left_grip + face * Vector3(.109, 0, -.040)
	_contact("Left", grip, "LeftHand",
		face.z - face.x*.35 + face.y*.12, -face.x, Vector3(.32, -1, 0))
	_aim("LeftThumbMetacarpal", "LeftThumbProximal", -face.x + face.y*.3 - face.z*1.55)
	_aim("LeftThumbProximal", "LeftThumbDistal", -face.x - face.z*.20)
	if _thumb_tip.Left != "LeftThumbDistal":
		_aim("LeftThumbDistal", _thumb_tip.Left, -face.x + face.z*.18)

func _bend(arm: String,forearm: String,hand: String,goal: Vector3,guide: Vector3) -> void:
	var shoulder := _joint(arm)
	var upper := shoulder.distance_to(_joint(forearm))
	var lower := _joint(forearm).distance_to(_joint(hand))
	var axis := shoulder.direction_to(goal)
	var reach := clampf(shoulder.distance_to(goal),absf(upper-lower)+.001,upper+lower-.001)
	var along := (upper*upper+reach*reach-lower*lower)/(2*reach)
	var bend := (guide-axis*guide.dot(axis)).normalized()
	var elbow := shoulder+axis*along+bend*sqrt(maxf(0,upper*upper-along*along))
	_aim(arm,forearm,elbow-shoulder)
	_aim(forearm,hand,goal-_joint(forearm))

## Read the same position as the two stems before the model samples its clip.
func follow_band(band: Band, arriving := false) -> void:
	var player := band.players.get(who) as AudioStreamPlayer3D
	playing = player != null and player.stream != null and seated and not (walking or riding or arriving)
	if not model:
		return
	_score_lift = NAN
	_listening = bow != null and seated and not (arriving or walking or riding) and player != null and player.stream == null and band.active == "first_embers"
	model.fiddle_expression = bow != null and seated and not (arriving or walking or riding)
	model.banjo_time = NAN
	model.body_motion = 1.0
	if playing and band.score:
		var t := band.song_time
		var part: String = band.INSTRUMENT[who]
		_mapped_stroke = band.score.stroke(part, t)
		model.body_motion = band.score.motion(part, t)
		model.beat_time = t - band.score.offset
		model.bpm = band.score.bpm
		model.groove = band.score.groove(t) * (.5 if who == "bramble" else 1.0)
		if bow:
			_score_lift = band.score.fiddle_lift(t)
			_lift = _score_lift
			# Her lap supports both hands while she listens, so her torso
			# can move without creating a phantom bow stroke.
			model.body_motion = maxf(model.body_motion, 1.0 - _lift)
			model.groove *= lerpf(.70, 1.0, _lift)
	elif _listening:
		_mapped_stroke = NAN
		model.beat_time = band.song_time - SOLO_OFFSET
		model.bpm = SOLO_BPM
		model.groove = .78 * smoothstep(0.0, .62, band.song_time)
	else:
		_mapped_stroke = NAN
		model.beat_time = NAN
		model.bpm = SOLO_BPM if playing and band.active == "first_embers" else 112.0
		model.groove = (.5 if who == "bramble" else 1.5) if playing else 0.0
	if not bow and playing:
		model.banjo_time = band.song_time - SOLO_OFFSET if is_nan(model.beat_time) else model.beat_time
	if bow:
		model.movement_blocked = arriving or riding or audience.is_finite()
		model.movement_lift = _score_lift if not is_nan(_score_lift) else (1.0 if playing else 0.0)
		model.movement_prepare = 0.0
		model.movement_fade = 1.0
		if not is_nan(model.beat_time):
			var remaining := band.length_of(band.active) - band.song_time
			model.movement_fade = smoothstep(0.0, .65, minf(band.song_time, remaining))
		if not is_nan(_score_lift) and _score_lift < 1.0 and band.song_time + .90 < float(band.score.sections.back().end):
			# Only a mapped entrance warrants a pickup. No hint during the solo.
			model.movement_prepare = maxf(0.0, band.score.fiddle_lift(band.song_time + .90) - _score_lift)
	if bow and model.face:
		model.face.music_smile = _smile()


func _smile() -> float:
	if not model.fiddle_expression or is_nan(model.beat_time):
		return 0.0
	# Enjoy Bramble's solo and the lively passages, soften during the
	# quiet phrases, then concentrate while lifting into the next note.
	var beats := model.beat_time * model.bpm / 60.0
	var answer := smoothstep(-.65, .85, sin(beats * TAU / 11.0 - .85))
	var warmth := .82 if _listening else smoothstep(.28, 1.10, model.groove)
	return warmth * (.19 + .74 * answer) * model.body_motion


func set_pose(t: float) -> void:
	if bow and is_nan(_score_lift):
		if riding or walking:
			_has_live_frame = true
		elif not _has_live_frame:
			_lift = 1.0 if playing and seated else 0.0
	_phase = t
	var clip := &"Sit" if seated else (&"Walk" if walking else &"Idle")
	model.play(clip)
	model.animation.advance(0)
	model.curl_hands()
	model.add_life(_phase)
	_pose()

# Keep the fretting and picking shapes between songs, too.
func _relax_fingers() -> void:
	var banjo := who=="bramble"
	# Clem plays with her whole body; Bramble keeps an easy old-timer bob.
	if is_nan(_mapped_stroke) and not _listening:
		model.groove = ((.5 if banjo else 1.5) if playing else 0.0)
	if banjo and seated and not riding:
		model.curl["Left"] = .47
		model.curl["Right"] = .63
	elif bow:
		model.curl["Left"] = lerpf(.55, .8, _lift)
		model.curl["Right"] = .55
	else:
		model.curl["Left"] = .75 if playing else .35
		model.curl["Right"] = .45 if playing else .35
	model.curl_hands()

func _fiddle_place(chest: Transform3D) -> Transform3D:
	var low := chest * _carry
	if seated and not riding:
		# Support the body above her right thigh, neck across to the left.
		var support := _bench_top
		if bench:
			support = to_local(bench.to_global(Vector3.UP * _bench_top)).y
		var lap := Vector3(-.14, support + .130, model.position.z + .145)
		var axes := _held(Vector3(.99,.14,.06), Vector3(-.14,.78,.62))
		var seated_hold := Transform3D(axes, lap - axes * _body())
		low = low.interpolate_with(seated_hold, smoothstep(0.0, 1.0, seat_weight))
	var high := _play_place()
	var pose := low.interpolate_with(high, _lift)
	# Rotate around the fiddle body and lift forward of the bodice.
	pose.origin = (low * _body()).lerp(high * _body(), _lift) - pose.basis * _body()
	pose.origin.z += .055 * sin(PI * _lift)
	return pose


# Clem's wrist sockets in fiddle space, fitted to the existing curled hand.
# Interpolate the grasp as the instrument rises. The arm follows the hand,
# so torso sway cannot move the knuckles along the fingerboard.
func _hold_neck(prop: Transform3D) -> void:
	var low := Transform3D(
		Basis(Vector3(-.349,-.928,-.128), Vector3(.493,-.298,.817), Vector3(-.797,.222,.562)),
		Vector3(-.084,.306,-.127))
	var high := Transform3D(
		Basis(Vector3(-.517,-.852,.084), Vector3(.267,-.067,.961), Vector3(-.813,.520,.262)),
		Vector3(-.026,.243,-.143))
	var grip := prop * low.orthonormalized().interpolate_with(high.orthonormalized(), _lift)
	_bend("LeftUpperArm","LeftLowerArm","LeftHand",grip.origin,Vector3(.32,-1,-.23))
	if model.guard and model.keep_clear:
		model.guard.swivel_clear("Left")
	# Share the turn with the forearm. Align the palm after elbow clearance.
	var wrist: int = _bone["LeftHand"]
	var arm: int = _bone["LeftLowerArm"]
	var elbow := skeleton.get_bone_global_pose(arm)
	var axis := elbow.origin.direction_to(skeleton.get_bone_global_pose(wrist).origin)
	var desired := (_rig.basis.inverse() * grip.basis).orthonormalized()
	var neutral := (desired * skeleton.get_bone_rest(wrist).basis.inverse()).orthonormalized()
	var local_axis := skeleton.get_bone_rest(wrist).origin.normalized()
	var aligned := Basis(Quaternion(neutral * local_axis, axis)) * neutral
	var upper := skeleton.get_bone_global_pose(_bone["LeftUpperArm"]).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(arm, (upper.inverse() * aligned).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(wrist, (aligned.inverse() * desired).get_rotation_quaternion())


func _pose() -> void:
	_relax_fingers()
	model.position.y = 0
	model.position.z = (_bench_front - .03)*seat_weight if seated and not riding else 0.0
	_rig = global_transform.affine_inverse()*skeleton.global_transform
	if seated:
		var surface := _bench_top
		if bench and not riding:
			surface = to_local(bench.to_global(Vector3.UP*_bench_top)).y
		model.position.y = (surface+.044-_joint("Hips").y)*seat_weight
	_rig = global_transform.affine_inverse()*skeleton.global_transform
	if seated and not riding and seat_weight>=.99 and bench:
		model.fit_seat(bench.to_global(Vector3(0, _bench_top, _bench_front)))
	else:
		model.clear_seat()
	if seated and not riding and seat_weight>=.99:
		for side: String in ["Left","Right"]:
			var foot := _joint(side+"Foot")
			var toe := _joint(side+"Toes")
			var spot := to_global(Vector3(foot.x,0,.30+model.position.z))
			var soil := preload("res://world/ground.gd").height_at(spot.x,spot.z)
			var target := to_local(Vector3(spot.x,soil+.095,spot.z))
			_bend(side+"UpperLeg",side+"LowerLeg",side+"Foot",target,Vector3.BACK)
			# Catch the beat with one boot. Leave the ankle, bench and skirt fixed.
			var tap := 0.0
			if side == "Left" and not is_nan(model.banjo_time):
				tap = .033 * model.groove * pow(.5 - .5 * cos(model.banjo_time * model.bpm * TAU / 60.0), 2.0)
			elif side == "Right" and model.fiddle_expression and not is_nan(model.beat_time):
				var beat := model.beat_time * model.bpm / 60.0 * TAU
				tap = .025 * minf(model.groove, 1.0) * pow(.5 - .5 * cos(beat), 2.0)
			_aim(side+"Foot",side+"Toes",Vector3(toe.x-foot.x,-.055 + tap,.13))
	if audience.is_finite():
		var gaze := to_local(audience)
		var turn := clampf(atan2(gaze.x,gaze.z),-.85,.85)
		var neck: int = _bone["Neck"]
		var rest := skeleton.get_bone_rest(neck).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(neck,skeleton.get_bone_pose_rotation(neck).slerp(rest*Quaternion(Vector3.UP,turn),.8))
	var chest_now := _rig*skeleton.get_bone_global_pose(_chest)
	if bow:
		instrument.transform = chest_now.affine_inverse() * _fiddle_place(chest_now)
	else:
		instrument.transform = chest_now.affine_inverse()*_play_place() if seated and not riding else _carry
	(instrument.get_parent() as BoneAttachment3D).on_skeleton_update()
	var prop := chest_now*instrument.transform
	var stroke := _mapped_stroke
	if is_nan(stroke):
		# Keep the original idle strum for songs without a map.
		stroke = sin(_phase*7.0) if playing else 0.0
	if bow:
		if seated and not riding:
			_hold_neck(prop)
		else:
			var fingers := Vector3(-.12,.44,.69).lerp(Vector3(-.50,.43,-.50), _lift)
			_reach("Left",prop*_left_grip,fingers,1)
		var face := prop.basis.z.normalized()
		var axis := prop.basis.y.normalized().cross(face).normalized()
		if axis.x<0:
			axis = -axis # frog on the player's right, tip over to the left
		var contact := prop*STRINGS
		var frog := contact+face*.019-axis*(.27+.15*stroke)
		var resting := Transform3D(Basis.IDENTITY, prop * _body() + Vector3(-.088,-.008,.142))
		var raised := Transform3D(Basis(axis,face,axis.cross(face)),frog)
		bow.transform = resting.interpolate_with(raised, smoothstep(0.0,1.0,_lift))
		var grip := bow.position + bow.basis.x * .05
		var line := Vector3(.36,-.74,.60).lerp((axis*.35-face*.65+Vector3.BACK*.2).normalized(),_lift)
		# Allow the collarbone to follow the bow instead of locking the
		# elbow straight at the end of the stroke.
		if seated and not riding and _lift > 0.0:
			var shoulder := _joint("RightUpperArm") - _joint("RightShoulder")
			var swing := deg_to_rad(14.0 + 10.0 * stroke) * _lift
			_aim("RightShoulder", "RightUpperArm", shoulder.rotated(Vector3.UP, swing))
		var guide := Vector3(-.45,-1,-.23)
		if seated and not riding:
			guide = guide.lerp(Vector3(-.9,-.71,-.25), _lift)
		_reach("Right",grip,line,-1,guide)
		if _lift < 1.0:
			# Pin the parked wrist to the bow instead of passing ribcage
			# movement through a changing forearm angle into the bow hand.
			var wrist := grip - Vector3(.015, -.056, .066)
			_bend("RightUpperArm", "RightLowerArm", "RightHand",
				_joint("RightHand").lerp(wrist, 1.0 - _lift), guide)
			_orient_hand("Right", line)
	elif seated and not riding:
		_play_banjo(prop,stroke)
	else:
		# Retain the chest-mounted carry pose when off the bench.
		for index in _thumb_rest:
			skeleton.set_bone_pose_rotation(index, _thumb_rest[index])
		_reach("Left",prop*Vector3(0,.30,-.06),Vector3(-.25,.72,-.32),1)
		var pick := prop*Vector3(0,-.05,.23)
		_reach("Right",pick,Vector3(.35,-.85,.15),-1,Vector3(-.55,.55,-.55))
	# Elbows roll out of the chest and belly; the hands stay on the strings.
	if model.guard and model.keep_clear:
		if not bow or not seated or riding:
			model.guard.swivel_clear("Left")
		model.guard.swivel_clear("Right")

func _process(delta: float) -> void:
	_phase += delta
	if bow:
		if is_nan(_score_lift):
			var performing := playing and seated and not riding and not walking
			if not _has_live_frame and performing:
				_lift = 1.0
			_lift = move_toward(_lift, 1.0 if performing else 0.0, delta / .48)
		_has_live_frame = true
