extends Skeleton3D
## Bind the existing unrigged Meshy stump once. Use its original local units
## and UVs. The trunk, beard and nine spreading roots share one continuous skin.
const ANGLES := [-154,-127,-81,-40,25,63,100,137,174]
const STRIDE := 1.6
var gait := 0.0
var walking := 0.0
var last_at := Vector3.INF
var last_yaw := 0.0
var direction := Vector3.ZERO

func bind_model(model: Node3D) -> void:
	var view := model.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	view.get_parent().add_child(self)
	view.owner = null
	view.reparent(self,false)
	add_bone("Trunk")
	for i in ANGLES.size():
		add_bone("Root%d"%i)
	var data := view.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices := PackedInt32Array()
	var weights := PackedFloat32Array()
	indices.resize(vertices.size()*4)
	weights.resize(vertices.size()*4)
	for i in vertices.size():
		var v := vertices[i]
		var theta := atan2(v.x,v.z)
		var best := INF
		var index := 0
		var other := 0
		var second := INF
		for j in ANGLES.size():
			var dist := absf(angle_difference(theta,deg_to_rad(ANGLES[j])))
			if dist<best:
				second = best
				other = index
				best = dist
				index = j
			elif dist<second:
				second = dist
				other = j
		# Keep the hanging beard attached to the face. Ease across the root collar.
		var radial := Vector2(v.x,v.z).length()
		var w := smoothstep(.042,.228,-v.y)*smoothstep(.14,.30,radial)
		var beard := (1.0-smoothstep(.09,.29,absf(theta)))*smoothstep(-.225,-.157,v.y)
		w *= 1.0-beard
		# Soften the seam where two roots share a fork.
		var blend := .5*(1.0-smoothstep(0,.34,second-best))
		indices[4*i+1] = index+1
		indices[4*i+2] = other+1
		weights[4*i] = 1.0-w
		weights[4*i+1] = w*(1.0-blend)
		weights[4*i+2] = w*blend
	data[Mesh.ARRAY_BONES] = indices
	data[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(0,view.get_active_material(0))
	view.mesh = mesh
	view.skeleton = NodePath("..")
	view.skin = create_skin_from_rest_transforms()
	view.extra_cull_margin = 2.0

func step(at: Vector3, yaw: float, delta: float) -> void:
	if last_at.is_finite():
		var travel := (at-last_at).rotated(Vector3.UP,-yaw)
		travel.y = 0
		var dist := minf(.2,travel.length())
		var angle := minf(.12,absf(angle_difference(last_yaw,yaw)))
		gait += (dist+angle*1.25)*TAU/STRIDE
		if dist>.001:
			direction = travel.normalized()
		walking = move_toward(walking,clampf((dist+angle)/maxf(delta,.001),0,1),delta*7)
	last_at = at
	last_yaw = yaw

func pose(clock: float, draw: float, strike: float, quake: bool, stun: float, fall: float) -> void:
	var walk := walking*(1.0-fall)
	var roll := sin(gait)*.048*walk
	var rise := .004*sin(clock*1.8)+.012*absf(sin(gait))*walk
	var twist := 0.0
	var pitch := .31*stun+.58*fall
	if quake:
		rise += .112*draw-.064*strike
		pitch += -.23*draw+.18*strike
	else:
		twist = -.43*draw+.56*strike
		pitch += -.12*draw+.16*strike
	var offset := Vector3(0,rise-.114*stun-.259*fall,.082*strike)
	set_bone_pose_position(0,offset)
	set_bone_pose_rotation(0,Quaternion.from_euler(Vector3(pitch,twist,roll+.29*fall)))
	for i in ANGLES.size():
		var a := deg_to_rad(ANGLES[i])
		var radial := Vector3(sin(a),0,cos(a))
		var phase := gait+PI*(i%2)+a*.22
		var lift := maxf(0,sin(phase))
		var foot := -direction*cos(phase)*.079*walk
		foot.y = .054*lift*walk
		var yaw := 0.0
		if quake:
			foot.y += .074*draw
			foot += radial*(.045*strike-.021*draw)
		elif i==3:
			# The left front root arcs across the face at the hit beat.
			foot += Vector3(-.046*draw+.29*strike,.211*draw+.11*strike,.226*strike)
			yaw = -.30*draw+.28*strike
		elif i==4:
			foot.y += .043*draw
		foot += radial*(.046*stun+.07*fall)
		foot.y -= .05*fall
		set_bone_pose_position(i+1,foot)
		set_bone_pose_rotation(i+1,Quaternion(Vector3.UP,yaw))
