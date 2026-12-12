extends Node3D
## The same frozen rig is used by the fitting room, the contact sheet and GUT.

const Body = preload("res://characters/settler_body.gd")
const Combo = preload("res://world/combo_pose.gd")
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Human = preload("res://characters/meshy_humanoid.gd")
const POSES := ["Standing","Mid-run","Chop","Mine","Sword light 1","Shield block","Hearth"]
# C4b PR 86 reference beats, until the moves ship in the main catalog.
const REFERENCE := [{"twist":35,"bend":8,"lean":0,"crouch":0.08,"tuck":0,"head":0,"r_lift":20,"r_reach":90,"r_elbow":8,"l_lift":25,"l_reach":70,"l_elbow":95,"height":0,"forward":0.25,"side":0,"spin_y":0,"spin_x":0,"spin_z":0},{"twist":12,"bend":12,"lean":0,"crouch":0.14,"tuck":0,"head":0,"r_lift":15,"r_reach":-15,"r_elbow":40,"l_lift":35,"l_reach":80,"l_elbow":100,"height":0,"forward":0,"side":0,"spin_y":0,"spin_x":0,"spin_z":0}]
var actor
var sk: Skeleton3D
var bench: Node3D
var prop: Node3D
var seat := 0.0
var pose := 0


func _ready() -> void:
	var player: Node = load("res://world/player.tscn").instantiate()
	actor = player.get_node("Settler")
	player.remove_child(actor)
	player.free()
	actor.transform = Transform3D.IDENTITY
	add_child(actor)
	actor.animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	sk = actor.mesh.get_parent()
	actor.adapt.active = false
	actor.tint_clothing(Color("487577"))


func show_pose(which: int, fraction := -1.0) -> void:
	pose = which
	if bench:
		bench.free()
	if prop:
		prop.free()
	actor.swing.active = false
	if actor.swing.tool:
		actor.swing.tool.hide()
	actor.get_node("Model").transform = actor.combo.base
	sk.reset_bone_poses()
	var anim: AnimationPlayer = actor.animation
	anim.stop()
	anim.play(&"move/Jog" if which==1 else &"Idle",0)
	anim.seek(anim.current_animation_length*.34 if which==1 else .1,true)
	actor.swing.active = which in [2,3]
	actor.adapt.apply()
	if which in [2,3]:
		var swing = actor.swing
		swing.start("stone_axe" if which==2 else "stone_pick",1.,0.)
		swing.active = false
		swing.weight = 1.
		swing.apply(swing.contact_fraction() if fraction<0 else fraction)
		swing.tool.show()
	elif which in [4,5,6]:
		var beat := Combo.neutral()
		if which in [4,5]:
			beat = REFERENCE[which-4]
			var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Combo.DATA))
			for move in catalog.combos:
				if move.name == POSES[which]:
					for key in Combo.tidy(move).beats:
						if key.hit or which==5:
							beat = key.pose
							break
		else:
			beat.merge({"r_lift":22.,"l_lift":22.,"r_elbow":74.,"l_elbow":74.},true)
		actor.combo.apply(beat)
		# Center the camera on the travelling body.
		actor.get_node("Model").position = Vector3.ZERO
		if which==6:
			_sit()
		else:
			_attach(which==4)
	if which not in [2,3]:
		actor.physique.guard.apply()


func _attach(sword: bool) -> void:
	var side := "Right" if sword else "Left"
	var hand := sk.find_bone(side+"Hand")
	actor.swing._curl(sk,side,1.)
	var at := sk.get_bone_global_pose(hand)
	var grip: Vector3 = at * actor.swing._palm(sk,side,hand)
	prop = load("res://art/meshy/weapons/" + ("sword" if sword else "shield") + ".glb").instantiate()
	actor.get_node("Model").add_child(prop)
	prop.scale = Vector3.ONE * (.95 if sword else .58) / actor.physique.size
	if sword:
		var axis: Vector3 = (at.basis * actor.swing._hand_frame(sk,hand).z).normalized()
		if axis.z<0: axis = -axis
		prop.quaternion = Quaternion(Vector3.UP,axis)
		prop.position = grip + axis*.95*.41/actor.physique.size
	else:
		prop.position = grip + Vector3.BACK*.103/actor.physique.size


func _sit() -> void:
	bench = Meshy.fit_width(preload("res://art/meshy/decor/log_bench.glb"),1.6)
	add_child(bench)
	seat = (Human.seat_top(bench)-global_position.y)/actor.physique.size
	var hips := sk.find_bone("Hips")
	var hip := sk.get_bone_global_pose(hips)
	var height := seat + .12
	# Center the weight toward the front of the log. Replant after each
	# correction because the material beneath the thigh rotates with the knee.
	bench.position.z = -.105
	for step in 5:
		hip.origin = Vector3(0,height,0)
		sk.set_bone_global_pose(hips,hip)
		for side in ["Left","Right"]:
			var sign_x := 1. if side=="Left" else -1.
			var foot := sk.find_bone(side+"Foot")
			var ankle := sk.get_bone_global_rest(foot)
			var thigh := sk.get_bone_global_pose(sk.find_bone(side+"UpperLeg")).origin
			var leg_length := sk.get_bone_rest(foot).origin.length()+sk.get_bone_rest(sk.find_bone(side+"LowerLeg")).origin.length()
			var target := Vector3(sign_x*.19,ankle.origin.y-actor.mesh.mesh.get_aabb().position.y,.45)
			target = thigh + (target-thigh).limit_length(leg_length-.005)
			target.y = ankle.origin.y-actor.mesh.mesh.get_aabb().position.y
			var flat := Vector2(target.x-thigh.x,target.z-thigh.z)
			flat = flat.limit_length(sqrt(maxf(0.,pow(leg_length-.004,2)-pow(thigh.y-target.y,2))))
			target.x = thigh.x+flat.x
			target.z = thigh.z+flat.y
			actor.swing._two_bone(sk,side+"UpperLeg",side+"LowerLeg",side+"Foot",target,Vector3.BACK)
			sk.set_bone_global_pose(foot,Transform3D(ankle.basis,sk.get_bone_global_pose(foot).origin))
		var gap := preload("res://characters/body_contact.gd").support(actor.mesh).z - seat
		if absf(gap)<.001:
			break
		height -= gap
