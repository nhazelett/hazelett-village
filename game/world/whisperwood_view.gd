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
	if DisplayServer.get_name()!="headless":
		_mist()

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

func _process(_delta: float) -> void:
	var player = NetTransport._bodies.get(NetTransport._local_peer)
	_update_music(is_instance_valid(player) and Areas.inside(player.global_position))

func _update_music(active: bool) -> void:
	if active==_inside:
		return
	_inside = active
	if not active:
		music.stop()
		return
	var cue: Dictionary = Areas.woods.music
	if ResourceLoader.exists(cue.stream,"AudioStream"):
		music.stream = load(cue.stream)
		music.play()
	else:
		SessionLog.sink.write_line("INFO","Music cue not shipped: "+str(cue.tag))

static func shade(target: Dictionary, at: Vector3, fog_begin: float) -> void:
	var weight := Areas.mood_at(at)
	target.fog_begin = lerpf(fog_begin,float(mood.fog_begin),weight)
	if weight <= 0.0:
		return
	target.under_canopy = true
	target.haze = (target.haze as Color).lerp(Color(mood.fog_color),weight)
	target.cloud = (target.cloud as Color).lerp(Color(mood.ambient),weight)
	target.glow *= 1.0 - 0.75*weight
	target.fog_end = lerpf(float(target.fog_end),float(mood.fog_end),weight)
	target.fog = (target.fog as Color).lerp(Color(mood.fog_color),weight*0.92)
	target.ambient = (target.ambient as Color).lerp(Color(mood.ambient),weight)
	target.light = (target.light as Color).lerp(Color(mood.sun),weight)
	target.energy *= lerpf(1.0,float(mood.sun_scale),weight)
	target.ambient_energy *= lerpf(1.0,float(mood.ambient_scale),weight)
