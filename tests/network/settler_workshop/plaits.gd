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
	var depth: float = [.151,.167,.192,.136][fit%4]+.052*card.scarf
	if female:
		depth = [.17,.19,.247,.152][fit%4]+.024*card.scarf
	if female:
		for sign_x in [-1.,1.]:
			var x: float = sign_x
			_braid([Vector3(.076*x,1.707,-.046),Vector3(.113*x,1.61,.015),
				Vector3(.128*x,1.565,.107),Vector3(.124*x,1.49,depth-.023),
				Vector3(.119*x,1.366,depth+.018),Vector3(.104*x,1.315,depth+.012)],.037)
	else:
		# Keep the short beard visible at the lips. Grow the longer locks
		# from under the jaw and gather them toward the two brass rings.
		base = hair.darkened(.13)
		for j in range(-8,9):
			var x := j/8.
			var root := Vector3(.073*x,1.603+.032*x*x,.076-.042*x*x)
			var chin := Vector3(.072*x,1.569+.015*x*x,.106-.059*x*x)
			var bend := Vector3(.065*x,1.532,.144-.047*x*x)
			var end := Vector3(.047*x,1.46+.022*x*x,depth+.012-.029*x*x)
			_tube([root,chin,bend,end], [.009,.02,.019,.003],base.lightened(.012*posmod(j,4)))
		for side in [-1.,1.]:
			var x: float = side
			_braid([Vector3(.033*x,1.572,.084),Vector3(.038*x,1.533,.135),
				Vector3(.043*x,1.483,depth+.018),Vector3(.041*x,1.423,depth+.035),
				Vector3(.034*x,1.369,depth+.039)],.036)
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
