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
		var tint := Color("#56763a").lerp(Color("#9aa84f"), i / 9.0)
		facet(st, foot - right, foot + right, tip, dir, tint)
		facet(st, foot - right, tip, foot + right, -dir, tint)
	return finish(st)


## A10b plants (Nick: tufts were bland). Blades bend outward and shade dark at the
## root to bright at the tip. All sway with world/sky/grass_sway.gdshader.
static func _blade(st: SurfaceTool, foot: Vector3, dir: Vector3, height: float, lean: float, width: float, root: Color, tip: Color) -> void:
	var right := Vector3(dir.z, 0, -dir.x) * width
	var mid := foot + dir * lean * 0.35 + Vector3.UP * height * 0.55
	var top := foot + dir * lean + Vector3.UP * height
	var midc := root.lerp(tip, 0.55)
	for side: float in [1.0, -1.0]:
		var out := (dir + Vector3.UP * 0.6) * side
		facet(st, foot - right, foot + right, mid + right * 0.6, out, root)
		facet(st, foot - right, mid + right * 0.6, mid - right * 0.6, out, midc)
		facet(st, mid - right * 0.6, mid + right * 0.6, top, out, tip)


## A low patch of fans, rooted across a half metre. A blade is one
## two-sided triangle. Red stores root-to-tip light, green stores straw tint.
static func short_grass() -> ArrayMesh:
	var dice := RandomNumberGenerator.new()
	dice.seed = 48631
	var st := surface()
	for i in 10:
		var center := Vector3(dice.randf_range(-.23,.23),0,dice.randf_range(-.23,.23))
		var spin := dice.randf()*TAU
		var size := dice.randf_range(.68,1.0)
		for j in 4:
			var angle := spin + j*1.57 + dice.randf_range(-.6,.6)
			var dir := Vector3(cos(angle),0,sin(angle))
			var foot := center + dir*dice.randf_range(.01,.06) - Vector3.UP*.014
			var side := Vector3(dir.z,0,-dir.x)*dice.randf_range(.012,.025)
			var tip := foot + (Vector3.UP*size + dir*dice.randf_range(.30,.92))*.16
			var straw := dice.randf()
			st.set_normal((Vector3.UP + dir*.16).normalized())
			st.set_color(Color(.12,straw,0))
			st.add_vertex(foot-side)
			st.add_vertex(foot+side)
			st.set_color(Color(dice.randf_range(.68,1.0),straw,0))
			st.add_vertex(tip)
	return st.commit()


## A few low, broad leaves carry the silhouette past the fine blade layer.
## Each leaf has a central fold and a lighter sun-facing half.
static func sorrel() -> ArrayMesh:
	var st := surface()
	var dice := RandomNumberGenerator.new()
	dice.seed = 19121
	for i in 3:
		var foot := Vector3(cos(2.4*i),0,sin(2.4*i))*.16 - Vector3.UP*.02
		for j in 5:
			var angle := i*2.6 + j*1.257
			var dir := Vector3(cos(angle),0,sin(angle))
			var side := Vector3(dir.z,0,-dir.x)*.037
			var tip := foot+dir*dice.randf_range(.1,.21)+Vector3.UP*dice.randf_range(.075,.135)
			var fold := foot.lerp(tip,.63) + Vector3.UP*.023
			var tint := Color("#66905b").lerp(Color("#a0ab61"),dice.randf()*.52)
			facet(st,foot,fold-side,tip,Vector3.UP,tint.darkened(.10))
			facet(st,foot,tip,fold+side,Vector3.UP,tint)
	return finish(st)


static func flower_clump(seed_value: int, petal: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := surface()
	for i in 9:
		var a := i * 2.399
		var dir := Vector3(cos(a), 0, sin(a))
		var h := rng.randf_range(0.08, 0.15)
		_blade(st, dir * 0.05, dir, h, h * 0.4, 0.026, Color("#3f5a2c"), Color("#86a84c"))
	for f in rng.randi_range(4, 7):
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		var stem_top := dir * rng.randf_range(0.04, 0.24) + Vector3.UP * rng.randf_range(0.15, 0.235)
		var stem_side := Vector3(dir.z, 0, -dir.x) * 0.008
		facet(st, dir * 0.03 - stem_side, dir * 0.03 + stem_side, stem_top, dir, Color("#4d6d33"))
		facet(st, dir * 0.03 + stem_side, dir * 0.03 - stem_side, stem_top, -dir, Color("#4d6d33"))
		var spin := rng.randf() * TAU
		var center := stem_top + Vector3.UP * 0.012
		var heart := Color("#f2c53d") if petal.b > 0.5 or petal.r > 0.9 and petal.g > 0.9 else Color("#7a4a22")
		for p in 5:
			var pa := spin + TAU * p / 5.0
			var pd := Vector3(cos(pa), 0.18, sin(pa))
			var pr := Vector3(-sin(pa), 0, cos(pa)) * 0.019
			var tipp := center + pd * 0.052
			facet(st, center - pr, center + pr, tipp, Vector3.UP, petal)
			facet(st, center + pr, center - pr, tipp, Vector3.DOWN, petal.darkened(0.2))
		for k in 4:
			var ka := TAU * k / 4.0
			facet(st, center + Vector3.UP * 0.012, center + Vector3(cos(ka), 0, sin(ka)) * 0.017, center + Vector3(cos(ka + PI / 2), 0, sin(ka + PI / 2)) * 0.017, Vector3.UP, heart)
	return finish(st)


static func fern(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := surface()
	for f in 7:
		var a := f * TAU / 7.0 + rng.randf_range(-.2, .2)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(dir.z, 0, -dir.x)
		var length := rng.randf_range(0.5, 0.75)
		var prev := Vector3.ZERO
		for s in 6:
			var t := (s + 1) / 6.0
			var p := dir * length * t + Vector3.UP * (0.25 * sin(t * PI * 0.87))
			var w := 0.11 * sin(t * PI) + 0.02
			var c := Color("#355c2e").lerp(Color("#6f9a43"), t)
			facet(st, prev, p + side * w, p, Vector3.UP, c)
			facet(st, prev, p, p - side * w, Vector3.UP, c)
			facet(st, prev, p, p + side * w, Vector3.DOWN, c.darkened(0.2))
			facet(st, prev, p - side * w, p, Vector3.DOWN, c.darkened(0.2))
			prev = p
	return finish(st)
