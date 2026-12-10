extends Node3D

const Sounds = preload("res://world/camp_sounds.gd")
const Kit = preload("res://world/build_mesh.gd")
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Decor = preload("res://world/hearth_decor.gd")
const HEARTH_ID := "hearth-01"
const PITS_PATH := "res://world/data/hearth_pits.json"
var flames: Array[Node3D] = []
var flame_heights: Array[float] = []
var sparks: Array[Node3D] = []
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
	for i in 5:
		var angle := i * 2.39996
		var flame := _piece(Kit.mesh("flame"), Vector3(cos(angle)*0.27,0.45,sin(angle)*0.27))
		flame.rotation.y = angle
		flames.append(flame)
		flame_heights.append(0.49 + 0.24 * absf(cos(i * 5.0)))
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.035, 0.065, 0.035)
	spark_mesh.material = _material(Color("#ffb852"), true)
	for i in 15:
		sparks.append(_piece(spark_mesh, Vector3.ZERO))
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


func _material(tint: Color, luminous := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 1.0
	if luminous:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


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
	for i in flames.size():
		var stretch := fire_strength * flame_heights[i] * (1.0 + pulse + 0.17 * sin(elapsed * 7.1 + i * 2.0)) * (1.0 + _flare)
		flames[i].scale.y = stretch
		flames[i].position.y = 0.24 + stretch * 0.5
		flames[i].rotation.z = 0.17 * sin(elapsed * 4.1 + i * 1.8)
	for i in sparks.size():
		var t := fmod(elapsed * (0.32 + 0.06 * (i % 4)) + i * 0.618, 1.0)
		sparks[i].position = Vector3(0.27 * sin(i + t * 4) + 0.35 * t * t, 0.65 + 1.9 * t, 0.29 * cos(i * 2 + t * 6))
		sparks[i].scale = Vector3.ONE * (1.0 - t) * fire_strength
