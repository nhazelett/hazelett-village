extends RefCounted
static var materials := {}

static func material(color: String, glow := false) -> StandardMaterial3D:
	var key := color + str(glow)
	if not materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = .9
		if glow:
			mat.emission_enabled = true
			mat.emission = Color(color)
			mat.emission_energy_multiplier = 1.8
		materials[key] = mat
	return materials[key]

static func mesh(parent: Node3D, shape: Mesh, p: Vector3, color: String, glow := false) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = shape
	item.material_override = material(color,glow)
	item.position = p
	parent.add_child(item)
	return item

static func box(parent: Node3D, p: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return mesh(parent,shape,p,color)

static func cylinder(parent: Node3D, p: Vector3, bottom: float, top: float, height: float, color: String, sides := 10) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = sides
	shape.rings = 0
	return mesh(parent,shape,p,color)

static func beam(parent: Node3D, a: Vector3, b: Vector3, width: float, color: String) -> MeshInstance3D:
	var item := box(parent,(a+b)/2,Vector3(width,(b-a).length(),width),color)
	item.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	return item

static func kit(parent: Node3D, id: String, at: Vector3) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = preload("res://world/build_mesh.gd").mesh(id)
	item.position = at
	parent.add_child(item)
	return item

static func box_collider(body: PhysicsBody3D, center: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = center
	body.add_child(collider)

static func snore() -> AudioStreamWAV:
	var rate := 16000
	var pcm := PackedByteArray()
	pcm.resize(rate * 4 * 2)
	for i in rate*2:
		var t := float(i)/rate
		var envelope := pow(maxf(0,sin(PI*t/1.7)),2) if t < 1.7 else 0.0
		var breath := sin(TAU*(65*t+5*t*t))*(.44+.22*sin(TAU*21*t))
		pcm.encode_s16(i*2,int(11000*breath*envelope))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = rate*4
	return stream
