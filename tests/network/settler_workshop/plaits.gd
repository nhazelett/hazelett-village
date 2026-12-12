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
	var key := [fit,card.scarf,hair,card.face]
	if previous==key: return
	previous = key
	vertices = 0
	base = hair
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var depth: float = [.19,.216,.243,.175][fit%4]+.052*card.scarf
	if female:
		depth = [.216,.235,.324,.202][fit%4]+.024*card.scarf
	if female:
		for sign_x in [-1.,1.]:
			var x: float = sign_x
			_braid([Vector3(.076*x,1.707,-.046),Vector3(.113*x,1.61,.015),
				Vector3(.128*x,1.565,.107),Vector3(.146*x,1.49,depth-.023),
				Vector3(.134*x,1.366,depth+.018),Vector3(.112*x,1.247,depth+.028)],.037)
	else:
		for j in range(-5,6):
			var x := j/5.
			var start := Vector3(.067*x,1.635,.089-.047*x*x)
			_tube([start,Vector3(.076*x,1.585,.114-.048*x*x),
				Vector3(.062*x,1.531,.161-.055*x*x),Vector3(.049*x,1.472,depth+.012-.05*x*x),
				Vector3(.035*x,1.425,depth+.024-.04*x*x)],
				[.01,.023,.028,.021,.002],base.lightened(.016*posmod(j,3)))
		for side in [-1.,1.]:
			var x: float = side
			_braid([Vector3(.063*x,1.61,.057),Vector3(.077*x,1.56,.109),
				Vector3(.079*x,1.482,depth-.006),Vector3(.073*x,1.379,depth+.022)],.021)
		_braid([Vector3(0,1.571,.116),Vector3(0,1.503,depth+.008),
			Vector3(0,1.414,depth+.051),Vector3(0,1.284,depth+.058)],.049)
	mat.shader = preload("plaits.gdshader")
	tool.set_material(mat)
	knot.mesh = tool.commit()


func _braid(points: Array,r: float) -> void:
	var curve := Curve3D.new()
	curve.bake_interval = .004
	for i in points.size():
		var tangent: Vector3 = (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)])*.15
		curve.add_point(points[i],-tangent,tangent)
	var length := curve.get_baked_length()
	for strand in 3:
		var path := []
		var widths := []
		for i in 53:
			var t := i/52.
			var a := TAU*(t*length/(5.*r)+strand/3.)
			var size := r*(1.-.42*t)
			var shift := Vector3(.54*sin(a),0,.255*sin(2.*a))*size
			path.append(curve.sample_baked(length*t)+shift)
			widths.append(size*.54)
		_tube(path,widths,base.lightened(.023*strand))
	var end: Vector3 = points.back()
	var dir: Vector3 = (end-points[-2]).normalized()
	_tube([end-dir*r*.65,end,end+dir*r*.75,end+dir*r*1.32],[r*.37,r*.48,r*.52,.001],base)
	_tube([end-dir*r*.67,end-dir*r*.61,end-dir*r*.5,end-dir*r*.15,end,end+dir*r*.05],
		[r*.62,r*.76,r*.68,r*.68,r*.74,r*.45],BRASS)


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
