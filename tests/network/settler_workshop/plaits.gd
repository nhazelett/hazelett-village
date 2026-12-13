extends BoneAttachment3D
## Sweep three interlaced locks through a tapered envelope in bind space.
var knot: MeshInstance3D
var vertices := 0
var mat := ShaderMaterial.new()
var previous := []
var tool := SurfaceTool.new()
var base: Color
const BRASS := Color("e7ad50")


func configure(rest: Transform3D,fit: int,card: Dictionary,hair: Color,female: bool) -> void:
	visible = fit>=4 and (card.plaits==1 if female else card.whiskers==2)
	if not visible: return
	if not knot:
		knot = MeshInstance3D.new()
		add_child(knot)
	knot.transform = rest.affine_inverse()
	var key := [fit,card.scarf,hair,card.pack]
	if previous==key: return
	previous = key
	vertices = 0
	base = hair
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Distances from the chest in the fitted bind poses, from collar to hem.
	var b := fit%4
	if female:
		base = hair.darkened(.13)
		var depth: float = [.160,.175,.235,.135][b]+.015*card.scarf+.008*card.pack
		var collar: float = [.080,.091,.112,.073][b]+.045*card.scarf
		for side in [-1.,1.]:
			var x: float = side
			_braid([Vector3(.067*x,1.692,-.066),Vector3(.088*x,1.628,-.031),
				Vector3(.094*x,1.58,.027),Vector3(.096*x,1.53,collar),
				Vector3(.099*x,1.46,depth-.013),Vector3(.093*x,1.389,depth+.008),
				Vector3(.086*x,1.321,depth)],.029,x)
	else:
		base = hair.darkened(.19)
		var depth: float = [.152,.179,.199,.138][b]+.011*card.scarf
		var throat: float = [.124,.142,.135,.119][b]+.024*card.scarf
		# Overlap the cheek beard above the jaw and gather the strands
		# into two soft bundles. Keep their ends within the collar line.
		for j in range(-9,10):
			var x := j/9.
			var r := absf(x)
			var root := Vector3(.075*x,1.609+.026*r,.081-.034*x*x)
			var jaw := Vector3(.074*x,1.585+.018*r,.105-.031*x*x)
			var chin := Vector3(.068*x,1.56+.018*r,.118-.035*x*x)
			var fold := Vector3(.045*x+.009*signf(x),1.525+.014*r,throat-.028*x*x)
			var tip := Vector3(.022*x+.021*signf(x),1.492+.022*(1.-r),depth-.012-.016*x*x)
			_tube([root,jaw,chin,fold,tip],[.002,.009,.014,.014,.0002],base.lightened(.008*posmod(j,4)))
		for side in [-1.,1.]:
			var x: float = side
			_braid([Vector3(.029*x,1.577,.094),Vector3(.031*x,1.538,throat+.003),
				Vector3(.032*x,1.478,depth-.007),Vector3(.029*x,1.424,depth+.010),
				Vector3(.025*x,1.387,depth+.012)],.029,x)
	mat.shader = preload("plaits.gdshader")
	tool.set_material(mat)
	knot.mesh = tool.commit()


func _braid(points: Array,r: float,side: float) -> void:
	var curve := Curve3D.new()
	curve.bake_interval = .004
	for i in points.size():
		var tangent: Vector3 = (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)])*.15
		curve.add_point(points[i],-tangent,tangent)
	var length := curve.get_baked_length()
	for strand in 3:
		var path := []
		var widths := []
		for i in 81:
			var t := i/80.
			var d := length*t
			var axis := (curve.sample_baked(minf(length,d+.004))-curve.sample_baked(maxf(0.,d-.004))).normalized()
			var front := axis.cross(Vector3.RIGHT).normalized()
			var across := front.cross(axis)
			var a := TAU*(t*length/(4.25*r)+strand/3.)
			var size := r*(1.-.46*t)
			var gather := 1.-smoothstep(.922,1.,t)
			var shift := (across*side*.59*sin(a)+front*.29*sin(2.*a))*size*gather
			path.append(curve.sample_baked(d)+shift)
			widths.append(size*.54)
		_tube(path,widths,base.lightened(.015*strand))
	var end: Vector3 = points.back()
	var dir: Vector3 = (end-points[-2]).normalized()
	var curl := Vector3(-side*.2,0.,-.1)*r
	_tube([end-dir*r*.58,end,end+dir*r*.49,end+dir*r*.9+curl*.4,end+dir*r*1.18+curl],
		[r*.24,r*.37,r*.42,r*.26,.0003],base)
	_tube([end-dir*r*.55,end-dir*r*.54,end-dir*r*.45,end-dir*r*.38,end-dir*r*.05,end,end+dir*r*.03],
		[r*.22,r*.60,r*.61,r*.56,r*.56,r*.60,r*.33],BRASS)


func _tube(path: Array,radii: Array,dye: Color) -> void:
	var start := vertices
	vertices += 10*path.size()
	for i in path.size():
		var axis: Vector3 = (path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var u := axis.cross(Vector3.RIGHT).normalized()
		var v := u.cross(axis)
		for j in 10:
			var a := TAU*j/10.
			var n := cos(a)*u+sin(a)*v
			tool.set_normal(n)
			tool.set_color(dye.darkened(.075*(j%2)))
			tool.add_vertex(path[i]+n*radii[i])
			if i>0:
				var b := start+10*i+j
				var c := start+10*i+(j+1)%10
				for k in [b-10,c-10,b,b,c-10,c]: tool.add_index(k)
