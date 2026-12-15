extends Node3D
## The permanent gate, ground mist, and local exploration cue share the area data.
const Areas = preload("res://world/world_areas.gd")
const Ground = preload("res://world/ground.gd")
const Nature = preload("res://world/nature_meshes.gd")
const Kit = preload("res://world/build_mesh.gd")
const Mist = preload("res://world/sky/whisperwood_mist.gdshader")
static var dressing: Dictionary = Areas.woods.gateway
static var mood: Dictionary = Areas.woods.mood
var music := AudioStreamPlayer.new()
var _inside := false
var _bag: Array[String] = []
var _last := ""
var _gap := 0.0
var _fade: Tween

func _ready() -> void:
	for index in dressing.stones.size():
		_standing_stone(dressing.stones[index],index)
	_sign()
	var lantern := Kit.body({"piece":"hanging_lantern","open":false,"pos":[0,0,0],"yaw":0,"scale":1})
	lantern.position = _ground(dressing.lantern)+Vector3.UP*float(dressing.lantern_height)
	lantern.rotation.y = float(dressing.sign_yaw)
	add_child(lantern)
	music.bus = &"Music"
	add_child(music)
	music.finished.connect(_rest)
	if DisplayServer.get_name()!="headless":
		_mist()
		_trail_lights()

static func _ground(p: Array) -> Vector3:
	return Vector3(p[0],Ground.height_at(p[0],p[1]),p[1])

func _standing_stone(row: Array, variant: int) -> void:
	var rock := Nature.rock(variant,true)
	var stone := StaticBody3D.new()
	stone.name = "StandingStone%d"%variant
	stone.collision_layer = 5
	stone.position = _ground(row)
	stone.rotation.z = row[3]
	var factor := float(row[2])/rock.get_aabb().size.y
	var size := Vector3(0.9,factor,0.83)
	var model := MeshInstance3D.new()
	model.mesh = rock
	model.scale = size
	stone.add_child(model)
	var solid := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var box := rock.get_aabb()
	shape.size = box.size*size*Vector3(0.78,1.0,0.78)
	solid.shape = shape
	solid.position = box.get_center()*size
	stone.add_child(solid)
	add_child(stone)

func _wood(parent: Node3D, size: Vector3, at: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(dressing.wood)
	mesh.material = material
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.position = at
	parent.add_child(view)

func _sign() -> void:
	var marker := Node3D.new()
	marker.position = _ground(dressing.sign)
	marker.rotation.y = dressing.sign_yaw
	add_child(marker)
	var height := float(dressing.sign_height)
	var size: Array = dressing.sign_size
	_wood(marker,Vector3(0.17,height+0.26,0.2),Vector3(-0.74,height*0.5,-0.1))
	_wood(marker,Vector3(0.17,height+0.26,0.2),Vector3(0.74,height*0.5,-0.1))
	_wood(marker,Vector3(size[0],size[1],size[2]),Vector3.UP*height)
	var words := Label3D.new()
	words.text = Areas.whisperwood.name
	words.font_size = 56
	words.outline_size = 3
	words.modulate = Color(dressing.text)
	words.pixel_size = 0.0065
	words.position = Vector3(0,height,float(size[2])*0.5+0.024)
	marker.add_child(words)

func _mist() -> void:
	var settings: Dictionary = mood.mist
	var rng := RandomNumberGenerator.new()
	rng.seed = int(settings.seed)
	var material := ShaderMaterial.new()
	material.shader = Mist
	material.set_shader_parameter("fog_color",Color(settings.color))
	material.set_shader_parameter("opacity",settings.opacity)
	material.set_shader_parameter("wind",settings.wind)
	var quad := QuadMesh.new()
	quad.size = Vector2(settings.width,settings.height)
	quad.material = material
	var gap := float(settings.spacing)
	var rows := int(Areas.bounds.size.x/gap)
	for i in rows:
		for j in rows:
			var p: Vector2 = Areas.bounds.position+Vector2(i+0.5,j+0.5)*gap
			p += Vector2(rng.randf_range(-0.25,0.25),rng.randf_range(-0.25,0.25))*gap
			var sheet := MeshInstance3D.new()
			sheet.mesh = quad
			sheet.position = _ground([p.x,p.y])+Vector3.UP*float(settings.lift)
			sheet.rotation.y = rng.randf_range(-PI,PI)
			sheet.visibility_range_end = settings.view_end
			sheet.visibility_range_end_margin = Areas.woods.forest.edge_blend
			sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(sheet)

func _process(delta: float) -> void:
	var player = NetTransport._bodies.get(NetTransport._local_peer)
	_update_music(is_instance_valid(player) and Areas.inside(player.global_position))
	if _inside and music.playing:
		var age := NetTransport.evening_time()-float(NetTransport.evening.data.town.get("glade_at",-100))
		music.volume_db = -18.0 * NetTransport.stag.quiet + 4.5*sin(PI*clampf(age/6.0,0,1))
	if _inside and _gap > 0.0:
		_gap -= delta
		if _gap <= 0.0:
			_play_next()

## The area plays a shuffled rotation: every track once before any repeats,
## never the same one twice in a row, with a short quiet rest between tracks.
static func rotation(cue: Dictionary) -> Array[String]:
	var list: Array[String] = []
	for path in cue.get("streams",[cue.get("stream","")]):
		if str(path) != "" and ResourceLoader.exists(str(path),"AudioStream"):
			list.append(str(path))
	return list

func next_track() -> String:
	if _bag.is_empty():
		_bag = rotation(Areas.woods.music)
		_bag.shuffle()
		if _bag.size() > 1 and _bag[0] == _last:
			_bag.append(_bag.pop_front())
	if _bag.is_empty():
		return ""
	_last = _bag.pop_front()
	return _last

func _play_next() -> void:
	_gap = 0.0
	# Headless copies (tests, servers) have no audio: never load or hold streams there.
	if DisplayServer.get_name() == "headless":
		return
	var path := next_track()
	if path == "":
		SessionLog.sink.write_line("INFO","Music cue not shipped: "+str(Areas.woods.music.tag))
		return
	if _fade:
		_fade.kill()
	music.volume_db = 0.0
	music.stream = load(path)
	music.play()

func _rest() -> void:
	if not _inside:
		return
	var span: Array = Areas.woods.music.get("gap",[6,16])
	_gap = randf_range(float(span[0]),float(span[1]))

func _update_music(active: bool) -> void:
	if active==_inside:
		return
	_inside = active
	_gap = 0.0
	if not active:
		if _fade:
			_fade.kill()
		_fade = create_tween()
		_fade.tween_property(music,"volume_db",-40.0,float(Areas.woods.music.get("fade_out",2.0)))
		_fade.tween_callback(music.stop)
		return
	_play_next()

static func shade(target: Dictionary, at: Vector3, fog_begin: float) -> void:
	var weight := Areas.mood_at(at)
	target.fog_begin = lerpf(fog_begin,float(mood.fog_begin),weight)
	if weight <= 0.0:
		return
	target.canopy = weight
	target.haze = (target.haze as Color).lerp(Color(mood.fog_color),weight)
	target.cloud = (target.cloud as Color).lerp(Color(mood.ambient),weight)
	target.glow *= 1.0 - 0.75*weight
	target.fog_end = lerpf(float(target.fog_end),float(mood.fog_end),weight)
	target.fog = (target.fog as Color).lerp(Color(mood.fog_color),weight*0.92)
	target.ambient = (target.ambient as Color).lerp(Color(mood.ambient),weight)
	target.light = (target.light as Color).lerp(Color(mood.sun),weight)
	target.energy *= lerpf(1.0,float(mood.sun_scale),weight)
	target.ambient_energy *= lerpf(1.0,float(mood.ambient_scale),weight)

const Props = preload("res://world/evening/evening_props.gd")

func _trail_lights() -> void:
	var points := Areas.trail()
	var trail := Curve2D.new()
	for i in range(points.find(Areas.threshold),points.size()):
		trail.add_point(points[i])
	var caps := []
	var stems := []
	for i in range(1,int(trail.get_baked_length()/5.5)):
		var distance := i*5.5
		var tangent := (trail.sample_baked(distance+1)-trail.sample_baked(distance)).normalized()
		var edge := trail.sample_baked(distance)+tangent.orthogonal()*1.51
		for j in 3:
			var p := edge+tangent*(j-1)*.32+tangent.orthogonal()*float(j%2)*.25
			var scale_factor: float = [.62,1,.46][j]
			var at := _ground([p.x,p.y])
			var basis := Basis.IDENTITY.scaled(Vector3.ONE*scale_factor)
			stems.append(Transform3D(basis,at+Vector3.UP*.16*scale_factor))
			caps.append(Transform3D(basis,at+Vector3.UP*.39*scale_factor))
	_scatter(stems,.055,.042,.42,"8a806a",false)
	_scatter(caps,.24,.058,.19,"65dfc0",true)
	_shrine(points[-1])

func _scatter(transforms: Array, low: float, high: float, height: float, color: String, glow: bool) -> void:
	var shape := CylinderMesh.new()
	shape.bottom_radius = low
	shape.top_radius = high
	shape.height = height
	shape.radial_segments = 8
	shape.rings = 0
	shape.material = Props.material(color,glow)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = shape
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i,transforms[i])
	var patch := MultiMeshInstance3D.new()
	patch.multimesh = batch
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch)

func _shrine(flat: Vector2) -> void:
	var shrine := Node3D.new()
	shrine.position = _ground([flat.x,flat.y])
	shrine.rotation.y = -.85
	add_child(shrine)
	for i in 3:
		Props.cylinder(shrine,Vector3.UP*(.14*i),2.15-i*.32,2.06-i*.32,.23,"545e55",9)
	for side in [-1,1]:
		var x := 1.32*float(side)
		Props.cylinder(shrine,Vector3(x,1.85,0),.29,.2,3.3,"564336",8)
		for y in [.5,.72,2.85,3.3]:
			Props.cylinder(shrine,Vector3(x,y,0),.335,.33,.15,"99704a",8)
		Props.beam(shrine,Vector3(x,2.37,0),Vector3(x*.35,3.21,0),.15,"906741")
		for i in 4:
			var a := Vector3(i*.53*side,3.95-i*.17,0)
			var b := a+Vector3(.57*side,-.17,0)
			Props.beam(shrine,a,b,.34,"4e5d51")
			Props.beam(shrine,a+Vector3.UP*.16,b+Vector3.UP*.16,.21,"738653")
	Props.box(shrine,Vector3.UP*3.14,Vector3(3.9,.27,.34),"714c30")
	for i in range(-2,3):
		var x := i*.39
		var y := 1.88+.27*absi(i)
		Props.beam(shrine,Vector3(x,3.1,.18),Vector3(x,y,.18),.027,"b2894b")
		var lamp := Props.cylinder(shrine,Vector3(x,y,.18),.16,.12,.39,"ffd779",7)
		lamp.material_override = Props.material("ffc360",true)
		for h in [-.22,.22]:
			Props.cylinder(lamp,Vector3.UP*h,.2,.17,.067,"634123",7)
	var glow := OmniLight3D.new()
	shrine.add_child(glow)
	glow.position = Vector3(0,2,.62)
	glow.light_color = Color("ffb568")
	glow.light_energy = 5
	glow.omni_range = 7
