extends Node3D

const Ground = preload("res://world/ground.gd")
const Shapes = preload("res://world/forest_meshes.gd")
const PINE_FADE = preload("res://world/pine_fade.gdshader")
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 140173
	var pine_material := ShaderMaterial.new()
	pine_material.shader = PINE_FADE
	for variant in 3:
		var pine := Shapes.pine(711 + variant * 57)
		pine.surface_set_material(0, pine_material)
		var trunk := CylinderShape3D.new()
		trunk.height = 6.9
		trunk.radius = 0.32
		var transforms: Array[Transform3D] = []
		# Broken inner edge and overlapping outer groves give the mist successive silhouettes.
		for ring in 3:
			var count: int = [20, 24, 28][ring]
			for i in count:
				var angle := TAU * (i + rng.randf_range(-0.36, 0.36) + variant / 3.0) / count
				var radius := 25.0 + ring * 11.0 + rng.randf_range(-3.5, 4.0)
				var p := Vector2(cos(angle), sin(angle)) * radius
				var size_factor := rng.randf_range(0.80, 1.42) + ring * 0.13
				var tree := _placement(p, size_factor)
				transforms.append(tree)
				if maxf(absf(p.x), absf(p.y)) < Ground.HALF_SIZE + 5.0:
					_collide(trunk, tree.translated_local(Vector3.UP * 3.45), "PineTrunk")
		_batch(pine, transforms)
	var rock := Shapes.boulder()
	var rock_shape := rock.create_convex_shape()
	var rocks: Array[Transform3D] = []
	for center: Vector2 in [Vector2(-7,-5), Vector2(8,-9), Vector2(13,5), Vector2(-14,8), Vector2(4,18), Vector2(-5,-19)]:
		for i in 3:
			var p := center + Vector2(rng.randf_range(-2.2, 2.2), rng.randf_range(-1.6, 1.6))
			var s := rng.randf_range(0.65, Ground.MAX_BOULDER_HEIGHT)
			var t := _placement(p, s)
			rocks.append(t)
			_collide(rock_shape, t, "Boulder", 1 | 4)
	_batch(rock, rocks)
	var grass: Array[Transform3D] = []
	var gravel: Array[Transform3D] = []
	for i in 2700:
		var p := Vector2(rng.randf_range(-30,30), rng.randf_range(-30,30))
		var path := absf(p.x - 1.8 * sin(p.y * 0.18) - 0.2 * p.y)
		if p.length() < 2.8 or path < 0.8:
			if i % 3 == 0:
				gravel.append(_placement(p, rng.randf_range(0.08,0.22)))
		else:
			grass.append(_placement(p, rng.randf_range(0.55,1.18)))
	_batch(Shapes.tuft(), grass)
	_batch(rock, gravel)
	_backdrop()


func _placement(p: Vector2, s: float) -> Transform3D:
	var height := Ground.height_at(p.x, p.y) if maxf(absf(p.x), absf(p.y)) <= Ground.HALF_SIZE else -1.5
	return Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s), Vector3(p.x, height, p.y))


func _batch(mesh: Mesh, transforms: Array[Transform3D]) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = transforms.size()
	for i in transforms.size():
		instances.set_instance_transform(i, transforms[i])
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = instances
	add_child(batch)


func _collide(shape: Shape3D, t: Transform3D, kind: String, layer := 1) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.name = kind
	body.transform = t
	var hit := CollisionShape3D.new()
	hit.shape = shape
	body.add_child(hit)
	add_child(body, true)


func _backdrop() -> void:
	var st := Shapes.surface()
	for layer in 2:
		var bases: Array[Vector3] = []
		var slopes: Array[Vector3] = []
		var peaks: Array[Vector3] = []
		for i in 72:
			var a := TAU * i / 72.0
			var dir := Vector3(sin(a), 0, cos(a))
			var radius := 62.0 + layer * 42.0
			var h := 9.0 + layer * 7.0 + 6.0 * sin(a * 5.0 + layer) + 3.0 * cos(a * 11.0) + rng.randf_range(-2,2)
			bases.append(dir * 30.0 - Vector3.UP * 3)
			slopes.append(dir * (radius - 8.0) + Vector3.UP * h * 0.36)
			peaks.append(dir * radius + Vector3.UP * h)
		var tint := Color("#464859") if layer == 0 else Color("#66647a")
		for i in 72:
			var j := (i + 1) % 72
			Shapes.facet(st, bases[i], bases[j], slopes[j], -bases[i], tint.darkened(0.22))
			Shapes.facet(st, bases[i], slopes[j], slopes[i], -bases[i], tint)
			Shapes.facet(st, slopes[i], slopes[j], peaks[i], -slopes[i], tint)
			Shapes.facet(st, slopes[j], peaks[j], peaks[i], -slopes[i], tint.lightened(0.06))
	var hills := MeshInstance3D.new()
	hills.mesh = Shapes.finish(st)
	add_child(hills)
