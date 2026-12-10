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

static func oval(parent: Node3D, p: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radial_segments = 12
	shape.rings = 5
	var item := mesh(parent,shape,p,color)
	item.scale = size
	return item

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

static func wheel(parent: Node3D, at: Vector3) -> Node3D:
	var hub := Node3D.new()
	parent.add_child(hub)
	hub.position = at
	var ring := TorusMesh.new()
	ring.inner_radius = .36
	ring.outer_radius = .46
	ring.rings = 12
	ring.ring_segments = 5
	mesh(hub,ring,Vector3.ZERO,"493a32").rotation.z = PI/2
	for i in 4:
		var v := Vector3(0,cos(i*PI/4),sin(i*PI/4))*.38
		beam(hub,-v,v,.055,"ad7951")
	cylinder(hub,Vector3.ZERO,.09,.09,.18,"855739").rotation.z = PI/2
	return hub

static func wagon(parent: Node3D) -> Node3D:
	var cart := Node3D.new()
	parent.add_child(cart)
	box(cart,Vector3(0,.65,0),Vector3(1.72,.20,3),"75492f")
	for side: float in [-1.0,1.0]:
		for i in 3:
			box(cart,Vector3(side*.86,.83+i*.17,0),Vector3(.08,.15,3),["976745","aa7951","806044"][i])
		for z: float in [-1.32,0.0,1.32]:
			box(cart,Vector3(side*.9,1.01,z),Vector3(.10,.71,.095),"594131")
		for z: float in [-1.0,1.0]:
			var w := wheel(cart,Vector3(side*.98,.46,z))
			w.add_to_group("evening_wheels")
		beam(cart,Vector3(side*.49,.56,1.33),Vector3(side*.43,.42,2.63),.10,"795338")
	box(cart,Vector3(0,1.02,1.02),Vector3(1.73,.13,.48),"bc8860")
	box(cart,Vector3(0,.90,-1.48),Vector3(1.76,.44,.10),"8f6341")
	oval(cart,Vector3(0,.98,-.48),Vector3(1.15,.58,1.58),"50604c")
	oval(cart,Vector3(0,1.16,-1.0),Vector3(.42,.40,.42),"cf9e79")
	oval(cart,Vector3(0,1.24,-1.06),Vector3(.46,.24,.46),"a19780")
	for i in 7:
		var x := (i-3)*.235
		var y := 1.59+.10*absf(x)
		var flag := cylinder(cart,Vector3(x,y-.12,-1.27),.006,.145,.24,["bd7755","e3bf7c","738b7c"][i%3],3)
		flag.rotation.y = PI/6
	beam(cart,Vector3(-.88,1.72,-1.27),Vector3(0,1.59,-1.27),.024,"503c29")
	beam(cart,Vector3(0,1.59,-1.27),Vector3(.88,1.72,-1.27),.024,"503c29")
	for x: float in [-.87,.87]:
		box(cart,Vector3(x,1.38,-1.27),Vector3(.055,.75,.055),"75513a")
	return cart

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

static func travel_skirt(parent: Node3D, seated: bool) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	# The seated skirt rests on bent knees, then hangs over the front of the bench.
	var shape := [[.99,.155,.14,0],[.62,.25,.21,0],[.24,.31,.26,.015]]
	if seated:
		shape = [[.55,.17,.14,0],[.49,.30,.33,.13],[.13,.25,.19,.35]]
	for row: Array in shape:
		var loop := []
		for i in 12:
			var angle := i*TAU/12
			var fold := 1.0 if i%2==0 else .92
			loop.append(Vector3(cos(angle)*float(row[1])*fold,row[0],sin(angle)*float(row[2])*fold+float(row[3])))
		rings.append(loop)
	for j in 2:
		for i in 12:
			var next := (i+1)%12
			for vertex: Vector3 in [rings[j][i],rings[j][next],rings[j+1][i],rings[j][next],rings[j+1][next],rings[j+1][i]]:
				surface.set_color(Color("#8b4d38") if i%2 else Color("#985740"))
				surface.add_vertex(vertex)
	surface.generate_normals()
	var cloth := StandardMaterial3D.new()
	cloth.vertex_color_use_as_albedo = true
	cloth.vertex_color_is_srgb = true
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh_view := MeshInstance3D.new()
	mesh_view.mesh = surface.commit()
	mesh_view.material_override = cloth
	parent.add_child(mesh_view)
	return mesh_view
