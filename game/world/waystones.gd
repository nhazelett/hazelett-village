extends RefCounted
const Ground = preload("res://world/ground.gd")
static var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/waystones.json"))

static func locations(areas: Array) -> Dictionary:
	var out := {}
	for entry: Dictionary in rows:
		for area: Dictionary in areas:
			if area.id==entry.area:
				var x := float(area.entrance[0])+float(entry.offset[0])
				var z := float(area.entrance[1])+float(entry.offset[1])
				out[entry.id] = Vector3(x,Ground.height_at(x,z),z)
	return out

static func marker(lit: bool) -> Node3D:
	var stone := Node3D.new()
	for i in 3:
		var view := MeshInstance3D.new()
		var shape := CylinderMesh.new()
		shape.radial_segments = 7
		shape.bottom_radius = [.56,.37,.22][i]
		shape.top_radius = [.48,.23,.19][i]
		shape.height = [.24,1.38,.18][i]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(["514c49","80786b","bc9860"][i])
		if i==2 and lit:
			mat.emission_enabled = true
			mat.emission = Color("7df4cb")
			mat.emission_energy_multiplier = 2
		shape.material = mat
		view.mesh = shape
		view.position.y = [.12,.93,1.71][i]
		stone.add_child(view)
	if lit:
		var glow := OmniLight3D.new()
		glow.light_color = Color("84f5cf")
		glow.light_energy = 2
		glow.omni_range = 3
		glow.position.y = 1.91
		stone.add_child(glow)
	return stone
