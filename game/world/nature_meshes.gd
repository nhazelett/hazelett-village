extends RefCounted
## A17: detailed Meshy trees, rocks and bushes for the forest batches.
## Each model is baked once into a single ArrayMesh in meters with its base at y=0,
## centered on x/z, so MultiMesh batches and collision keep their old sizes.

const PINES := [
	{"path":"res://art/meshy/nature/forest_spruce.glb", "height":9.0},
	{"path":"res://art/meshy/nature/forest_fir.glb", "height":9.4},
	{"path":"res://art/meshy/nature/forest_young_fir.glb", "height":6.4, "tint":Color(.78,.84,.74)},
]
const ROCKS := [
	# Nick 2026-12-11: the smooth round granite dome read as a big ugly blob;
	# replaced by two craggy mossy rocks. The mossy slate stays (he likes it).
	{"path":"res://art/meshy/nature/rock_crag.glb", "width":2.1, "tint":Color(.9,.9,.88)},
	{"path":"res://art/meshy/nature/rock_slate.glb", "width":2.3, "tint":Color(.92,.92,.9)},
	{"path":"res://art/meshy/nature/rock_stack.glb", "width":2.2, "tint":Color(.9,.9,.9)},
]
const BUSH := {"path":"res://art/meshy/nature/bush_wild.glb", "width":1.25, "tint":Color(.86,.88,.8)}
## Below this height (meters, before the per-tree scale) a pine is trunk: the
## camera fade never hides it, so the player always sees where a tree stands.
const TRUNK_TOP := 1.4
const Areas = preload("res://world/world_areas.gd")

static var _cache := {}


static func pine(variant: int) -> ArrayMesh:
	var spec: Dictionary = PINES[clampi(variant, 0, PINES.size() - 1)]
	return baked(spec.path, spec.height, 0.0, spec.get("tint", Color.WHITE))


static func rock(variant: int, moss := false) -> ArrayMesh:
	var spec: Dictionary = ROCKS[posmod(variant, ROCKS.size())]
	return baked(spec.path, 0.0, spec.width, Color(Areas.woods.forest.rock_tint) if moss else spec.get("tint", Color.WHITE))


static func bush() -> ArrayMesh:
	return baked(BUSH.path, 0.0, BUSH.width, BUSH.tint)


## Stable boulder look from its permanent ID, so every player sees the same rock.
static func rock_variant(id: String) -> int:
	return posmod(id.hash(), ROCKS.size())


## tint multiplies the painted texture, to sit the model in the world's palette.
static func baked(path: String, height := 0.0, width := 0.0, tint := Color.WHITE) -> ArrayMesh:
	var key := "%s/%s/%s/%s" % [path, height, width, tint]
	if _cache.has(key):
		return _cache[key]
	var scene: Node = (load(path) as PackedScene).instantiate()
	var raw := SurfaceTool.new()
	var material: Material
	for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var pose := Transform3D.IDENTITY
		var node: Node = view
		while node != null and node != scene:
			if node is Node3D:
				pose = (node as Node3D).transform * pose
			node = node.get_parent()
		for surface in view.mesh.get_surface_count():
			raw.append_from(view.mesh, surface, pose)
			if material == null:
				material = view.get_active_material(surface)
	scene.free()
	if material is BaseMaterial3D and tint != Color.WHITE:
		material = material.duplicate()
		(material as BaseMaterial3D).albedo_color = tint
	var first := raw.commit()
	var box := first.get_aabb()
	var size := height / box.size.y if height > 0.0 else width / maxf(box.size.x, box.size.z)
	var center := box.get_center()
	var fit := Transform3D(Basis.from_scale(Vector3.ONE * size),
		-Vector3(center.x, box.position.y, center.z) * size)
	var final := SurfaceTool.new()
	final.append_from(first, 0, fit)
	final.set_material(material)
	var mesh := final.commit()
	_cache[key] = mesh
	return mesh


## The camera-fade twin of a pine's own material: same painted texture.
static func fade_material(mesh: Mesh) -> ShaderMaterial:
	var fade := ShaderMaterial.new()
	fade.shader = preload("res://world/pine_fade.gdshader")
	var own := mesh.surface_get_material(0) as BaseMaterial3D
	if own:
		fade.set_shader_parameter("albedo_tex", own.albedo_texture)
		fade.set_shader_parameter("tint", own.albedo_color)
	fade.set_shader_parameter("trunk_top", TRUNK_TOP)
	fade.set_shader_parameter("wood_bounds",Vector4(Areas.bounds.position.x,Areas.bounds.position.y,Areas.bounds.end.x,Areas.bounds.end.y))
	fade.set_shader_parameter("crown_width",Areas.woods.forest.crown_width)
	fade.set_shader_parameter("wood_edge",Areas.woods.forest.edge_blend)
	fade.set_shader_parameter("wood_tint",Color(Areas.woods.forest.pine_tint).srgb_to_linear())
	return fade
