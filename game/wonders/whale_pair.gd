extends Node3D
## Live and remembered whales share the same two meshes, path and score.
const Flight = preload("res://wonders/whale_flight.gd")
const Swim = preload("res://wonders/swim.gdshader")
const Calls = preload("res://wonders/whale_calls.gd")
const MOTHER := "res://art/meshy/creatures/sky_whale.glb"
const CALF := "res://art/meshy/creatures/sky_whale_calf.glb"

var mother := Node3D.new()
var calf := Node3D.new()
var calls := Calls.new()
var _skins: Array[ShaderMaterial] = []


func _ready() -> void:
	_swimmer(mother, MOTHER, Flight.LENGTH, false)
	_swimmer(calf, CALF, Flight.CALF_LENGTH, true)
	add_child(calls)


func _swimmer(anchor: Node3D, path: String, length_m: float, young: bool) -> void:
	anchor.name = "Calf" if young else "Mother"
	add_child(anchor)
	var instance := (load(path) as PackedScene).instantiate() as Node3D
	anchor.add_child(instance)
	var body := instance as MeshInstance3D
	if not body:
		body = instance.find_children("*", "MeshInstance3D", true, false)[0]
	var original := body.get_active_material(0) as BaseMaterial3D
	var material := ShaderMaterial.new()
	material.shader = Swim
	material.set_shader_parameter("skin", original.albedo_texture)
	material.set_shader_parameter("young", young)
	_skins.append(material)
	body.material_override = material
	body.extra_cull_margin = 0.85
	instance.scale = Vector3.ONE * length_m / body.get_aabb().size.z


func fly(seconds: float, audible: bool) -> void:
	visible = seconds >= 0.0 and seconds < Flight.DURATION
	if visible:
		mother.transform = Flight.pose(seconds, false)
		calf.transform = Flight.pose(seconds, true)
		for material: ShaderMaterial in _skins:
			material.set_shader_parameter("seconds", seconds)
	calls.update_flight(seconds, mother.global_position, calf.global_position, audible and visible)
