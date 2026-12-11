extends Node3D

const Sounds = preload("res://world/camp_sounds.gd")
const Kit = preload("res://world/build_mesh.gd")
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Decor = preload("res://world/hearth_decor.gd")
const HEARTH_ID := "hearth-01"
const PITS_PATH := "res://world/data/hearth_pits.json"
const FLAME_SHADER = preload("res://world/fire/flame.gdshader")
const COALS_SHADER = preload("res://world/fire/coals.gdshader")
## A23: soft shader flame sheets (see docs/milestones/A23-real-fire.md):
## [offset x, offset z, width, height, seed]. Big tongues in the middle,
## smaller ones round the edge; each turns to face the camera.
const FLAME_SHEETS := [
	[0.0, 0.0, 0.95, 1.5, 0.0], [0.14, -0.1, 0.78, 1.2, 1.3], [-0.15, 0.08, 0.75, 1.25, 2.7],
	[0.26, 0.16, 0.55, 0.85, 3.9], [-0.24, -0.18, 0.55, 0.9, 5.2], [0.05, 0.27, 0.5, 0.75, 6.6],
	[-0.08, -0.28, 0.52, 0.8, 7.4]]
var flames: Array[MeshInstance3D] = []
var _coals: MeshInstance3D
var _haze: MeshInstance3D
var elapsed := 0.0
var fire_strength := 1.0
## Only the village Hearth (hearth-01) grows; any other campfire keeps the
## plain stone ring. -1 = not shown yet.
var hearth_level := -1
var pit_id := ""
var _pit: Node3D
var _decor: Node3D
var _fire := Node3D.new()
var _flare := 0.0
var _poll := 0.0
@onready var light: OmniLight3D = $Firelight
@onready var crackle: AudioStreamPlayer3D = $Crackle


func _ready() -> void:
	_fire.name = "Fire"
	add_child(_fire)
	if is_hearth():
		add_to_group("hearth_fire")
		set_hearth_level(_saved_level())
	else:
		_piece(Kit.mesh("campfire"), Vector3.ZERO, self)
	_flames()
	_embers()
	if DisplayServer.get_name() != "headless":
		crackle.stream = Sounds.crackle()
		visibility_changed.connect(_audibility)
		_audibility()


func _piece(mesh: Mesh, at: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.position = at
	(parent if parent else _fire).add_child(item)
	return item


func is_hearth() -> bool:
	return name == HEARTH_ID


## The Hearth pit stage for a level: the last stage whose from_level is reached.
static func pit_for(level: int) -> Dictionary:
	var best := {}
	for stage: Dictionary in pit_stages():
		if level >= int(stage.from_level) and (best.is_empty() or int(stage.from_level) >= int(best.from_level)):
			best = stage
	return best


static func pit_stages() -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PITS_PATH))
	return data.stages if data is Dictionary and data.get("stages") is Array else []


func _saved_level() -> int:
	var net := get_node_or_null("/root/NetTransport")
	var registry: Variant = net.get("registry") if net else null
	var town: Variant = registry.get("town") if registry is Object else null
	if town is Dictionary and town.get("hearth") is Dictionary:
		return maxi(1, int(town.hearth.get("level", 1)))
	return 1


## Show the pit for this Hearth level. A change after the first one flares
## the fire so the upgrade reads as a moment.
func set_hearth_level(level: int) -> void:
	if not is_hearth() or level == hearth_level:
		return
	var first := hearth_level < 0
	hearth_level = level
	if not _decor:
		_decor = Decor.new()
		_decor.name = "Decor"
		add_child(_decor)
	_decor.show_level(level)
	var stage := pit_for(level)
	if stage.is_empty() or stage.id == pit_id:
		return
	pit_id = stage.id
	if _pit:
		_pit.queue_free()
	_pit = Meshy.fit_width(load(stage.model), float(stage.width))
	_pit.name = "Pit"
	add_child(_pit)
	_fire.position.y = float(stage.fire_y)
	_fire.scale = Vector3.ONE * float(stage.fire_scale)
	var light := get_node_or_null("Firelight") as OmniLight3D
	if light:
		light.position.y = 1.0 + float(stage.fire_y)
		light.omni_range = 12.0 * sqrt(float(stage.fire_scale))
	var collider := get_node_or_null("Logs/Collider") as CollisionShape3D
	if collider and collider.shape is CylinderShape3D:
		var shape := collider.shape.duplicate() as CylinderShape3D
		shape.radius = float(stage.collider)
		collider.shape = shape
	if not first:
		_flare = 1.0


func _flames() -> void:
	for sheet: Array in FLAME_SHEETS:
		var quad := QuadMesh.new()
		quad.size = Vector2(sheet[2], sheet[3])
		var mat := ShaderMaterial.new()
		mat.shader = FLAME_SHADER
		mat.set_shader_parameter("seed", sheet[4])
		mat.set_shader_parameter("speed", .9 + fmod(float(sheet[4]) * .37, .3))
		var flame := _piece(quad, Vector3(sheet[0], .1 + float(sheet[3]) * .5, sheet[1]))
		flame.name = "Flame%d" % flames.size()
		flame.material_override = mat
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Wide bounds: the sheet turns to the camera in the shader.
		flame.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
		flames.append(flame)
	var disc := QuadMesh.new()
	disc.size = Vector2(1.0, 1.0)
	disc.orientation = PlaneMesh.FACE_Y
	_coals = _piece(disc, Vector3(0, .14, 0))
	_coals.name = "Coals"
	var glow := ShaderMaterial.new()
	glow.shader = COALS_SHADER
	_coals.material_override = glow
	_coals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A soft orange haze around the flames, like light in smoky air.
	var haze := QuadMesh.new()
	haze.size = Vector2(2.4, 2.4)
	var hm := StandardMaterial3D.new()
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	hm.albedo_color = Color(1, .45, .12, .3)
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(.5, .5)
	soft.fill_to = Vector2(1, .5)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0, .4, 1])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, .35), Color(1, 1, 1, 0)])
	soft.gradient = ramp
	hm.albedo_texture = soft
	_haze = _piece(haze, Vector3(0, .75, 0))
	_haze.name = "Haze"
	_haze.material_override = hm
	_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke()


func _smoke() -> void:
	# A23: a thin column of smoke, lit by the fire from below.
	var smoke := CPUParticles3D.new()
	smoke.name = "Smoke"
	var puff := QuadMesh.new()
	puff.size = Vector2(.7, .7)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(.5, .5)
	soft.fill_to = Vector2(1, .5)
	soft.width = 64
	soft.height = 64
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0, .5, 1])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, .45), Color(1, 1, 1, 0)])
	soft.gradient = ramp
	mat.albedo_texture = soft
	puff.material = mat
	smoke.mesh = puff
	smoke.amount = 18
	smoke.lifetime = 5.0
	smoke.preprocess = 5.0
	smoke.local_coords = false
	smoke.position.y = 1.2
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = .15
	smoke.direction = Vector3.UP
	smoke.spread = 10
	smoke.gravity = Vector3(.18, .25, .06)
	smoke.initial_velocity_min = .5
	smoke.initial_velocity_max = .8
	smoke.angle_min = 0
	smoke.angle_max = 360
	smoke.angular_velocity_min = -20
	smoke.angular_velocity_max = 20
	var grow := Curve.new()
	grow.add_point(Vector2(0, .5))
	grow.add_point(Vector2(1, 2.6))
	smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0, .15, .6, 1])
	fade.colors = PackedColorArray([Color(.35, .33, .31, 0), Color(.35, .33, .31, .2), Color(.45, .44, .43, .1), Color(.5, .5, .5, 0)])
	smoke.color_ramp = fade
	_fire.add_child(smoke)


func _embers() -> void:
	# A9: glowing embers that drift up out of the fire and wink out.
	var embers := CPUParticles3D.new()
	embers.name = "Embers"
	embers.mesh = preload("res://world/sky/ambient_life.gd").dot_mesh(.045,
		preload("res://world/sky/ambient_life.gd").glow_material(Color(1,1,1)))
	embers.amount = 36
	embers.lifetime = 2.8
	embers.preprocess = 3.0
	embers.local_coords = false
	embers.position.y = .55
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = .28
	embers.direction = Vector3.UP
	embers.spread = 18
	embers.gravity = Vector3(.12,.35,.05)
	embers.initial_velocity_min = .7
	embers.initial_velocity_max = 1.5
	embers.damping_min = .3
	embers.damping_max = .6
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0,.25,.7,1])
	fade.colors = PackedColorArray([Color("#fff0b0"),Color("#ffb347"),Color("#ff5a1f",.7),Color("#ff3000",0)])
	embers.color_ramp = fade
	var size := Curve.new()
	size.add_point(Vector2(0,1))
	size.add_point(Vector2(1,.3))
	embers.scale_amount_curve = size
	_fire.add_child(embers)


func _audibility() -> void:
	if is_visible_in_tree():
		crackle.play()
	else:
		crackle.stop()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	elapsed += delta
	if is_hearth():
		_poll -= delta
		if _poll <= 0:
			_poll = 1.0
			if not get_tree().get_nodes_in_group("hearth_director").size():
				set_hearth_level(_saved_level())
	_flare = maxf(0, _flare - delta * .6)
	var embers := get_node_or_null("Fire/Embers") as CPUParticles3D
	if embers:
		embers.emitting = fire_strength > .25
	var pulse := sin(elapsed * 6.1) * 0.13 + sin(elapsed * 13.7) * 0.055
	light.light_energy = (5.1 + pulse * 4.0) * fire_strength * (1.0 + _flare * 1.6)
	var burn := fire_strength * (1.0 + _flare * .8) * (1.0 + pulse * .5)
	for i in flames.size():
		var sheet: Array = FLAME_SHEETS[i]
		var tall := burn * (1.0 + _flare * .5)
		flames[i].scale = Vector3(1, tall, 1)
		flames[i].position.y = .1 + float(sheet[3]) * tall * .5
		(flames[i].material_override as ShaderMaterial).set_shader_parameter("strength", clampf(fire_strength * 1.1 + _flare, 0, 2.5))
	if _haze:
		(_haze.material_override as StandardMaterial3D).albedo_color.a = clampf(.3 * burn, 0, .6)
	if _coals:
		(_coals.material_override as ShaderMaterial).set_shader_parameter("strength", clampf(.35 + fire_strength * .65, 0, 1.6))
