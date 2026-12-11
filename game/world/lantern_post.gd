extends RefCounted
## Lantern posts (Nick's community picks, remade in Meshy, 2026-12-10).
## rustic: rope-lashed log post on a few stones, lantern on a side arm.
## stone: dark post on a carved stone pedestal, wrought-iron lantern; the
## Hearth's posts turn into these when the village square era starts.
## Model space is the GLB's own (Meshy exports are centred; "unit" is the
## model's height, 1 unless given). "post" is where the upright stands, "lamp"
## is the middle of the lantern glass.

const KINDS := {
	"rustic": {"scene": "res://art/meshy/decor/lantern_post.glb", "post": Vector2(-.08, 0), "lamp": Vector3(.19, .12, 0)},
	"stone": {"scene": "res://art/meshy/decor/lantern_post_stone.glb", "post": Vector2(.064, 0), "lamp": Vector3(-.126, .25, 0)},
	# Community pick (CC0, downloaded as-is): snow-capped post for a winter area.
	"frozen": {"scene": "res://art/meshy/decor/lantern_post_frozen.glb", "post": Vector2(-.275, 0), "lamp": Vector3(.34, .094, 0), "unit": 1.903},
}
const GLOW := Color(1.3, .85, .35)
const LIGHT := Color("#ffc47f")

static var _meshes := {}


## The post's mesh, scaled so it stands height_m tall with the upright on the
## origin and its feet at y = 0. Baked once per kind and height, so the build
## ghost, the placed piece and the instanced batch share one mesh.
static func mesh(kind: String, height_m: float) -> ArrayMesh:
	var key := "%s@%.2f" % [kind, height_m]
	if not _meshes.has(key):
		var spec: Dictionary = KINDS[kind]
		var scene: Node = load(spec.scene).instantiate()
		var source := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var box := source.mesh.get_aabb()
		var s := height_m / box.size.y
		var post: Vector2 = spec.post
		var shift := Vector3(-post.x, -box.position.y, -post.y) * s
		var surface := SurfaceTool.new()
		surface.append_from(source.mesh, 0, Transform3D(Basis.from_scale(Vector3.ONE * s), shift))
		surface.set_material(source.get_active_material(0))
		_meshes[key] = surface.commit()
		scene.free()
	return _meshes[key]


## Where the lantern glass is, in the same space as mesh().
static func lamp(kind: String, height_m: float) -> Vector3:
	var spec: Dictionary = KINDS[kind]
	var post: Vector2 = spec.post
	var at: Vector3 = spec.lamp
	var unit := float(spec.get("unit", 1.0))
	return Vector3(at.x - post.x, at.y + unit * .5, at.z - post.y) * height_m / unit


## A warm light and a small glow dot inside the glass.
static func add_light(parent: Node3D, at: Vector3, fade_begin := 12.0) -> void:
	var light := OmniLight3D.new()
	light.name = "LanternLight"
	light.light_color = LIGHT
	light.light_energy = 1.3
	light.omni_range = 4.5
	light.position = at
	light.distance_fade_enabled = true
	light.distance_fade_begin = fade_begin
	light.distance_fade_length = 4
	parent.add_child(light)
	var glow := preload("res://world/sky/ambient_life.gd")
	var dot := MeshInstance3D.new()
	dot.name = "LanternGlow"
	# A soft halo drawn over the glass (the Meshy glass is opaque), so lit
	# lanterns read from across the village at night.
	var halo := glow.glow_material(GLOW)
	halo.no_depth_test = true
	dot.mesh = glow.dot_mesh(.42, halo)
	dot.position = at
	parent.add_child(dot)


## A free-standing post with its light, for decor.
static func make(kind: String, height_m: float) -> Node3D:
	var node := Node3D.new()
	var view := MeshInstance3D.new()
	view.mesh = mesh(kind, height_m)
	node.add_child(view)
	add_light(node, lamp(kind, height_m), 14.0)
	return node
