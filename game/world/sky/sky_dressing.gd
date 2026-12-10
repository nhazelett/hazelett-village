extends Node3D
## Chunky faceted clouds and layered mountains around the valley (A8 beauty pass).
## Shares two materials that sky_driver.gd tints for day, dusk and night.

const Shapes = preload("res://world/forest_meshes.gd")
const BACKDROP := preload("res://world/sky/backdrop.gdshader")
static var mountains: ShaderMaterial
static var clouds: ShaderMaterial
var drift := Node3D.new()

static func materials() -> void:
	if mountains:
		return
	mountains = ShaderMaterial.new()
	mountains.shader = BACKDROP
	clouds = ShaderMaterial.new()
	clouds.shader = BACKDROP
	clouds.set_shader_parameter("haze_near",60.0)
	clouds.set_shader_parameter("haze_far",420.0)
	clouds.set_shader_parameter("haze_max",.45)
	clouds.set_shader_parameter("valley_mist",0.0)

func _ready() -> void:
	materials()
	var rng := RandomNumberGenerator.new()
	rng.seed = 51207
	add_child(_mountains(rng))
	add_child(drift)
	drift.add_child(_clouds(rng))

func _process(delta: float) -> void:
	drift.rotate_y(delta*.0035)

## A11 (Nick: mountains should look more real): each range is a polar heightfield
## with ridged noise for crests and gullies, colored per facet by height and
## slope: forest on the low slopes, bare rock on steep faces, snow on high ground.
const RANGES := [
	{"inner": 92.0, "outer": 128.0, "peak": 20.0, "rows": 7, "cols": 150, "seed": 11, "snow": 2.0, "rock": .42},
	{"inner": 140.0, "outer": 185.0, "peak": 46.0, "rows": 8, "cols": 170, "seed": 23, "snow": .78, "rock": .62},
	{"inner": 200.0, "outer": 270.0, "peak": 96.0, "rows": 9, "cols": 190, "seed": 37, "snow": .55, "rock": .74},
]
const FOREST := [Color("#2f5038"), Color("#44683f")]
const ROCK := [Color("#5f6378"), Color("#77798f")]
const SCREE := Color("#8a8679")
const SNOW := Color("#eef0f8")

static func range_height(cfg: Dictionary, noise: FastNoiseLite, a: float, t: float) -> float:
	var dir := Vector2(sin(a), cos(a))
	var r := lerpf(cfg.inner, cfg.outer, t)
	var p := dir * r
	var crest := noise.get_noise_2d(p.x, p.y) * .5 + .5
	var big := noise.get_noise_2d(p.x * .25 + 400.0, p.y * .25) * .5 + .5
	var profile := smoothstep(0.0, .62, t) * (1.0 - .35 * smoothstep(.75, 1.0, t))
	return float(cfg.peak) * profile * (.25 + .75 * crest) * (.55 + .9 * big) - 4.0 * (1.0 - smoothstep(0.0, .2, t))

func _mountains(rng: RandomNumberGenerator) -> MeshInstance3D:
	var st := Shapes.surface()
	for layer in RANGES.size():
		var cfg: Dictionary = RANGES[layer]
		var noise := FastNoiseLite.new()
		noise.seed = cfg.seed
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		noise.fractal_octaves = 4
		noise.frequency = .018 * (1.0 if layer == 0 else .75 if layer == 1 else .55)
		var rows: int = cfg.rows
		var cols: int = cfg.cols
		var grid := []
		for y in rows + 1:
			var row := []
			var t := float(y) / rows
			for x in cols:
				var a := TAU * (x + .5 * (y % 2)) / cols
				var r := lerpf(cfg.inner, cfg.outer, t)
				var h := range_height(cfg, noise, a, t)
				row.append(Vector3(sin(a) * r, h, cos(a) * r))
			grid.append(row)
		for y in rows:
			for x in cols:
				var nx := (x + 1) % cols
				var a: Vector3 = grid[y][x]
				var b: Vector3 = grid[y][nx]
				var c: Vector3 = grid[y + 1][x]
				var d: Vector3 = grid[y + 1][nx]
				for tri in [[a, b, c], [b, d, c]]:
					_rock_facet(st, tri[0], tri[1], tri[2], cfg, rng)
		if layer < 2:
			_trees_on(st, grid, cfg, rng, 220 if layer == 0 else 260)
	var hills := MeshInstance3D.new()
	hills.name = "Mountains"
	hills.mesh = st.commit()
	hills.material_override = mountains
	hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return hills

func _rock_facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var center := (a + b + c) / 3.0
	var out := Vector3(-center.x, 0, -center.z) + Vector3.UP * 40.0
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(out) < 0:
		normal = -normal
	var height := center.y / float(cfg.peak)
	var flat := normal.y
	var jitter := rng.randf_range(-.04, .04)
	var color: Color
	if height > float(cfg.snow) + jitter * 2.0 and flat > .45:
		color = SNOW.darkened(.08 * (1.0 - flat))
	elif height > float(cfg.snow) - .12 and flat > .6:
		color = SNOW.lerp(ROCK[1], .45)
	elif flat < float(cfg.rock) or (height > .6 and cfg.peak > 30):
		color = ROCK[0].lerp(ROCK[1], clampf(flat + jitter * 4.0, 0, 1))
		if flat > .62 and height < .5:
			color = color.lerp(SCREE, .35)
	else:
		color = FOREST[0].lerp(FOREST[1], clampf(.5 + jitter * 8.0 + (flat - .8) * 2.0, 0, 1))
	Shapes.facet(st, a, b, c, out, color.lightened(jitter))

func _trees_on(st: SurfaceTool, grid: Array, cfg: Dictionary, rng: RandomNumberGenerator, count: int) -> void:
	# Pine silhouettes on the gentle, low slopes of the nearer ranges.
	var rows := grid.size() - 1
	var cols: int = grid[0].size()
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 6:
		tries += 1
		var y := rng.randi_range(0, rows - 1)
		var x := rng.randi_range(0, cols - 1)
		var a: Vector3 = grid[y][x]
		var b: Vector3 = grid[y + 1][(x + 1) % cols]
		var base := a.lerp(b, rng.randf())
		if base.y / float(cfg.peak) > .5 or absf(a.y - b.y) > 9.0:
			continue
		placed += 1
		var tall := rng.randf_range(5.0, 9.0) * (1.0 if cfg.peak < 30 else 1.4)
		var wide := tall * .3
		var side := base.cross(Vector3.UP).normalized() * wide
		var toward := -Vector3(base.x, 0, base.z).normalized() * wide
		var tip := base + Vector3.UP * tall
		var green := Color("#2b4a37").lightened(rng.randf_range(0, .12))
		for pair in [[side, toward], [toward, -side], [-side, -toward], [-toward, side]]:
			Shapes.facet(st, base + pair[0], base + pair[1], tip, (pair[0] + pair[1]) as Vector3, green)

func _clouds(rng: RandomNumberGenerator) -> MeshInstance3D:
	var st := Shapes.surface()
	for c in 16:
		var a := rng.randf()*TAU
		var r := rng.randf_range(95,210)
		var center := Vector3(sin(a)*r,rng.randf_range(58,88),cos(a)*r)
		var size := rng.randf_range(7,15)
		var puffs := rng.randi_range(4,7)
		var along := Vector3(cos(a),0,-sin(a))
		for p in puffs:
			var offset := along*rng.randf_range(-1.6,1.6)*size + Vector3(rng.randf_range(-.4,.4)*size,0,rng.randf_range(-.4,.4)*size)
			var pr := size*rng.randf_range(.55,1.0)
			offset.y = pr*.25
			_puff(st,center+offset,pr,rng)
	var mesh := MeshInstance3D.new()
	mesh.name = "Clouds"
	mesh.mesh = st.commit()
	mesh.material_override = clouds
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh

func _puff(st: SurfaceTool, center: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	# Low-poly jittered sphere, flat bottom, flat-shaded facets.
	var rings := 4
	var segs := 7
	var pts := []
	for y in rings+1:
		var row := []
		var phi := PI*y/rings
		for s in segs:
			var th := TAU*s/segs + y*.4
			var v := Vector3(sin(phi)*cos(th),cos(phi)*.75,sin(phi)*sin(th))*radius*rng.randf_range(.88,1.1)
			v.y = maxf(v.y,-radius*.22)
			row.append(center+v)
		pts.append(row)
	for y in rings:
		for s in segs:
			var t := (s+1)%segs
			var a: Vector3 = pts[y][s]
			var b: Vector3 = pts[y][t]
			var c: Vector3 = pts[y+1][s]
			var d: Vector3 = pts[y+1][t]
			var shade := Color(1,1,1) if y < 2 else Color(.86,.87,.93)
			Shapes.facet(st,a,b,d,(a+b+d)/3.0-center,shade)
			Shapes.facet(st,a,d,c,(a+d+c)/3.0-center,shade)
