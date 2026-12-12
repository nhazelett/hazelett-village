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
			var style := 0 if look.hair!="parted" else (1 if look.hat!="" else 2)
			view.set_surface_override_material(surface,_tint(original,hair,style))
	for entry in CATALOG.data.pieces:
		if entry.id != look.get(entry.kind,""):
			continue
		var file: String = entry.get("under_hat",entry.file) if look.hat!="" else entry.file
		var mount := Node3D.new()
		mount.name = entry.id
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
			elif entry.id=="hair_bun" and look.hat=="hat_bonnet":
				mount.scale *= Vector3(.84,1.,.68)
		if entry.kind=="beard":
			_fit_beard(mount,entry,view.skin,look)
		mount.add_child(load(file).instantiate())
		if entry.tint:
			for part: MeshInstance3D in mount.find_children("*","MeshInstance3D",true,false):
				for i in part.mesh.get_surface_count():
					var mat := part.get_active_material(i) as StandardMaterial3D
					part.set_surface_override_material(i,_tint(mat,beard if entry.kind=="beard" else hair,2))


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
