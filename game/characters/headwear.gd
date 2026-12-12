extends RefCounted
## Attach only files from the local art manifest. No network paths or scales.
const CATALOG = preload("res://art/meshy/wear/wear.json")
const KINDS := ["hair","beard","hat"]


static func ids(kind: String) -> Array:
	var choices := ["parted","bare"] if kind=="hair" else [""]
	for entry in CATALOG.data.pieces:
		if entry.kind==kind:
			choices.append(entry.id)
	return choices


static func styles(female: bool) -> Array:
	var options := ids("hair")
	if not female:
		options.erase("hair_bun")
		options.erase("hair_ponytail")
	return options


static func fit(view: MeshInstance3D, look: Dictionary, hair: Color, beard: Color) -> void:
	var sk := view.get_parent() as Skeleton3D
	var socket := sk.get_node_or_null("Headwear")
	if socket:
		socket.free()
	socket = BoneAttachment3D.new()
	socket.name = "Headwear"
	socket.bone_name = "Head"
	sk.add_child(socket)
	# Height scales Head once via Model. The crown and ears are invariant
	# in bind space. Only the jaw varies independently.
	for surface in view.mesh.get_surface_count():
		var original := view.mesh.surface_get_material(surface) as StandardMaterial3D
		if original.resource_name == "Hair":
			var style := 2 if look.hair=="parted" else 0
			if look.hat!="" and look.hair!="bare":
				style = 1
			elif look.hair in ["hair_wavy","hair_ponytail"]:
				style = 1
			view.set_surface_override_material(surface,_tint(original,hair,style))
	for entry in CATALOG.data.pieces:
		if entry.id != look.get(entry.kind,""):
			continue
		var file: String = entry.get("under_hat",entry.file) if look.hat!="" else entry.file
		var mount := Node3D.new()
		mount.name = entry.id
		if look.hat=="hat_bonnet" and entry.kind=="hair":
			mount.hide()
		# Keep the chosen mesh attached so toggling the hat never edits
		# the saved style. Tuck high ties and loose curls under tight caps.
		if look.hat!="" and entry.id=="hair_ponytail":
			mount.hide()
		if look.hat=="hat_trapper" and entry.id in ["hair_bun","hair_curls","hair_tousled"]:
			mount.hide()
		socket.add_child(mount)
		mount.position = Vector3(entry.offset[0],entry.offset[1],entry.offset[2])
		var rot: Array = entry.rotation_degrees
		mount.rotation_degrees = Vector3(rot[0],rot[1],rot[2])
		mount.scale = Vector3.ONE*float(entry.scale)
		if entry.kind=="hair" and look.hat in ["hat_beanie","hat_bonnet","hat_newsboy","hat_trapper"]:
			# Bulky curls extend past close-fitting caps even with the
			# crown removed. Fit this mount only, leaving the GLB shared.
			if entry.id=="hair_curls":
				mount.scale *= Vector3(.72,1.,.81)
			elif entry.id=="hair_wavy":
				mount.scale.x *= .77
			elif entry.id=="hair_tousled":
				mount.scale *= Vector3(.92,1.,.87)
			if entry.id=="hair_wavy" and look.hat in ["hat_trapper","hat_bonnet"]:
				mount.scale *= Vector3(.9,1.,.86)
		if entry.id=="hair_curls" and look.hat in ["hat_frontier","hat_straw"]:
			mount.position.y -= .012
			mount.scale *= Vector3(.89,.94,.92)
		if entry.kind=="beard":
			_fit_beard(mount,entry,view.skin,look)
		mount.add_child(load(file).instantiate())
		if entry.tint:
			for part: MeshInstance3D in mount.find_children("*","MeshInstance3D",true,false):
				for i in part.mesh.get_surface_count():
					var mat := part.get_active_material(i) as StandardMaterial3D
					part.set_surface_override_material(i,_tint(mat,beard if entry.kind=="beard" else hair,2))

	if not socket or not socket.has_node("hair_braid"):
		return
	for part: MeshInstance3D in socket.get_node("hair_braid").find_children("*","MeshInstance3D",true,false):
		if part.has_meta("draped"):
			continue
		var local := part.transform
		var parent := part.get_parent()
		while parent!=socket:
			if parent is Node3D:
				local = parent.transform*local
			parent = parent.get_parent()
		var offset := local.basis.inverse()*Vector3(0.,0.,-.076)
		var fitted := ArrayMesh.new()
		for i in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(i)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for j in vertices.size():
				var pt := local*vertices[j]
				vertices[j] += offset*smoothstep(.025,.19,-pt.y)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			fitted.surface_set_material(i,part.get_active_material(i))
		part.mesh = fitted
		part.set_meta("draped",true)


static func _tint(source: StandardMaterial3D, dye: Color, style: int) -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://characters/parted.gdshader")
	ink.set_shader_parameter("texture_map",source.albedo_texture)
	ink.set_shader_parameter("color",dye)
	ink.set_shader_parameter("style",style)
	return ink


# Use the same face deformation as the player mesh. Map the artist's
# Head-local landmark into the GLB bind space, then back onto the socket.
static func _fit_beard(mount: Node3D, entry: Dictionary, skin: Skin, look: Dictionary) -> void:
	var body := preload("res://characters/settler_body.gd").new()
	body.build = look.build*.01
	body.frame = look.frame*.01
	body.face = look.face
	for i in skin.get_bind_count():
		if skin.get_bind_name(i)!=&"Head":
			continue
		var bind := skin.get_bind_pose(i)
		var rest := bind.affine_inverse()
		var chin: Array = entry.chin_anchor
		var anchor := Vector3(chin[0],chin[1],chin[2])
		var moustache: bool = entry.id=="beard_handlebar"
		if moustache:
			anchor = Vector3(0,.035,.115)
		mount.position += bind*body._shape(rest*anchor,"Face")-anchor
		if not moustache:
			var jaw := Vector3(.085,.012,.024)
			var edge := bind*body._shape(rest*jaw,"Face")
			mount.scale.x *= edge.x/jaw.x
		return
