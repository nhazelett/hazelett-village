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
	# The banjo's baked neck tilts back 28 degrees. Align its strings before
	# fitting the drum against his lap. The fiddle's strings face upward.
	var neck := Vector3(.86,.47,.17).normalized() if banjo else Vector3(.72,-.15,.68).normalized()
	var face := Vector3.BACK if banjo else Vector3.UP
	var across := neck.cross(face).normalized()
	var orientation := Basis(across,neck,across.cross(neck))
	var body := Vector3(0,-.29,.15) if banjo else Vector3(0,-.29,0)
	var size := .84 if banjo else .60
	var axes := orientation * Basis(Vector3.RIGHT,.49 if banjo else .06) * size
	var rest_center := Vector3(-.11,hip.y+.13,.22) if banjo else Vector3(.07,chest.origin.y+.095,.145)
	instrument.transform = chest.affine_inverse()*Transform3D(axes,rest_center-axes*body)
	_left_grip = Vector3(0,.16,-.08) if banjo else Vector3(0,.10,-.018)
	_bridge = Vector3(0,-.25,.23) if banjo else Vector3(0,-.17,.065)
	if not banjo:
		bow = Node3D.new()
		_attach(bow,&"RightHand")
		Props.beam(bow,Vector3.ZERO,Vector3.RIGHT*.54,.013,"65462e")
		Props.beam(bow,Vector3(0,-.017,0),Vector3(.54,-.011,0),.006,"eedfc4")
		Props.box(bow,Vector3(.035,-.009,0),Vector3(.05,.018,.016),"393327")
	model.pose_sampled.connect(_pose)
	set_pose(0)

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
func _reach(side: String, grip: Vector3, fingers: Vector3, sign_x: float) -> void:
	var hand := side+"Hand"
	var elbow := Vector3(sign_x*.45,-1,-.23)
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
	_phase = t
	var clip := &"Sit" if seated else (&"Walk" if walking else &"Idle")
	model.play(clip)
	model.animation.advance(0)
	_pose()

# This reduced rig has a single fingertip on each hand. Preserve the
# sculpted grip while the forearm and wrist aim the entire palm.
func _relax_fingers() -> void:
	for side in ["Left","Right"]:
		var finger: int = _bone[side+"MiddleProximal"]
		skeleton.set_bone_pose_rotation(finger,skeleton.get_bone_rest(finger).basis.get_rotation_quaternion())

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
	(instrument.get_parent() as BoneAttachment3D).on_skeleton_update()
	var prop := _rig*skeleton.get_bone_global_pose(_chest)*instrument.transform
	var stroke := sin(_phase*7.0) if playing else 0.0
	var left := prop*_left_grip
	var bridge := prop*_bridge
	var fret := Vector3(-.50,.43,-.50) if bow else Vector3(-.25,.72,-.32)
	_reach("Left",left,fret,1)
	if bow:
		var axis := Vector3(.73,.33,-.60).normalized()
		var grip := bridge-axis*(.25+.095*stroke)+Vector3.UP*.014
		_reach("Right",grip,Vector3(.80,.08,.45),-1)
		(bow.get_parent() as BoneAttachment3D).on_skeleton_update()
		var right := _rig*skeleton.get_bone_global_pose(_bone[&"RightHand"])
		var palm := _joint("RightHand").lerp(_joint("RightMiddleProximal"),.48)
		var normal := axis.cross(Vector3.UP).normalized()
		bow.transform = right.affine_inverse()*Transform3D(Basis(axis,normal.cross(axis),normal),palm)
	else:
		_reach("Right",bridge+Vector3(0,.043*stroke,0),Vector3(.52,-.78,.24),-1)
	# Elbows roll out of the chest and belly; the hands stay on the strings.
	if model.guard and model.keep_clear:
		model.guard.swivel_clear("Left")
		model.guard.swivel_clear("Right")
		if bow:
			(bow.get_parent() as BoneAttachment3D).on_skeleton_update()

func _process(delta: float) -> void:
	_phase += delta
