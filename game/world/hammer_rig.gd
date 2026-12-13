extends RefCounted
## In bind coordinates the settler faces +Z, left is +X. Neither the
## equipment nor the ground scales with the player's height.
const Track = preload("res://world/hammer_motion.gd")
const SIDES := ["Left","Right"]
var track := Track.new()
var head_points := PackedVector3Array()
var source_id := 0
var last := {}
var span := 0.0
var base := Vector3.ZERO
var synced_tick := 0
var _boots := [Vector3.ZERO,Vector3.ZERO]
var _step := 0.0
var _moving := 0


func rest(swing) -> void:
	track.begin("hammer_sweep",1.05,.56,{})
	_measure(swing)


func start(swing, previous: Dictionary) -> void:
	var held: bool = swing.kind == "hammer_brace"
	var hit: float = .08 if held else swing.seconds * swing.contact_fraction()
	track.begin(swing.kind, swing.seconds, hit, previous)
	base = swing.settler.global_position
	_boots.fill(Vector3.ZERO)
	_moving = 0
	_step = 0.0
	synced_tick = Engine.get_physics_frames()
	_measure(swing)


# One planted boot and one short step under the steady guard. Integrate
# actual displacement on physics ticks, including backward and side steps.
func guard_step(model, delta: float) -> void:
	var travel: Vector3 = model.global_position-base
	base = model.global_position
	travel = model.global_basis.orthonormalized().transposed()*travel / model.physique.size
	travel.y = 0.0
	for i in 2:
		_boots[i] = (_boots[i]-travel).limit_length(.24)
	if _step == 0.0:
		if travel.length_squared() < .000001 and _boots[_moving].length_squared() < .0004:
			return
		if travel.length_squared() > .000001:
			_moving = 0 if travel.dot(Vector3(.63,0,.575)) > 0.0 else 1
			if _boots[1-_moving].length_squared() > _boots[_moving].length_squared():
				_moving = 1-_moving
	var advance := minf(1.0-_step,delta/.16)
	var goal := (travel*(.08/delta)).limit_length(.16)
	_boots[_moving] = _boots[_moving].lerp(goal,advance/(1.0-_step))
	_step += advance
	_boots[_moving].y = .065*sin(PI*_step)
	if _step >= 1.0:
		_step = 0.0
		_moving = 1-_moving


func _measure(swing) -> void:
	if not is_instance_valid(swing.tool) or source_id == swing.tool.get_instance_id():
		return
	source_id = swing.tool.get_instance_id()
	head_points.clear()
	# Cache the actual rim instead of guessing its height from a box.
	for mesh: MeshInstance3D in swing.tool.find_children("*","MeshInstance3D",true,false):
		var local: Transform3D = swing.tool.global_transform.affine_inverse() * mesh.global_transform
		for surface in mesh.mesh.get_surface_count():
			var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for v in vertices:
				var point := local * v
				if point.y > .86:
					head_points.append(point)


func pose(swing, sk: Skeleton3D) -> void:
	var p := track.sample(0.0 if swing.carrying else swing.time)
	last = p
	var size: float = swing.settler.physique.size
	var hips := sk.find_bone("Hips")
	var yaw := Basis(Vector3.UP, deg_to_rad(p.turn))
	var lean := Basis(Vector3.RIGHT, deg_to_rad(p.bend))
	var pivot := Vector3(p.x*.01, .92 - p.drop*.01 + p.flight, p.z*.01)
	if swing.carrying:
		# Keep the running and walking clips under the upper body.
		var walking := sk.get_bone_global_pose(hips).origin
		_grip(swing,sk,p,size,yaw,lean,walking)
		return
	var pelvis := Basis(Vector3.UP, deg_to_rad(p.hip))
	sk.set_bone_global_pose(hips, Transform3D(pelvis * Basis(Vector3.RIGHT,deg_to_rad(.22*p.bend)),pivot))
	# Layer the torso rotation in global bind space to remove breathing
	# from the brace. Keep the gaze on the encounter through the turn.
	for row in [["Spine",.35],["Chest",.72],["UpperChest",1.0],["Neck",.60],["Head",.28]]:
		var bone := sk.find_bone(row[0])
		var f: float = row[1]
		var twist: float = lerpf(p.hip,p.turn,f) if f >= .35 and row[0] != "Neck" else p.turn*f
		var g := sk.get_bone_global_pose(bone)
		g.basis = Basis(Vector3.UP,deg_to_rad(twist))*Basis(Vector3.RIGHT,deg_to_rad(p.bend*f))
		sk.set_bone_global_pose(bone,g)
	pivot.y -= _plant(swing, sk, p, size)
	_grip(swing, sk, p, size, yaw, lean, pivot)


func _plant(swing, sk: Skeleton3D, p: Dictionary, size: float) -> float:
	var model: Node3D = swing.settler
	var stride := model.global_basis.orthonormalized().transposed() * (model.global_position-base) / size
	swing.foot_error = 0.0
	var targets: Array[Vector3] = []
	var lower := 0.0
	for side: String in SIDES:
		var left := side == "Left"
		var sign_x := 1.0 if left else -1.0
		var plant := float(p.left if left else p.right)
		var idle := Vector3(.21,.0905,.09) if left else Vector3(-.15,.0905,-.325)
		var wide := Vector3(.31,.0905,.255) if left else Vector3(-.32,.0905,-.32)
		var target := idle.lerp(wide,plant)
		if swing.kind == "hammer_brace":
			target += _boots[0 if left else 1]
		target.y += (.07 if left else .055)*sin(plant*PI)
		# During a travelling attack the rear boot releases at takeoff.
		# The lead boot lands before the impact, even on a truncated step.
		var release := smoothstep(.22,.78,p.phase) if left else smoothstep(.54,.91,p.phase)
		var travel := clampf(stride.z,0.0,.42)
		target.z -= travel * (1.0-release)
		if not left:
			target.y += .16*travel*sin(release*PI)
		target.y += p.flight * (1.35 if left else 1.08)
		targets.append(target)
		# Lower the pelvis before either IK solve when a wide plant would
		# straighten one leg past its reach. Leave a little flex at the knee.
		var thigh := sk.get_bone_global_pose(sk.find_bone(side+"UpperLeg")).origin
		var shin := sk.get_bone_global_pose(sk.find_bone(side+"LowerLeg")).origin
		var foot := sk.get_bone_global_pose(sk.find_bone(side+"Foot")).origin
		var reach := thigh.distance_to(shin)+shin.distance_to(foot)-.012
		var delta := thigh-target
		var height := sqrt(maxf(.0,reach*reach-delta.x*delta.x-delta.z*delta.z))
		lower = maxf(lower,delta.y-height)
	if lower > 0.0:
		var hips := sk.find_bone("Hips")
		var pose := sk.get_bone_global_pose(hips)
		pose.origin.y -= lower
		sk.set_bone_global_pose(hips,pose)
	for i in SIDES.size():
		var side: String = SIDES[i]
		var sign_x := 1.0 if i==0 else -1.0
		var plant := float(p.left if i==0 else p.right)
		var target := targets[i]
		var ankle := sk.find_bone(side+"Foot")
		# Let the loaded knee and toe open with the pelvis while the
		# planted ankle stays at its solved position.
		var pivot := deg_to_rad(p.hip)*.42*plant if swing.kind != "hammer_brace" else 0.0
		var pole := Vector3(sign_x*(.40+.24*plant),0,1).rotated(Vector3.UP,pivot)
		swing._two_bone(sk,side+"UpperLeg",side+"LowerLeg",side+"Foot",target,pole)
		var foot := sk.get_bone_global_pose(ankle)
		foot.basis = Basis(Vector3.UP,sign_x*(.12+.23*plant)+pivot)*sk.get_bone_global_rest(ankle).basis
		sk.set_bone_global_pose(ankle,foot)
		var toe := sk.find_bone(side+"Toes")
		if toe >= 0:
			sk.set_bone_pose_rotation(toe,sk.get_bone_rest(toe).basis.get_rotation_quaternion())
		swing.foot_error = maxf(swing.foot_error,foot.origin.distance_to(target)*size)
	return lower


func _grip(swing, sk: Skeleton3D, p: Dictionary, size: float, yaw: Basis, lean: Basis, pivot: Vector3) -> void:
	var wearer = swing.settler
	var hand_fit = wearer.sword_hand
	var frame := Basis(Vector3.UP,deg_to_rad(p.yaw))*Basis(Vector3.RIGHT,-deg_to_rad(p.pitch))
	var dir := frame.z
	var tool_basis := Basis(frame.x,dir,-frame.y)*Basis(Vector3.UP,deg_to_rad(p.roll))
	span = p.gap*.01*size
	var middle := pivot + yaw * Vector3(p.cx*.01, (p.cy-92.0+p.drop)*.01, p.cz*.01)
	var low := middle - dir * (span*.5/size)
	var min_y := _floor_limit(wearer,low,tool_basis,size)
	low.y = lerpf(maxf(low.y,min_y),min_y,p.floor_lock)
	var arms := []
	for side: String in SIDES:
		var right := side == "Right"
		var s := -1.0 if right else 1.0
		var socket: Transform3D = hand_fit.socket if right else hand_fit.left_socket
		var along := dir*(span/size) if right else Vector3.ZERO
		var upper := sk.find_bone(side+"UpperArm")
		var shoulder := sk.find_bone(side+"Shoulder")
		var root := sk.get_bone_global_pose(shoulder)
		var elevation := smoothstep(1.17,1.75,middle.y)
		var roll := Basis(Vector3.BACK,s*elevation*.57)
		var protract := Basis(Vector3.UP,-s*(.63+minf(.32,wearer.physique.span*2.5)))
		root.basis = yaw*lean*protract*roll*sk.get_bone_global_rest(shoulder).basis
		sk.set_bone_global_pose(shoulder,root)
		var origin := sk.get_bone_global_pose(upper).origin
		var elbow := sk.get_bone_global_pose(sk.find_bone(side+"LowerArm")).origin
		var wrist := sk.get_bone_global_pose(sk.find_bone(side+"Hand")).origin
		var reach := origin.distance_to(elbow)+elbow.distance_to(wrist)-.006
		# The thumb axis follows the shaft. Transport the knuckle axis
		# through the vertical apex instead of crossing two parallel axes.
		var across := (-s*frame.x*.79 - frame.y*.61).normalized()
		var facing := Basis(across,dir,across.cross(dir))*socket.basis.transposed()
		arms.append({"origin":origin,"reach":reach,"basis":facing,"socket":socket.origin,
				"shift":along-facing*socket.origin, "pole":yaw*Vector3(s*1.35,-1.0,-.42)})
	# Project the rigid pair of wrist targets into both reach spheres.
	# Near the ground project in the horizontal plane to keep the rim down.
	for iteration in 10:
		var solved := true
		for arm: Dictionary in arms:
			var v: Vector3 = low + arm.shift - arm.origin
			if v.length_squared() <= arm.reach*arm.reach:
				continue
			solved = false
			var step := v.limit_length(arm.reach) - v
			if low.y + step.y < min_y or p.floor_lock > .999:
				step.y = min_y - low.y
				var horizontal := v.slide(Vector3.UP)
				var radius := sqrt(maxf(0.0,arm.reach*arm.reach-pow(v.y+step.y,2)))
				step += horizontal.limit_length(radius) - horizontal
			low += step
		if solved:
			break
	if is_instance_valid(swing.tool):
		swing.tool.transform = Transform3D(tool_basis,low*size)
	swing.last_error = 0.0
	for i in SIDES.size():
		var side: String = SIDES[i]
		var arm: Dictionary = arms[i]
		var hand := sk.find_bone(side+"Hand")
		swing._two_bone(sk,side+"UpperArm",side+"LowerArm",side+"Hand",low+arm.shift,arm.pole)
		wearer.physique.guard.swivel_clear(side)
		var wrist := sk.get_bone_global_pose(hand)
		wrist.basis = arm.basis
		sk.set_bone_global_pose(hand,wrist)
		var point: Vector3 = wrist*arm.socket
		swing._palms[side] = point
		swing.last_error = maxf(swing.last_error,point.distance_to(low+dir*(span*i/size))*size)
	hand_fit.close_both(sk)


func _floor_limit(wearer: Node3D, low: Vector3, basis: Basis, size: float) -> float:
	if head_points.is_empty() or basis.y.y > .48:
		return -1.0
	var centre := low*size + basis.y*1.06
	var pos := wearer.to_global(centre)
	var query := PhysicsRayQueryParameters3D.create(pos+Vector3.UP, pos-Vector3.UP*2.0, 1)
	var hit := wearer.get_world_3d().direct_space_state.intersect_ray(query)
	var up := Vector3.UP
	var ground := Vector3.ZERO
	if not hit.is_empty() and hit.normal.y > .55:
		ground = wearer.to_local(hit.position)
		up = wearer.global_basis.transposed()*hit.normal
	var local_up := basis.transposed()*up
	var bottom := INF
	for point in head_points:
		bottom = minf(bottom,point.dot(local_up))
	return (up.dot(ground-low.slide(Vector3.UP)*size)-bottom)/(size*up.y)
