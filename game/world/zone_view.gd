extends Node3D
## A visual overlay. No edits to terrain, collision, placed objects or saves.
const Town = preload("res://world/evening/village_morning.gd")
const Zones = Town.Zones
var showing := false
var candidate := ""
var available := false
var _signature := ""
var _proposal := ""
var _revealed := false
var _flags: Node3D
var _material := Town.Ground.meadow()

func _ready() -> void:
	_material.set_shader_parameter("unveiled",false)
	_material.set_shader_parameter("home_rect",Vector4.ZERO)
	_material.set_shader_parameter("surveying",false)

func _piece(parent: Node3D, at: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mesh.material = mat
	item.mesh = mesh
	item.position = at
	parent.add_child(item)
	return item

func refresh(town: Dictionary, world) -> void:
	var yards: Dictionary = town.get("legacy_yards",{})
	var stamp := JSON.stringify([town.claims,yards,world.changes.size()])
	if _signature == stamp:
		return
	_signature = stamp
	_proposal = ""
	# New deeds cannot overlap the reserve, so they never invalidate the mask.
	var cutouts := {}
	for owner: String in town.claims:
		if Zones.overlaps(Town.rect(town.claims[owner].rect)):
			cutouts[owner] = town.claims[owner]
	var imprint := JSON.stringify([cutouts,yards])
	if get_meta("deeds","")!=imprint:
		Zones.paint(_material,cutouts,yards)
		set_meta("deeds",imprint)
	for old in get_children():
		remove_child(old)
		old.queue_free()
	_flags = Node3D.new()
	add_child(_flags)
	_flags.visible = _revealed
	var radius := float(Zones.plan.hearth_radius)
	var lane := float(Zones.plan.lane_half_width)
	for i in 24:
		var p := Vector2.RIGHT.rotated(TAU*i/24.0)*radius
		if p.y>0 and absf(p.x)<lane:
			continue
		if not Town.occupied(Rect2(p-Vector2.ONE*.5,Vector2.ONE),town,world):
			var stone := _piece(self,Town.ground(p)+Vector3.UP*.18,Vector3(.55,.54,.38),"998970")
			stone.rotation.y = -p.angle()
	for side in [-1,1]:
		var previous := Vector3.INF
		for i in 9:
			var p := Vector2(side*lane,lerpf(radius,Zones.market_edge(lane),i/8.0))
			if Town.occupied(Rect2(p-Vector2.ONE*.5,Vector2.ONE),town,world):
				previous = Vector3.INF
				continue
			var top := Town.ground(p)+Vector3.UP*1.6
			_piece(_flags,top-Vector3.UP*.8,Vector3(.095,1.7,.095),"936343")
			if previous.is_finite():
				var size := Vector3(.026,.026,top.distance_to(previous))
				var rope := _piece(_flags,top.lerp(previous,.5),size,"dbc18b")
				rope.rotation.x = -asin((top.y-previous.y)/size.z)
				for j in 5:
					var flag := top.lerp(previous,(j+.5)/5.0)-Vector3.UP*.14
					_piece(_flags,flag,Vector3(.025,.29,.25),["ce6651","e4b458","648b80"][(i+j)%3])
			previous = top

func reveal(value: bool) -> void:
	if value == _revealed:
		return
	_revealed = value
	_flags.visible = value
	_material.set_shader_parameter("unveiled",value)

func cancel() -> void:
	showing = false
	_proposal = ""
	_material.set_shader_parameter("home_rect",Vector4.ZERO)

func preview(at: Vector3,town: Dictionary,world) -> void:
	candidate = Town.home_id(at)
	var stamp := candidate + "/" + str(world.changes.size())
	if _proposal == stamp:
		return
	_proposal = stamp
	var edges := Town.home_edges(candidate)
	if edges.is_empty():
		cancel()
		return
	available = Town.free_plot(town,edges,world)
	_material.set_shader_parameter("home_free",available)
	_material.set_shader_parameter("home_rect",Vector4(edges[0],edges[1],edges[2],edges[3]))
