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
var _seat_drop: float
var _phase := 0.0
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
	model.arms_busy = true # always holding the banjo or fiddle
	for i in skeleton.get_bone_count():
		_bone[skeleton.get_bone_name(i)] = i
	_chest = _bone[&"UpperChest"]
	_rig = global_transform.affine_inverse()*skeleton.global_transform
	var chest := _rig*skeleton.get_bone_global_rest(_chest)
	var hip := _rig*skeleton.get_bone_global_rest(_bone[&"Hips"]).origin
	_seat_drop = hip.y - .57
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
	_left_grip = Vector3(0,.16,-.08) if banjo else Vector3(0,.22,-.018)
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
	var arm := side+"UpperArm"
	var forearm := side+"LowerArm"
	var hand := side+"Hand"
	var shoulder := _joint(arm)
	var goal := grip-fingers.normalized()*.064
	var upper := shoulder.distance_to(_joint(forearm))
	var lower := _joint(forearm).distance_to(_joint(hand))
	var axis := shoulder.direction_to(goal)
	var reach := clampf(shoulder.distance_to(goal),absf(upper-lower)+.001,upper+lower-.001)
	var along := (upper*upper+reach*reach-lower*lower)/(2*reach)
	var guide := Vector3(sign_x,-1,-.20)
	var bend := (guide-axis*guide.dot(axis)).normalized()
	var elbow := shoulder+axis*along+bend*sqrt(maxf(0,upper*upper-along*along))
	_aim(arm,forearm,elbow-shoulder)
	_aim(forearm,hand,goal-_joint(forearm))
	_aim(hand,side+"MiddleProximal",fingers)

func set_pose(t: float) -> void:
	_phase = t
	model.play(&"Sit" if seated else (&"Walk" if walking else &"Idle"))
	model.animation.advance(0)
	_pose()

func _pose() -> void:
	model.position.y = -_seat_drop if seated else 0.0
	_rig = global_transform.affine_inverse()*skeleton.global_transform
	(instrument.get_parent() as BoneAttachment3D).on_skeleton_update()
	var prop := _rig*skeleton.get_bone_global_pose(_chest)*instrument.transform
	var stroke := sin(_phase*7.0) if playing else 0.0
	var left := prop*_left_grip
	var bridge := prop*_bridge
	_reach("Left",left,Vector3(-.35,.34,-.65),1)
	if bow:
		var axis := Vector3(.73,.33,-.60).normalized()
		var grip := bridge-axis*(.25+.095*stroke)+Vector3.UP*.014
		_reach("Right",grip,Vector3(.80,.08,.45),-1)
		(bow.get_parent() as BoneAttachment3D).on_skeleton_update()
		var right := _rig*skeleton.get_bone_global_pose(_bone[&"RightHand"])
		var palm := _joint("RightHand")+Vector3(.80,.08,.45).normalized()*.064
		var normal := axis.cross(Vector3.UP).normalized()
		bow.transform = right.affine_inverse()*Transform3D(Basis(axis,normal.cross(axis),normal),palm)
	else:
		_reach("Right",bridge+Vector3(0,.043*stroke,0),Vector3(.7,-.65,-.12),-1)

func _process(delta: float) -> void:
	_phase += delta
