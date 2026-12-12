extends Node3D

const Human = preload("res://characters/meshy_humanoid.gd")
const Props = preload("res://world/evening/evening_props.gd")
const BANJO := "res://art/meshy/props/banjo.glb"
const FIDDLE := "res://art/meshy/props/fiddle.glb"
var who: String
var seated := true
var walking := false
var playing := false
var model: Human
var skeleton: Skeleton3D
var instrument: Node3D
var bow: Node3D
var _chest: int
var bench: MeshInstance3D
var riding := false
var seat_weight := 1.0
var _bench_top := 0.0
var _palm_frames := {}
var _phase := 0.0
var audience := Vector3.INF
var _bone := {}
var _rig: Transform3D
var _left_grip: Vector3
var _bridge: Vector3
var _carry: Transform3D
var _lift := 0.0
var _has_live_frame := false
## Where the strings sit under the bow, in the fiddle's own units.
const STRINGS := Vector3(0,-.11,.072)
## Banjo: where the picking fingers touch the strings, in the banjo's units.
const PICK := Vector3(0,-.05,.23)

func setup(id: String) -> void:
	who = id
	model = Human.new()
	add_child(model)
	model.setup("res://art/meshy/characters/%s.glb" % id,1.65 if id=="bramble" else 1.75)
	skeleton = model.skeleton
	model.arms_busy = true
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
	for side: String in ["Left","Right"]:
		var wrist := skeleton.get_bone_global_rest(_bone[side+"Hand"])
		var tip := skeleton.get_bone_global_rest(_bone[side+"MiddleProximal"])
		var axis := wrist.origin.direction_to(tip.origin)
		_palm_frames[side] = wrist.basis.orthonormalized().inverse()*Basis.looking_at(axis,Vector3.UP)
	var banjo := id=="bramble"
	instrument = (load(BANJO if banjo else FIDDLE) as PackedScene).instantiate()
	_attach(instrument,&"UpperChest")
	# Bramble keeps his travelling grip. Clem rests the fiddle across her lap.
	var carry := _held(Vector3(.86,.47,.17),Vector3.BACK) if banjo else _held(Vector3(.94,.26,.18),Vector3(-.14,.60,.79))
	var carry_at := Vector3(-.11,hip.y+.13,.22) if banjo else Vector3(-.17,hip.y+.22,.30)
	_carry = chest.affine_inverse()*Transform3D(carry,carry_at-carry*_body())
	instrument.transform = _carry
	_left_grip = Vector3(0,.30,-.06) if banjo else Vector3(0,.30,-.035)
	_bridge = Vector3(0,-.25,.23) if banjo else Vector3(0,-.17,.065)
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

func _body() -> Vector3:
	return Vector3(0,-.29,.15) if who=="bramble" else Vector3(0,-.29,0)

## Instrument axes: neck along `neck`, strings facing `face`, scaled to size.
func _held(neck: Vector3, face: Vector3) -> Basis:
	var banjo := who=="bramble"
	neck = neck.normalized()
	var across := neck.cross(face.normalized()).normalized()
	var orientation := Basis(across,neck,across.cross(neck))
	return orientation*Basis(Vector3.RIGHT,.49 if banjo else .06)*(.84 if banjo else .60)

## Playing: the instrument has its own place on the body (banjo drum on the
## right thigh, fiddle tucked under the chin) and the hands reach for it.
func _play_place() -> Transform3D:
	if who=="bramble":
		var axes := _held(Vector3(.84,.42,.34),Vector3(-.05,.35,1))
		var drum := _joint("Hips").lerp(_joint("RightLowerLeg"),.55)+Vector3(.04,.15,.07)
		return Transform3D(axes,drum-axes*_body())
	var axes := _held(Vector3(.72,.10,.69),Vector3(-.55,.83,0))
	var chin := _joint("Neck")+Vector3(.075,-.085,.10)
	return Transform3D(axes,chin-axes*_body())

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

func set_pose(t: float) -> void:
	if riding or walking:
		_has_live_frame = true
	# A direct seek into an existing duet starts on the current stroke.
	if bow and not _has_live_frame and playing and seated and not riding and not walking:
		_lift = 1.0
	_phase = t
	var clip := &"Sit" if seated else (&"Walk" if walking else &"Idle")
	model.play(clip)
	model.animation.advance(0)
	model.curl_hands()
	model.add_life(_phase)
	_pose()

# This reduced rig has a single fingertip on each hand. Preserve the
# sculpted grip while the forearm and wrist aim the entire palm.
func _relax_fingers() -> void:
	var banjo := who=="bramble"
	# Clem plays with her whole body; Bramble keeps an easy old-timer bob.
	model.groove = ((.5 if banjo else 1.5) if playing else 0.0)
	model.curl["Left"] = (.75 if banjo else .8) if playing else .35
	model.curl["Right"] = (.45 if banjo else .55) if playing else .35
	model.curl_hands()

func _pose() -> void:
	_relax_fingers()
	model.position.y = 0
	model.position.z = .16*seat_weight if seated and not riding else 0.0
	_rig = global_transform.affine_inverse()*skeleton.global_transform
	if seated:
		var surface := _bench_top
		if bench and not riding:
			surface = to_local(bench.to_global(Vector3.UP*_bench_top)).y
		model.position.y = (surface+.028-_joint("Hips").y)*seat_weight
	_rig = global_transform.affine_inverse()*skeleton.global_transform
	if seated and not riding and seat_weight>=.99:
		for side: String in ["Left","Right"]:
			var foot := _joint(side+"Foot")
			var toe := _joint(side+"Toes")
			var spot := to_global(Vector3(foot.x,0,.30+model.position.z))
			var soil := preload("res://world/ground.gd").height_at(spot.x,spot.z)
			var target := to_local(Vector3(spot.x,soil+.095,spot.z))
			_bend(side+"UpperLeg",side+"LowerLeg",side+"Foot",target,Vector3.BACK)
			_aim(side+"Foot",side+"Toes",Vector3(toe.x-foot.x,-.055,.13))
	if audience.is_finite():
		var gaze := to_local(audience)
		var turn := clampf(atan2(gaze.x,gaze.z),-.85,.85)
		var neck: int = _bone["Neck"]
		var rest := skeleton.get_bone_rest(neck).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(neck,skeleton.get_bone_pose_rotation(neck).slerp(rest*Quaternion(Vector3.UP,turn),.8))
	var chest_now := _rig*skeleton.get_bone_global_pose(_chest)
	if bow:
		var low := chest_now * _carry
		var high := _play_place()
		# Rotate around the fiddle body, keeping its neck and bow outside the chest.
		var weight := smoothstep(0.0, 1.0, _lift)
		var pose := low.interpolate_with(high, weight)
		pose.origin = (low*_body()).lerp(high*_body(),weight) - pose.basis*_body()
		pose.origin.z += .075*sin(PI*weight)
		instrument.transform = chest_now.affine_inverse()*pose
	else:
		instrument.transform = chest_now.affine_inverse()*_play_place() if seated and not riding else _carry
	(instrument.get_parent() as BoneAttachment3D).on_skeleton_update()
	var prop := chest_now*instrument.transform
	var stroke := sin(_phase*7.0) if playing else 0.0
	var left := prop*_left_grip
	var bridge := prop*_bridge
	var fret := Vector3(-.50,.43,-.50) if bow else Vector3(-.25,.72,-.32)
	_reach("Left",left,fret,1)
	if bow:
		var face := prop.basis.z.normalized()
		var axis := prop.basis.y.normalized().cross(face).normalized()
		if axis.x<0:
			axis = -axis # frog on the player's right, tip over to the left
		var contact := prop*STRINGS
		var frog := contact+face*.019-axis*(.27+.15*(stroke if _lift>=1.0 else 0.0))
		var at_rest := Transform3D(prop.basis.orthonormalized().rotated(face,PI/2), prop*Vector3(0,-.43,.13))
		bow.transform = at_rest.interpolate_with(Transform3D(Basis(axis,face,axis.cross(face)),frog), smoothstep(0.0,1.0,_lift))
		frog = bow.position
		axis = bow.basis.x
		_reach("Right",frog+axis*.05,(axis*.35-face*.65+Vector3.BACK*.2).normalized(),-1)
	else:
		# Picking hand between the bridge and the neck; the forearm drapes over
		# the top of the rim (elbow out, back and up), like Nick's photo.
		var pick := prop*(PICK+Vector3(0,.035*stroke,0))
		_reach("Right",pick,Vector3(.35,-.85,.15),-1,Vector3(-.55,.55,-.55))
	# Elbows roll out of the chest and belly; the hands stay on the strings.
	if model.guard and model.keep_clear:
		model.guard.swivel_clear("Left")
		model.guard.swivel_clear("Right")

func _process(delta: float) -> void:
	_phase += delta
	if bow:
		var performing := playing and seated and not riding and not walking
		# Only animate the lift if the audience saw the preceding carry pose.
		if not _has_live_frame and performing:
			_lift = 1.0
		_has_live_frame = true
		_lift = move_toward(_lift, 1.0 if performing else 0.0, delta / .48)
