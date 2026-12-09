extends RefCounted

# All meshes share one flat-color surface; the forest can be drawn in batches.
static func surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func finish(st: SurfaceTool) -> ArrayMesh:
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	return mesh


static func facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var verts := [a, b, c]
	if normal.dot(out) < 0.0:
		normal = -normal
		verts = [a, c, b]
	for v: Vector3 in verts:
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(v)


static func band(st: SurfaceTool, lower: Array[Vector3], upper: Array[Vector3], tint: Color, center: Vector3) -> void:
	for i in lower.size():
		var j := (i + 1) % lower.size()
		var out := (lower[i] + lower[j]) * 0.5 - center
		out.y = 0.0
		var color := tint.darkened(0.04 * (1 + i % 3))
		facet(st, lower[i], lower[j], upper[i], out, color)
		facet(st, lower[j], upper[j], upper[i], out, color)


static func pine(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := surface()
	var trunk_bottom: Array[Vector3] = []
	var trunk_top: Array[Vector3] = []
	for i in 7:
		var dir := Vector3(sin(TAU * i / 7.0), 0, cos(TAU * i / 7.0))
		trunk_bottom.append(dir * 0.32)
		trunk_top.append(dir * 0.13 + Vector3.UP * 6.9)
	# The camera fade uses UV.x as a crown mask. Trunk and canopy share a draw call.
	st.set_uv(Vector2.ZERO)
	band(st, trunk_bottom, trunk_top, Color("#685247"), Vector3.ZERO)
	st.set_uv(Vector2.RIGHT)
	for tier in 5:
		var base := 1.3 + tier * 1.27
		var radius := 2.15 - tier * 0.345
		var spin := rng.randf_range(0.0, TAU)
		var shoulder: Array[Vector3] = []
		var tips: Array[Vector3] = []
		var center := Vector3(0.06 * tier, base, 0.015 * tier)
		var apex := center + Vector3(0.08, 2.75 - 0.13 * tier, -0.03)
		var tint := Color("#233c38").lerp(Color("#415647"), tier * 0.16)
		for i in 14:
			var a := spin + TAU * i / 14.0
			var dir := Vector3(sin(a), 0, cos(a))
			var tip := i % 2 == 0
			var reach := radius * rng.randf_range(0.93, 1.13)
			tips.append(center + dir * reach * (1.0 if tip else 0.64) + Vector3.UP * (rng.randf_range(-0.28, 0.05) if tip else 0.44))
			shoulder.append(center + dir * reach * (0.61 if tip else 0.45) + Vector3.UP * (1.0 if tip else 1.28))
		band(st, tips, shoulder, tint, center)
		for i in 14:
			var j := (i + 1) % 14
			facet(st, shoulder[i], shoulder[j], apex, shoulder[i] - center, tint.lightened(0.035))
			facet(st, tips[i], tips[j], center + Vector3.UP * 0.43, Vector3.DOWN, tint.darkened(0.27))
	return finish(st)


static func boulder() -> ArrayMesh:
	var st := surface()
	var low: Array[Vector3] = []
	var middle: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in 7:
		var a := TAU * i / 7.0
		var dir := Vector3(cos(a), 0, sin(a))
		var radius := 1.0 + 0.17 * sin(i * 9.3)
		low.append(dir * radius * 0.82 - Vector3.UP * 0.17)
		middle.append(dir * radius + Vector3.UP * (0.38 + 0.14 * sin(i * 5.2)))
		top.append(dir * radius * 0.64 + Vector3(0.14, 0.84 + 0.13 * cos(i * 4.1), -0.12))
	band(st, low, middle, Color("#66616a"), Vector3.ZERO)
	band(st, middle, top, Color("#85808a"), Vector3.ZERO)
	for i in 7:
		facet(st, top[i], top[(i + 1) % 7], Vector3(0.21, 0.98, -0.04), Vector3.UP, Color("#949099"))
	return finish(st)


static func tuft() -> ArrayMesh:
	var st := surface()
	for i in 7:
		var a := i * 2.399
		var dir := Vector3(cos(a), 0, sin(a))
		var right := Vector3(dir.z, 0, -dir.x) * 0.055
		var foot := dir * 0.12
		var tip := foot + dir * 0.17 + Vector3.UP * (0.20 + 0.15 * absf(sin(i * 4.0)))
		var tint := Color("#737447").lerp(Color("#a39556"), i / 9.0)
		facet(st, foot - right, foot + right, tip, dir, tint)
		facet(st, foot - right, tip, foot + right, -dir, tint)
	return finish(st)
