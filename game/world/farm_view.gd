extends Node3D
const Farm = preload("res://world/farm.gd")
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Bush = preload("res://art/meshy/nature/bush_wild.glb")
var bushes := Farm.bushes()
var target := ""
var choice := 0
var prompt := ""
var visuals := {}
var next_refresh := 0

func _show(id: String, pos: Vector3, crop: String) -> void:
	if visuals.has(id):
		return
	var node := Node3D.new()
	if crop.is_empty():
		node.free()
		node = Meshy.fit(Bush,.83)
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(Farm.data.crops[crop].color)
		for i in 9:
			var leaf := MeshInstance3D.new()
			var mound := SphereMesh.new()
			mound.radial_segments = 7
			mound.rings = 3
			mound.radius = .25 if crop=="cabbage" else .18
			mound.height = .62 if crop=="carrots" else .39
			mound.material = mat
			leaf.mesh = mound
			leaf.position = Vector3((i%3-1)*.5,.32,(floori(i/3.0)-1)*.5)
			node.add_child(leaf)
	add_child(node)
	node.position = pos
	visuals[id] = node

func update_view(body: Node3D) -> void:
	var farm := NetTransport.gathering.farm
	var clock := farm.now()
	var records := NetTransport.registry.objects
	if Time.get_ticks_msec()>=next_refresh:
		next_refresh = Time.get_ticks_msec()+200
		var live := {}
		for id: String in bushes:
			if Farm.clear_site(bushes[id],NetTransport.registry):
				live[id] = true
				_show(id,bushes[id],"")
				visuals[id].visible = clock>=float(farm.picked.get(id,0))
		for id: String in farm.plots:
			if records.has(id) and farm.ready(id,clock):
				live[id] = true
				_show(id,NetTransport.Build.point(records[id]),farm.plots[id].crop)
		for id: String in visuals.keys():
			if not live.has(id):
				visuals[id].queue_free()
				visuals.erase(id)
	target = ""
	prompt = ""
	if body.building or body.downed or not body.controls_enabled:
		return
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var candidates := bushes.duplicate()
	for id: String in NetTransport.registry.nearby(body.position):
		if records.get(id,{}).get("piece")=="garden_bed":
			candidates[id] = NetTransport.Build.point(records[id])
	var score := .94
	for id: String in candidates:
		var at: Vector3 = candidates[id]
		if body.position.distance_to(at)>3 or clock<float(farm.picked.get(id,0)):
			continue
		if bushes.has(id) and not Farm.clear_site(at,NetTransport.registry):
			continue
		var dot := -cam.global_basis.z.dot(cam.global_position.direction_to(at+Vector3.UP*.35))
		if dot>score:
			score = dot
			target = id
	if target=="":
		return
	if bushes.has(target):
		prompt = "E   Search wild bush for seeds"
	elif farm.ready(target,clock):
		prompt = "E   Harvest "+str(farm.plots[target].crop)
	elif farm.plots.has(target):
		prompt = "Planted · "+str(farm.plots[target].crop)
	elif NetTransport.seed_choices.is_empty():
		prompt = "Find seeds in wild bushes"
	else:
		choice %= NetTransport.seed_choices.size()
		prompt = "E   Plant "+str(NetTransport.seed_choices[choice])
		if NetTransport.seed_choices.size()>1:
			prompt += "    Wheel   Change crop"

func use() -> void:
	var crop := ""
	if not bushes.has(target) and not NetTransport.gathering.farm.plots.has(target):
		if NetTransport.seed_choices.is_empty():
			return
		crop = NetTransport.seed_choices[choice%NetTransport.seed_choices.size()]
	NetTransport.tend(target,crop)
