extends Node3D
## Disposable geometry. The terrain pins only apply during the preview mesh build.
const Ground = preload("res://world/ground.gd")
const Town = preload("res://world/evening/village_morning.gd")
const ZoneView = preload("res://world/zone_view.gd")
const Story = preload("res://world/evening/first_evening.gd")
const Registry = preload("res://world/world_registry.gd")
const Movement = preload("res://world/movement.gd")
const Platform = preload("res://studies/market/platform.gd")
const DECK := Platform.DECK
const RAMP_END := Platform.RAMP_END
const ROAD := Platform.ROAD
const COLORS := ["c76447","5b8992","e5b150","709275","996858","477979"]
const HOMES := [Vector2(28,84),Vector2(43,85),Vector2(56,82),Vector2(70,87),
	Vector2(30,101),Vector2(45,105),Vector2(58,100),Vector2(73,105),
	Vector2(27,123),Vector2(43,126),Vector2(56,123),Vector2(71,128)]
const SHOPS := [Vector2(-12,81),Vector2(12,81),Vector2(-13,94),Vector2(13,94),Vector2(-12,106),Vector2(12,106)]
const TOUR := [Vector2(1,5),Vector2(-3,12),Vector2(-8,24),Vector2(-9.5,37),Vector2(-9.5,48),Vector2(-4,59),Vector2(1,67),Vector2(-1,72),Vector2(0,77),Vector2(-4,81),
	Vector2(-2,81),Vector2(-2,94),Vector2(4,94),Vector2(-4,94),Vector2(-4,106),Vector2(4,106),
	Vector2(3,114),Vector2(0,116),Vector2(0,70),Vector2(-5,59),Vector2(-10.5,48),Vector2(-10.5,37),Vector2(-9,24),Vector2(-3,12),Vector2(0,5)]
const LANE := [Vector2(0,5),Vector2(0,114),Vector2(0,5)]
const GREEN := [Vector2(0,114),Vector2(22,114),Vector2(35,112),Vector2(51,114),Vector2(65,116)]
const CROOKED := [Vector2(0,74),Vector2(21,76),Vector2(24,92),Vector2(39,95),Vector2(54,90),Vector2(63,94),Vector2(79,95)]
# Study coordinates are relative to the fire. The ridge closes the north
# side of the stage. Leave the live valley and its saves in place.
static func lane_x(z: float) -> float:
	return Platform.exit_x(z)*(1.0-smoothstep(48,70,z))

static func lane() -> Array:
	var out := [Vector2(0,5),Vector2(-2,9)]
	for z in range(12,115,3):
		out.append(Vector2(lane_x(z),z))
	var back := out.duplicate()
	back.reverse()
	out.append_array(back.slice(1))
	return out

static func grade(x: float,z: float,base: float) -> float:
	if z< -14:
		return base+(10+2*sin(x*.15))*smoothstep(14,38,-z)*(1.0-smoothstep(40,70,-z))
	if z<32 or z>116:
		return base
	var side := 1.0-smoothstep(5,14,absf(x-lane_x(z)))
	var approach := lerpf(-.32,-.2,smoothstep(32,62,z))
	var stairs := clampf((z-80)/8.0,0,1)
	var cart := clampf((z-70)/18.0,0,1)
	var level := approach+3.4*lerpf(stairs,cart,smoothstep(0,2,x))
	return lerpf(base,level,side*smoothstep(32,38,z)*(1-smoothstep(96,116,z)))

func _terrain() -> void:
	# Ground builds its mesh and collision synchronously on entering the tree.
	var original := Ground.pins
	Ground.pins = original.duplicate()
	for x in range(-96,97,2):
		for z in range(-70,117,2):
			var y := Ground.vertex_height(x,z)
			var adjusted := grade(x,z,y)
			if adjusted!=y:
				Ground.pins[Ground.vertex_key(x,z)] = adjusted
	add_child(Ground.new())
	Ground.pins = original

var model := Story.new()
var world := Registry.new()
var survey := ZoneView.new()
var district: Node3D # Created only after the welcome.
var lamps: Array[Vector2] = []
var suppressions := 0
var lots: Array[Rect2] = []
var wagon := Node3D.new()
var wheels: Array[Node3D] = []
var mayor := Node3D.new()
var family: Array[Node3D] = []
var materials := {}
var hearth_light := OmniLight3D.new()
var sparks: Array[MeshInstance3D] = []
var halo := MeshInstance3D.new()
var fire_time := 0.0

func _fire() -> void:
	hearth_light.position = Vector3(0,DECK+2.4,0)
	hearth_light.light_color = Color("ff8639")
	hearth_light.omni_range = 21
	add_child(hearth_light)
	for i in 15:
		var flame := CylinderMesh.new()
		flame.radial_segments = 5
		flame.rings = 1
		flame.bottom_radius = .54 if i<5 else .41
		flame.top_radius = 0
		flame.height = 3.85-i*.17
		var tongue := MeshInstance3D.new()
		tongue.mesh = flame
		tongue.material_override = _material(["ff6c20","ff9d25","ffe689"][i%3],true)
		var offset := Vector2.RIGHT.rotated(i*2.4)*(.08+.056*i)
		tongue.position = Vector3(offset.x,DECK+.42+flame.height*.5,offset.y)
		tongue.rotation.z = -.27*offset.x
		add_child(tongue)
		sparks.append(tongue)
	# A softly fading ember glow also reads on the compatibility renderer.
	var plane := QuadMesh.new()
	plane.size = Vector2(16,16)
	var glow := StandardMaterial3D.new()
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var light_map := GradientTexture2D.new()
	light_map.width = 128
	light_map.height = 128
	light_map.fill = GradientTexture2D.FILL_RADIAL
	light_map.fill_from = Vector2(.5,.5)
	light_map.fill_to = Vector2(1,.5)
	light_map.gradient = Gradient.new()
	light_map.gradient.offsets = PackedFloat32Array([0.0,.26,.6,1.0])
	light_map.gradient.colors = PackedColorArray([Color("fff7adfb"),Color("ff842fa4"),Color("f750131c"),Color("ff5d1800")])
	glow.albedo_texture = light_map
	halo.mesh = plane
	halo.material_override = glow
	halo.position = Vector3(0,DECK+2,0)
	add_child(halo)
	dusk(false)

func dusk(night: bool) -> void:
	halo.visible = night
	hearth_light.light_energy = 12.0 if night else 1.0

func _process(delta: float) -> void:
	fire_time += delta
	for i in sparks.size():
		sparks[i].scale.y = 1+.11*sin(4.3*fire_time+2.7*i)+.07*sin(fire_time*7+i)
	halo.scale = Vector3.ONE*(1+.05*sin(3.7*fire_time))

static func walk_point(p: Vector2) -> Vector3:
	var at := Town.ground(p)
	at.y = grade(p.x,p.y,at.y)
	if absf(p.x)<=12 and p.y>=-12 and p.y<=12:
		at.y = DECK
	elif absf(p.x-lane_x(p.y))<=ROAD*.5 and p.y>12 and p.y<RAMP_END:
		at.y = maxf(at.y,lerpf(DECK,-.32,(p.y-12)/(RAMP_END-12)))
	return at

func _material(hex: String, glow := false) -> StandardMaterial3D:
	var key := hex+str(glow)
	if not materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(hex)
		mat.roughness = .87
		if glow:
			mat.emission_enabled = true
			mat.emission = Color(hex)
			mat.emission_energy_multiplier = 2.1
		materials[key] = mat
	return materials[key]

func _block(parent: Node3D, p: Vector3, size: Vector3, hex: String, glow := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(hex,glow)
	node.position = p
	parent.add_child(node)
	return node

func _solid(parent: Node3D,p: Vector3,size: Vector3,hex: String,layer := 4) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	_block(body,Vector3.ZERO,size,hex)
	body.position = p
	parent.add_child(body)
	return body

func _house(p: Vector2, facing: float, which: int, kind: String) -> void:
	var site := Node3D.new()
	var hall := kind=="Hall"
	var shop := kind=="Shop"
	var wide := 13.0 if hall else 8.0
	var depth := 9.0
	var h := 6.4 if hall else (4.25 if shop else 3.25)
	var size := Vector2(wide,depth) if not shop else Vector2(depth,wide)
	var area := Rect2(p-size*.5,size)
	if Town.occupied(area,model.data.town,world):
		return
	lots.append(area)
	site.name = kind+str(which)
	site.rotation.y = facing
	site.position = walk_point(p)
	district.add_child(site)
	# Local piers carry each stand-in across uneven ground, without grading.
	for corner: Vector2 in [area.position,area.end,Vector2(area.end.x,area.position.y),Vector2(area.position.x,area.end.y)]:
		site.position.y = maxf(site.position.y,walk_point(corner).y)
	_solid(site,Vector3(0,h*.5-2,0),Vector3(wide,h+4,depth),"806752")
	_block(site,Vector3(0,h*.5+.25,0),Vector3(wide+.1,h-.5,depth+.1),"e1b37a")
	for side in [-1,1]:
		var roof := _block(site,Vector3(side*wide*.25,h+wide*.12,0),Vector3(wide*.61,.39,depth+1),"67443c" if which%2 else "455964")
		roof.rotation.z = -side*.46
		for x in [wide*.44,wide*.16]:
			_block(site,Vector3(side*x,h*.5,4.61),Vector3(.22,h,.21),"614234")
		_block(site,Vector3(side*wide*.295,1.72,4.63),Vector3(1.38,1.32,.15),"ffa954",true)
		_block(site,Vector3(side*wide*.295,1.72,4.74),Vector3(.1,1.4,.1),"785539")
	_block(site,Vector3(0,1.28,4.62),Vector3(1.84,2.56,.22),COLORS[which%6])
	_block(site,Vector3(0,2.9,4.7),Vector3(wide+.27,.22,.32),"563827")
	if shop:
		for strip in 9:
			var awning := _block(site,Vector3((strip-4)*.8,3.14,5.34),Vector3(.805,.16,1.8),COLORS[which] if strip%2==0 else "ffdd9f")
			awning.rotation.x = .24
		_block(site,Vector3(0,.54,5.45),Vector3(5.8,1.08,.65),"996441")
	if hall:
		_block(site,Vector3(0,9,0),Vector3(3.8,5,3.8),"b87950")
		_block(site,Vector3(0,10,1.94),Vector3(1.5,1.5,.16),"ffd784",true)
		_block(site,Vector3(0,11.6,0),Vector3(4.5,.6,4.5),"46525b")

func _lamp(p: Vector2) -> void:
	lamps.append(p)
	var at := walk_point(p)
	_solid(district,at+Vector3.UP*1.46,Vector3(.18,2.92,.18),"644337")
	_block(district,at+Vector3.UP*2.76,Vector3(.48,.68,.48),"ffbd58",true)
	_block(district,at+Vector3.UP*3.15,Vector3(.68,.13,.68),"383544")
	var light := OmniLight3D.new()
	light.position = at+Vector3.UP*2.6
	light.light_color = Color("ff963d") if p.y<30 else Color("ffbd78")
	light.light_energy = 2.6
	light.omni_range = 8
	light.distance_fade_enabled = true
	light.distance_fade_begin = 24
	district.add_child(light)

func _people() -> void:
	for i in 9:
		var actor := mayor if i==8 else Node3D.new()
		if i!=8:
			family.append(actor)
		add_child(actor)
		actor.position = walk_point(Platform.gathering_spot(i) if i!=8 else TOUR[0])
		_block(actor,Vector3.UP*1.0,Vector3(.56,.89,.4),COLORS[i%6] if i<8 else "36485c")
		_block(actor,Vector3.UP*1.64,Vector3(.39,.41,.38),"d29a6d")
		_block(actor,Vector3.UP*1.88,Vector3(.6,.1,.53),"834a30")
		for leg in [-1,1]:
			_block(actor,Vector3(leg*.14,.29,0),Vector3(.2,.58,.26),"463934")

# Keep the valley's actual tree positions in view around the study. Reserve
# space for the temporary stage and streets in this scene only.
func _tree_line() -> void:
	var locations: Array[Vector3] = []
	for j in 4:
		for i in 27:
			locations.append(Vector3(i*4-52+sin(i+j),1.15+.34*cos(i*3+j),-22-j*5+sin(i*7)*2))
	for item: Dictionary in world.objects.values():
		if item.kind not in ["pine","boulder"]:
			continue
		var p := Vector2(item.pos[0],item.pos[2])
		if absf(p.x)<5 and p.y>5 and p.y<116:
			if absf(p.x-lane_x(p.y))<4.5 or (item.kind=="pine" and absf(p.x)<1.1):
				suppressions += 1
				continue
			if item.kind=="boulder":
				_block(self,walk_point(p)+Vector3.UP*.6,Vector3(2.1,1.9,1.8),"7b7872").rotation.y = .43
			else:
				locations.append(Vector3(p.x,float(item.scale),p.y))
			continue
		if item.kind!="pine" or absf(p.x-lane_x(p.y))<5.5 or p.length()>185 or p.length()<32 or (absf(p.x)<12 and p.y>0) or Rect2(-22,68,110,68).has_point(p):
			continue
		locations.append(Vector3(p.x,float(item.scale),p.y))
	for part in 3:
		var mesh := CylinderMesh.new()
		mesh.radial_segments = 7
		mesh.rings = 1
		mesh.height = [3.5,4.6,4.1][part]
		mesh.bottom_radius = [.25,1.94,1.55][part]
		mesh.top_radius = [.18,.12,.05][part]
		mesh.material = _material(["714638","315747","477455"][part])
		var view := MultiMeshInstance3D.new()
		var batch := MultiMesh.new()
		batch.mesh = mesh
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.instance_count = locations.size()
		for i in locations.size():
			var p := locations[i]
			var height := grade(p.x,p.z,Ground.height_at(p.x,p.z))+float([1.6,3.35,5.24][part])*p.y
			batch.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*p.y),Vector3(p.x,height,p.z)))
		view.multimesh = batch
		add_child(view)

func _cart() -> void:
	add_child(wagon)
	_block(wagon,Vector3.UP*.85,Vector3(1.58,.7,2.34),"915332")
	_block(wagon,Vector3.UP*1.61,Vector3(1.63,1.04,2.29),"f1cd92")
	for side in [-1,1]:
		for axle in [-1,1]:
			var hub := Node3D.new()
			wagon.add_child(hub)
			wheels.append(hub)
			hub.position = Vector3(.86*side,.46,axle*.8)
			for i in 8:
				var theta := i*TAU/8
				var rim := _block(hub,Vector3(0,cos(theta),sin(theta))*.42,Vector3(.13,.09,.36),"513829")
				rim.rotation.x = theta
				if i<4:
					_block(hub,Vector3.ZERO,Vector3(.085,.83,.065),"b98545").rotation.x = theta
	wagon.position = wagon_point(112)

static func wagon_point(z: float) -> Vector3:
	# Turn off the lane and park beside the family on the stage.
	# Keep to one side while passing the Mayor on his outward walk.
	return walk_point(Vector2(lane_x(z)+lerpf(-3.5,-.85,smoothstep(9,15,z))+3.85*smoothstep(56,69,z),z))

func drive(z: float) -> void:
	var at := wagon_point(z)
	var delta := at.distance_to(wagon.position)*signf(z-wagon.position.z)
	for wheel in wheels:
		wheel.rotate_x(delta/.465)
	wagon.position = at
	wagon.look_at(wagon_point(z-.8),Vector3.UP)

func _path(points: Array) -> void:
	for i in points.size()-1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i+1]
		var steps := ceili(a.distance_to(b))
		# Seat the edges as well as the centre in the existing cross slope.
		var side := (b-a).normalized().orthogonal()
		for j in steps:
			var point := a.lerp(b,(j+.5)/steps)
			if point.x<1.25 or (point.y<80 and point.x<4.5):
				continue
			for strip in 6:
				var offset := side*((strip-2.5)*.4)
				var start := walk_point(a.lerp(b,float(j)/steps)+offset)
				var end := walk_point(a.lerp(b,float(j+1)/steps)+offset)
				var fill := _block(district,(start+end)*.5-Vector3.UP*.14,Vector3(.41,.33,start.distance_to(end)+.03),"996f47" if strip%2 else "a87950")
				fill.look_at(end-Vector3.UP*.14)

func build() -> bool:
	if not world.load_layers() or not world.changes.is_empty() or not model.data.town.claims.is_empty():
		return false
	world.town = model.data.town
	_terrain()
	add_child(survey)
	survey.refresh(world.town,world)
	# A removable stage and an eight-metre ramp simulate the rise. The ground
	# underneath remains the same collision mesh, including on an old profile.
	add_child(Platform.new())
	_solid(self,Vector3(0,DECK+.24,0),Vector3(2.4,.48,2.4),"6a6056")
	_fire()
	_tree_line()
	_people()
	_cart()
	wagon.visible = false
	return true

func unveil() -> bool:
	if model.data.town.welcomed:
		return false
	model.data.flags.duet_at = 0.0
	if not Town.welcome(model,{},Town.DAY_SECONDS,false,world):
		return false
	survey.reveal(true)
	wagon.visible = true
	district = Node3D.new()
	add_child(district)
	var route := PackedVector2Array()
	for z in range(12,119,5):
		route.append(Vector2(lane_x(z),z))
	Ground.set_paths(route)
	# Continuous walking collision below five broad timber nosings.
	for i in 5:
		var z := 80.0+i*1.6
		var y := -.2+(i+1)*.68
		_block(district,Vector3(-2,y-1.65,z+.8),Vector3(4,3.30,1.6),"967353")
		_block(district,Vector3(-2,y-.08,z),Vector3(4.04,.16,.18),"573a29")
	for pier in 9:
		var deck_y := -.2+3.4*(pier+.5)/9
		_block(district,Vector3(3,deck_y-1.23,71+2*pier),Vector3(2.88,1.96,2),"725036")
	var ramp := _block(district,Vector3(3,1.46,79),Vector3(3,.14,18.33),"af8863")
	ramp.rotation.x = -atan(3.4/18.0)
	for i in SHOPS.size():
		_house(SHOPS[i],-signf(SHOPS[i].x)*PI/2,i,"Shop")
	_house(Vector2(0,124),PI,0,"Hall")
	_solid(district,walk_point(Vector2(7,71))+Vector3.UP*1.32,Vector3(2.1,2.64,.45),"714731")
	_block(district,walk_point(Vector2(7,71))+Vector3.UP*1.53,Vector3(1.6,1.28,.47),"f4db9d")
	for z: float in [15,24,31,37,43,49,55,61,67,74,82,89,97,103,112]:
		var side := 1.0 if lamps.size()%2 else -1.0
		if z==24 or z==15:
			side = -1.0
		if z>=67:
			side = -1.0 if z==74 or z==89 or z==103 else 1.0
		_lamp(Vector2(lane_x(z)+side*(6.25 if z>=31 and z<=67 else 5.25),z))
	_path(CROOKED)
	_path(GREEN)
	var well := Town.ground(Vector2(48,117))
	_solid(district,well+Vector3.UP*.46,Vector3(2,.92,2),"7b7971")
	_block(district,well+Vector3.UP*2.43,Vector3(2.7,.16,2.7),"704736")
	for side in [-1,1]:
		_block(district,well+Vector3(side*.95,1.49,0),Vector3(.12,1.98,.12),"805633")
	return true
