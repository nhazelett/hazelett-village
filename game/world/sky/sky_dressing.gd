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

static func ridge(a: float, layer: int, rng: RandomNumberGenerator) -> float:
	var base: float = [12.0,24.0,44.0][layer]
	var wobble := 6.0*sin(a*5.0+layer*1.7) + 3.5*cos(a*11.0+layer) + 2.0*sin(a*23.0)
	if layer == 2:
		# A few proper peaks for snow, like the concept art.
		wobble += 26.0*pow(maxf(0,sin(a*3.0+.6)),6.0) + 14.0*pow(maxf(0,sin(a*7.0+2.1)),8.0)
	return base + wobble + rng.randf_range(-1.5,1.5)*(1+layer)

func _mountains(rng: RandomNumberGenerator) -> MeshInstance3D:
	var st := Shapes.surface()
	var colors := [Color("#3a5848"),Color("#56658a"),Color("#8586a8")]
	var radii := [118.0,168.0,240.0]
	var count := [72,64,56]
	for layer in 3:
		var n: int = count[layer]
		var foot := []
		var mid := []
		var top := []
		for i in n:
			var a := TAU*i/n
			var dir := Vector3(sin(a),0,cos(a))
			var r: float = radii[layer]
			var h := ridge(a,layer,rng)
			foot.append(dir*(r-34.0) - Vector3.UP*4.0)
			mid.append(dir*(r-10.0) + Vector3.UP*h*.45)
			top.append(dir*r + Vector3.UP*h)
		var tint: Color = colors[layer]
		for i in n:
			var j := (i+1)%n
			var out: Vector3 = -(foot[i] as Vector3)
			var lit := 0.06*sin(TAU*i/n*3.0)
			Shapes.facet(st,foot[i],foot[j],mid[j],out,tint.darkened(.18))
			Shapes.facet(st,foot[i],mid[j],mid[i],out,tint.darkened(.1))
			var cap := tint.lightened(.08+lit)
			var peak_i: Vector3 = top[i]
			var peak_j: Vector3 = top[j]
			if layer == 2 and maxf(peak_i.y,peak_j.y) > 64.0:
				cap = Color("#e8e6f4")
			Shapes.facet(st,mid[i],mid[j],top[i],out,tint.lightened(lit))
			Shapes.facet(st,mid[j],top[j],top[i],out,cap)
		if layer == 0:
			_treeline(st,foot,mid,rng)
	var hills := MeshInstance3D.new()
	hills.name = "Mountains"
	hills.mesh = st.commit()
	hills.material_override = mountains
	hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return hills

func _treeline(st: SurfaceTool, foot: Array, mid: Array, rng: RandomNumberGenerator) -> void:
	# Dark pine silhouettes climbing the nearest ridge.
	for i in 260:
		var k := rng.randi_range(0,foot.size()-1)
		var t := rng.randf_range(.05,.95)
		var base: Vector3 = (foot[k] as Vector3).lerp(mid[k],t)
		var tall := rng.randf_range(5.0,9.0)
		var wide := tall*.32
		var side := base.cross(Vector3.UP).normalized()*wide
		var toward := -base.normalized()*wide
		var tip := base + Vector3.UP*tall
		var green := Color("#21372e").lightened(rng.randf_range(0,.12))
		for pair in [[side,toward],[toward,-side],[-side,-toward],[-toward,side]]:
			Shapes.facet(st,base+pair[0],base+pair[1],tip,(pair[0]+pair[1]) as Vector3,green)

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
