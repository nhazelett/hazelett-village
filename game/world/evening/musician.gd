extends Node3D
const Props = preload("res://world/evening/evening_props.gd")
var who := "bramble"
var seated := true
var playing := false
var model: Node3D
var skeleton: Skeleton3D
var instrument := Node3D.new()
var bow: Node3D
var skirts: Array[Node3D] = []
var _phase := 0.0
var _bones := {}

func setup(id: String) -> void:
	who = id
	model = preload("res://characters/settler.glb").instantiate()
	add_child(model)
	model.get_node("AnimationPlayer").stop()
	skeleton = model.find_children("*","Skeleton3D",true,false)[0]
	skeleton.reset_bone_poses()
	for i in skeleton.get_bone_count():
		_bones[str(skeleton.get_bone_name(i))] = i
	var skin := model.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	for i in skin.mesh.get_surface_count():
		var original := skin.mesh.surface_get_material(i) as StandardMaterial3D
		if original.resource_name in ["Hair","Tunic"]:
			var cloth := original.duplicate() as StandardMaterial3D
			if original.resource_name == "Hair":
				cloth.albedo_color = Color("#b3aa98") if id == "bramble" else Color("#ca683e")
			else:
				cloth.albedo_color = Color("#815533") if id == "bramble" else Color("#446e82")
			skin.set_surface_override_material(i,cloth)
	if who == "bramble":
		Props.cylinder(model,Vector3(0,1.786,0),.25,.24,.040,"805933")
		Props.cylinder(model,Vector3(0,1.87,-.01),.158,.132,.16,"86613e")
		Props.cylinder(model,Vector3(0,1.82,-.01),.163,.158,.042,"3c3934")
		Props.oval(model,Vector3(0,1.51,.105),Vector3(.19,.20,.095),"b5aa95")
	else:
		Props.oval(model,Vector3(0,1.72,-.14),Vector3(.25,.25,.23),"b55834")
		for i in 7:
			var a := float(i)*TAU/7
			Props.oval(model,Vector3(.102*sin(a),1.785-.042*absf(sin(a)),.09*cos(a)-.012),Vector3(.109,.119,.105),"bf693b" if i%2 else "a85232")
		skirts.assign([Props.travel_skirt(self,false),Props.travel_skirt(self,true)])
	add_child(instrument)
	if who == "bramble":
		var rim := Props.cylinder(instrument,Vector3.ZERO,.195,.195,.072,"b78b50",16)
		rim.rotation.x = PI/2
		Props.cylinder(instrument,Vector3(0,0,.044),.168,.168,.018,"e8d9ac",16).rotation.x = PI/2
	else:
		Props.oval(instrument,Vector3(-.045,-.02,0),Vector3(.26,.25,.105),"ad632e")
		Props.oval(instrument,Vector3(.075,.05,0),Vector3(.20,.16,.10),"bd783a")
	var tip := Vector3(.50,.28,.02) if who == "bramble" else Vector3(.36,.17,.025)
	Props.beam(instrument,Vector3(.06,.04,.036),tip,.044,"553722")
	Props.box(instrument,tip,Vector3(.077,.085,.05),"92673b")
	for i in 3:
		var spread := Vector3(0,(i-1)*.008,.070)
		Props.beam(instrument,Vector3(-.07,-.039,0)+spread,tip+spread*.8,.003,"dfcd9d")
	if who == "clem":
		bow = Props.beam(instrument,Vector3(-.16,-.22,.095),Vector3(-.01,.33,.095),.015,"584132")
	set_pose(0)

# Aim each existing rig segment in character space. Retain the rest lengths,
# bind axes and skinning of the shared Quaternius settler.
func _aim(bone: String, child: String, dir: Vector3) -> void:
	var index: int = _bones[bone]
	var pose := skeleton.get_bone_global_pose(index)
	var end := skeleton.get_bone_global_pose(_bones[child]).origin
	var wanted := skeleton.global_basis.inverse() * global_basis * dir
	var delta := Quaternion((end-pose.origin).normalized(),wanted.normalized())
	pose.basis = Basis(delta) * pose.basis
	skeleton.set_bone_global_pose(index,pose)

func _joint(bone: String) -> Vector3:
	return to_local(skeleton.to_global(skeleton.get_bone_global_pose(_bones[bone]).origin))

func _reach(side: String, goal: Vector3, outward: float) -> void:
	var arm := "upperarm_"+side
	var forearm := "lowerarm_"+side
	var hand := "hand_"+side
	var shoulder := _joint(arm)
	var upper := shoulder.distance_to(_joint(forearm))
	var lower := _joint(forearm).distance_to(_joint(hand))
	var axis := shoulder.direction_to(goal)
	var reach := clampf(shoulder.distance_to(goal),absf(upper-lower)+.001,upper+lower-.001)
	var along := (upper*upper+reach*reach-lower*lower)/(2*reach)
	var guide := Vector3(outward,-1,-.20)
	var bend := (guide-axis*guide.dot(axis)).normalized()
	var elbow := shoulder+axis*along+bend*sqrt(maxf(0,upper*upper-along*along))
	_aim(arm,forearm,elbow-shoulder)
	_aim(forearm,hand,goal-_joint(forearm))

func set_pose(t: float) -> void:
	model.position.y = -.47 if seated else 0.0
	if not skirts.is_empty():
		skirts[0].visible = not seated
		skirts[1].visible = seated
	instrument.position = Vector3(-.13,1.25+model.position.y,.22) if who == "bramble" else Vector3(-.10,1.48+model.position.y,.18)
	skeleton.reset_bone_poses()
	for side: String in ["l","r"]:
		var sign_x := 1.0 if side == "l" else -1.0
		if seated:
			_aim("thigh_"+side,"calf_"+side,Vector3(sign_x*.18,-.12,.95))
			_aim("calf_"+side,"foot_"+side,Vector3(sign_x*.07,-1,.13))
		var stroke := sin(t*7.0) if playing else 0.0
		var touch := Vector3(.31,.175,.071) if side == "l" else Vector3(.01,.02+.075*stroke,.078)
		if who == "clem":
			touch = Vector3(.24,.13,.063) if side == "l" else Vector3(-.15,-.17+.13*stroke,.095)
		_reach(side,instrument.position+touch,sign_x)
	if bow:
		bow.position.y = .05 + (sin(t*4)*.13 if playing else 0.0)

func _process(delta: float) -> void:
	_phase += delta
	if playing and is_visible_in_tree() and DisplayServer.get_name() != "headless":
		set_pose(_phase)
