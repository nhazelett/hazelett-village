extends RefCounted
## Temporary studio sockets. The imported mesh, skin, rest pose and clips stay intact.

var _rig: Skeleton3D
var _head := -1
var _hand := -1
var _sockets: Array[BoneAttachment3D] = []
var _crown := Vector3(.124,.155,.142)
var _center_z := -.012


func configure(skeleton: Skeleton3D, actor: Node3D) -> void:
	clear()
	_rig = skeleton
	_head = _bone(["Head","head"])
	_hand = _bone(["hand_r","RightHand"])
	_crown = Vector3(.124,.155,.142)
	_center_z = -.012
	if _head < 0 or not is_instance_valid(actor):
		return
	# The external GLBs have sculpted hair and different head depths. Sample
	# the upper 85 mm in head-local bind coordinates, before any actor scale.
	var inv := _rig.get_bone_global_rest(_head).affine_inverse()
	for part: MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
		if not part.skin or not part.mesh or part.mesh.get_surface_count()==0:
			continue
		var pts: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var high := -INF
		for p in pts:
			high = maxf(high,(inv*p).y)
		if high < .13 or high > .32:
			continue
		var width := 0.
		var near := INF
		var far := -INF
		for p in pts:
			var q := inv*p
			if q.y < high-.085:
				continue
			width = maxf(width,absf(q.x))
			near = minf(near,q.z)
			far = maxf(far,q.z)
		_center_z = clampf((near+far)*.5,-.05,.04)
		_crown = Vector3(clampf(width+.014,.109,.14), high-.084,clampf((far-near)*.5+.018,.123,.155))
		break


func _bone(names: Array) -> int:
	if is_instance_valid(_rig):
		for key: String in names:
			var idx := _rig.find_bone(key)
			if idx>=0:
				return idx
	return -1


func options() -> Array[String]:
	var labels: Array[String] = ["None"]
	if _head>=0:
		labels.append("Field hat")
	if _hand>=0:
		labels.append("Lantern")
	if _head>=0 and _hand>=0:
		labels.append("Both")
	return labels


func clear() -> void:
	for socket in _sockets:
		if is_instance_valid(socket):
			socket.free()
	_sockets.clear()


func select(label: String) -> void:
	clear()
	if not is_instance_valid(_rig):
		return
	if _head>=0 and label in ["Field hat","Both"]:
		_hat(_socket(_head,"StudioHat"))
	if _hand>=0 and label in ["Lantern","Both"]:
		_lantern(_socket(_hand,"StudioLantern"))


func _socket(index: int, title: String) -> BoneAttachment3D:
	var socket := BoneAttachment3D.new()
	socket.name = title
	socket.bone_name = _rig.get_bone_name(index)
	_rig.add_child(socket)
	socket.bone_idx = index
	socket.transform = _rig.get_bone_global_pose(index)
	_sockets.append(socket)
	return socket


static func _finish(color: String, metal := .0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = .84-.46*metal
	mat.metallic = metal
	return mat


static func _turned(parent: Node3D, at: Vector3, top: float, bottom: float, height: float,
		paint: StandardMaterial3D, sides := 12) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.radial_segments = sides
	shape.rings = 1
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.material = paint
	var item := MeshInstance3D.new()
	item.mesh = shape
	item.position = at
	parent.add_child(item)
	return item


static func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, paint: StandardMaterial3D) -> void:
	var part := _turned(parent,(a+b)*.5,radius,radius,a.distance_to(b),paint,8)
	part.quaternion = Quaternion(Vector3.UP,a.direction_to(b))


func _hat(socket: BoneAttachment3D) -> void:
	var body := Node3D.new()
	socket.add_child(body)
	body.position = Vector3(0,_crown.y+.012,_center_z)
	body.rotation.x = -.064
	body.scale = Vector3(_crown.x/.12,1,_crown.z/.125)
	var fiber := _finish("dca65a")
	var edge := _finish("a86536")
	var ribbon := _finish("23625b")
	var pin := _finish("efb955",.48)
	_turned(body,Vector3(0,-.006,0),.176,.20,.016,edge,28)
	_turned(body,Vector3.ZERO,.136,.201,.022,fiber,28)
	_turned(body,Vector3(0,.055,0),.111,.126,.105,fiber,24)
	_turned(body,Vector3(0,.116,0),.089,.111,.018,fiber,24)
	_turned(body,Vector3(0,.029,0),.123,.127,.032,ribbon,24)
	_turned(body,Vector3(0,.046,0),.123,.124,.004,pin,24)
	var clasp := _turned(body,Vector3(-.072,.028,.101),.012,.012,.007,pin,6)
	clasp.quaternion = Quaternion(Vector3.UP,clasp.position.normalized())


# The pivot is carried by the moving palm. Compensate wrist rotation to
# keep the lamp vertical even when scrubbing single frames backwards.
class Hanger extends Node3D:
	func level() -> void:
		var socket := get_parent() as BoneAttachment3D
		basis = socket.basis.orthonormalized().inverse()


func _lantern(socket: BoneAttachment3D) -> void:
	var grip := Hanger.new()
	socket.add_child(grip)
	grip.position = Vector3(-.032,.105,.012)
	_rig.skeleton_updated.connect(grip.level)
	grip.level()
	var brass := _finish("d59446",.63)
	var iron := _finish("423832",.43)
	var glass := _finish("ffb143")
	glass.emission_enabled = true
	glass.emission = Color("ffad42")
	glass.emission_energy_multiplier = 1.8
	# Offset the shade outward to clear the thigh on wide walking strides.
	var lamp := Node3D.new()
	grip.add_child(lamp)
	lamp.position.x = -.076
	_rod(grip,Vector3(0,0,-.067),Vector3(0,0,.067),.009,iron)
	for side in [-1.,1.]:
		_rod(grip,Vector3(0,0,side*.067),lamp.position+Vector3(0,-.105,side*.047),.005,brass)
	_turned(lamp,Vector3(0,-.110,0),.031,.071,.037,iron,8)
	_turned(lamp,Vector3(0,-.131,0),.073,.073,.009,brass,8)
	_turned(lamp,Vector3(0,-.190,0),.05,.057,.111,glass,8)
	for i in 4:
		var off := Vector3.RIGHT.rotated(Vector3.UP,(i+.5)*TAU/4.)
		_rod(lamp,off*.054+Vector3.DOWN*.13,off*.06+Vector3.DOWN*.249,.005,iron)
	_turned(lamp,Vector3(0,-.249,0),.065,.065,.011,brass,8)
	_turned(lamp,Vector3(0,-.262,0),.063,.055,.016,iron,8)
