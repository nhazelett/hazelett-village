extends Node3D
## Derived footings share a transform and an owner set at each physical socket.
## Reclaiming a tile releases only its share. No physics or save records.
const Build = preload("res://world/build_rules.gd")
const TYPES := ["floor","foundation","wall","doorway","window","stairs"]
const COLORS := {"stone":"81786c","log":"725137","brace":"886443"}
var batches := {}
var members := {}
var owners := {}
var parts := {}
var material_override: Material
var dirty := {}

static func kind(gap: float) -> String:
	if gap <= .12:
		return ""
	if gap <= .6:
		return "skirt"
	return "pier" if gap<=2 else "stilt"

static func key(p: Vector3) -> String:
	return "%d,%d,%d"%[roundi(p.x*100),roundi(p.y*100),roundi(p.z*100)]

static func beam(a: Vector3,b: Vector3,width: float,height: float) -> Transform3D:
	var length := a.distance_to(b)
	var z := a.direction_to(b)
	var x := (Vector3.FORWARD if absf(z.y)>.96 else Vector3.UP).cross(z).normalized()
	return Transform3D(Basis(x*width,z.cross(x)*height,z*maxf(.01,length)),(a+b)*.5)

static func supported(r: Dictionary, world) -> bool:
	var p := Build.point(r)
	if r.piece=="stairs":
		p += Basis(Vector3.UP,r.yaw)*Vector3(0,0,-1.82)
	for id: String in world.nearby(p):
		var other: Dictionary = world.objects[id]
		var piece: String = other.get("piece","")
		if piece not in Build.WALLS+["floor","flat_roof","pillar","stairs"]:
			continue
		var delta := (p-Build.point(other)).rotated(Vector3.UP,-float(other.yaw))
		if r.piece!="floor" and piece=="floor" and absf(delta.y)<.06 and maxf(absf(delta.x),absf(delta.z))<=1.04:
			return true
		if r.piece=="floor" and absf(delta.y-Build.STORY)<.22 and maxf(absf(delta.x),absf(delta.z))<=1.05 and piece in Build.WALLS+["pillar"]:
			return true
		if piece in ["floor","flat_roof"] and absf(delta.y-(.18 if r.piece=="floor" else .15))<.04 and maxf(absf(delta.x),absf(delta.z))<.91:
			return true
	return false

static func post(result: Dictionary, top: Vector3, ground: float) -> void:
	var base := Vector3(top.x,ground+.14,top.z)
	result["stone/post/"+key(top)] = Transform3D(Basis.from_scale(Vector3(.43,.20,.43)),base-Vector3.UP*.09)
	result["log/post/"+key(top)] = beam(base-Vector3.UP*.05,top,.235,.235)

static func layout(r: Dictionary, world) -> Dictionary:
	var result := {}
	if r.get("piece") not in TYPES or int(r.get("level",0))!=0:
		return result
	var p := Build.point(r)
	var half := Vector2(1,1)
	var spin := Basis(Vector3.UP,r.yaw)
	if r.piece in ["floor","foundation"]:
		p.y -= .18
	elif r.piece=="stairs":
		p += spin*Vector3(0,0,-1.82)
		half = Vector2(.94,.18)
	else:
		half.y = .10
	var corners: Array[Vector3] = []
	for offset in [Vector3(-half.x,0,-half.y),Vector3(half.x,0,-half.y),Vector3(half.x,0,half.y),Vector3(-half.x,0,half.y)]:
		corners.append(p+spin*offset)
	var highest_gap := 0.0
	for i in 4:
		for q: Vector3 in [corners[i],corners[i].lerp(corners[(i+1)%4],.5)]:
			highest_gap = maxf(highest_gap,q.y-Build.Ground.height_at(q.x,q.z))
	var center_soil := Build.Ground.height_at(p.x,p.z)
	if maxf(highest_gap,p.y-center_soil)<=.12 or supported(r,world):
		return result
	if highest_gap<=.12 and p.y-center_soil>.12:
		var depth := p.y-center_soil+.05
		result["stone/center/"+key(p)] = Transform3D(Basis.from_scale(Vector3(.55,depth,.55)),p-Vector3.UP*depth*.5)
	for i in 4:
		var a := corners[i]
		var b := corners[(i+1)%4]
		var g := Build.Ground.height_at(a.x,a.z)
		var gap := a.y-g
		if gap>.6:
			post(result,a,g)
		if a.distance_to(b)<.41:
			continue
		if key(a)>key(b):
			var swap := a
			a = b
			b = swap
		var edge := key(a)+"/"+key(b)
		var middle := (a+b)*.5
		var edge_gap := middle.y-Build.Ground.height_at(middle.x,middle.z)
		var max_gap := maxf(edge_gap,maxf(a.y-Build.Ground.height_at(a.x,a.z),b.y-Build.Ground.height_at(b.x,b.z)))
		if edge_gap>.6 and a.y-Build.Ground.height_at(a.x,a.z)<=.6 and b.y-Build.Ground.height_at(b.x,b.z)<=.6:
			post(result,middle,middle.y-edge_gap)
		if max_gap>.6:
			result["log/rim/"+edge] = beam(a-Vector3.UP*.08,b-Vector3.UP*.08,.15,.16)
			if max_gap>2:
				var low_a := Vector3(a.x,Build.Ground.height_at(a.x,a.z)+.22,a.z)
				var low_b := Vector3(b.x,Build.Ground.height_at(b.x,b.z)+.22,b.z)
				result["brace/a/"+edge] = beam(low_a,b-Vector3.UP*.19,.11,.14)
				result["brace/b/"+edge] = beam(low_b,a-Vector3.UP*.19,.11,.14)
		elif max_gap>.12:
			var n := ceili(a.distance_to(b)/.7)
			for j in n:
				var l := a.lerp(b,float(j)/n)
				var h := a.lerp(b,float(j+1)/n)
				var mid := (l+h)*.5
				var bottom := minf(Build.Ground.height_at(l.x,l.z),Build.Ground.height_at(h.x,h.z))-.04
				var depth := mid.y-bottom
				if depth<=.02:
					continue
				var rows := maxi(1,ceili(depth/.26))
				for k in rows:
					var offset := Vector3.DOWN*(k+.5)*depth/rows
					result["stone/"+edge+"/%d/%d"%[j,k]] = beam(l+offset,h+offset,.23,depth/rows+.004)
	return result

func erase(id: String) -> void:
	for socket: String in parts.get(id,[]):
		owners[socket].erase(id)
		if owners[socket].is_empty():
			var material := socket.get_slice("/",0)
			members[material].erase(socket)
			owners.erase(socket)
			dirty[material] = true
	parts.erase(id)

# The floor socket points +Z outside. Two short timber knees on the inside
# keep the opening clear and remain readable after the preview goes away.
static func partition(record: Dictionary, world) -> bool:
	if record.get("piece") not in Build.WALLS or not world:
		return false
	var origin := Build.point(record)
	var normal := Build.direction(record.yaw)
	var front := false
	var back := false
	for id: String in world.nearby(origin):
		var tile: Dictionary = world.objects[id]
		if tile.get("piece") != "floor":
			continue
		var d := Build.point(tile)-origin
		front = front or d.distance_to(normal)<.06
		back = back or d.distance_to(-normal)<.06
		if front and back:
			return true
	return false

static func inner_braces(record: Dictionary, world = null) -> Dictionary:
	var result := {}
	if record.get("piece") not in Build.WALLS or partition(record,world):
		return result
	var frame := Transform3D(Build.basis_for(record), Build.point(record))
	for side: float in [-1.0, 1.0]:
		var a := frame * Vector3(side * .93, Build.STORY - .47, -.105)
		var b := frame * Vector3(side * .67, Build.STORY - .20, -.105)
		result["brace/inside/" + key(a)] = beam(a, b, .085, .085)
	return result

func update_piece(id: String,record: Dictionary,world) -> void:
	erase(id)
	var kit := layout(record,world)
	kit.merge(inner_braces(record,world))
	if kit.is_empty():
		return
	var tier: String = Build.catalog.pieces.get(record.piece,{}).get("material_tier","wood")
	parts[id] = []
	for fitting: String in kit:
		# Wood is the original kit. A future kit can override its support palette
		# without changing the socket geometry or the existing wood batching.
		var socket := fitting if tier=="wood" else tier+":"+fitting
		parts[id].append(socket)
		var material := socket.get_slice("/",0)
		if not owners.has(socket):
			if not members.has(material):
				members[material] = {}
			members[material][socket] = kit[fitting]
			owners[socket] = {}
			dirty[material] = true
		owners[socket][id] = true

func flush() -> void:
	for material: String in dirty:
		if not batches.has(material):
			var draw := MultiMeshInstance3D.new()
			draw.multimesh = MultiMesh.new()
			draw.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			var mesh := BoxMesh.new()
			mesh.size = Vector3.ONE
			var mat := StandardMaterial3D.new()
			var tier := material.get_slice(":",0) if ":" in material else "wood"
			var component := material.get_slice(":",1) if ":" in material else material
			var palette: Dictionary = Build.catalog.get("support_materials",{}).get(tier,COLORS)
			mat.albedo_color = Color(palette.get(component,COLORS[component]))
			mat.roughness = 1
			mesh.material = mat
			draw.multimesh.mesh = mesh
			draw.material_override = material_override
			add_child(draw)
			batches[material] = draw
		var multi: MultiMesh = batches[material].multimesh
		multi.instance_count = members[material].size()
		var i := 0
		for tf: Transform3D in members[material].values():
			multi.set_instance_transform(i,tf)
			i += 1
		batches[material].material_override = material_override
	dirty.clear()

func reset() -> void:
	for id: String in parts.keys():
		erase(id)
