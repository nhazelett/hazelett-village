extends Node3D

const Gear = preload("res://world/gear.gd")
const Ground = preload("res://world/ground.gd")
var prompt := Label3D.new()
var solid := StaticBody3D.new()
var barrier: StaticBody3D

func set_available(open: bool) -> void:
	position = Gear.rack(NetTransport.evening.data.town)
	position.y = Ground.height_at(position.x,position.z)
	visible = open
	solid.collision_layer = 1 if open else 0
	var closed := NetTransport.Opening.trail_locked(NetTransport.evening.data.town)
	if closed and not barrier:
		barrier = NetTransport.Opening.barrier(get_parent())
	if barrier:
		barrier.visible = closed
		barrier.collision_layer = 9 if closed else 0

func _sync(_lines: Array, _arrival: bool) -> void:
	set_available(not NetTransport.Opening.locked(NetTransport.evening.data.town))


func _ready() -> void:
	position = Gear.RACK
	position.y = Ground.height_at(position.x, position.z)
	rotation.y = -PI * 0.5 # face back toward town
	# Meshy weapon rack (task 01a26b4d-8b4f-715d-968b-0f9f541fa8eb), about 1.9 m wide.
	add_child(preload("res://art/meshy/meshy_model.gd").fit_width(preload("res://art/meshy/decor/weapon_rack.glb"), 1.9))
	NetTransport.evening_changed.connect(_sync)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 2.0, 1.0)
	shape.shape = box
	shape.position.y = 1.0
	solid.add_child(shape)
	add_child(solid)
	prompt.position.y = 2.76
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.font_size = 39
	prompt.visibility_range_end = 10
	add_child(prompt)


func _process(_delta: float) -> void:
	var body = get_tree().get_first_node_in_group("local_player")
	prompt.visible = body != null and body.controls_enabled
	prompt.text = "E   ·   Weapon rack" if body and Gear.near_rack(body.position,NetTransport.evening.data.town) else "Weapon rack"
	if body and Gear.near_rack(body.position,NetTransport.evening.data.town):
		var name_on_blade: String = NetTransport.evening.data.town.get("blades",{}).get(body.stable_id,"")
		if name_on_blade!="":
			prompt.text += "\nIron sword  ·  "+name_on_blade


