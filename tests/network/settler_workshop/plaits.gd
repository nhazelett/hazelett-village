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
	visible = fit>=4 and (card.plaits==1 if female else true)
	if not visible: return
	if not knot:
		knot = MeshInstance3D.new()
		add_child(knot)
	knot.transform = rest.affine_inverse()
	var key := [fit,card.scarf,hair,card.pack,card.face,card.whiskers]
	if previous==key: return
	previous = key
	last_mode = -1
	flexibility = .8 if female else [.02,.16,.82][card.whiskers]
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
		base = hair.darkened(.12)
		_beard(card.whiskers,b,card.scarf,card.face)
	mat.shader = preload("plaits.gdshader")
	tool.set_material(mat)
	knot.mesh = tool.commit()


# One continuous volume. The upper lip and sideburns belong to the same
# generated surface. No human beard is drawn underneath the chin.
func _beard(style: int,b: int,scarf: int,face: int) -> void:
	var fall: float = [.094,.153,.215][style]
	var depth: float = [.148,.178,.195,.134][b]+.017*scarf
	var throat: float = [.123,.14,.14,.115][b]+.027*scarf
	var width: float = [.082,.088,.085][style]+.002*face
	var start := vertices
	const N := 96
	for i in 37:
		var t := i/36.
		for j in N:
			var a := TAU*j/N
			var x := sin(a)
			var z := cos(a)
			var side := absf(x)
			var wave := a+.046*sin(5.*a+8.*t)+.035*sin(11.*t-3.*a)
			var ripple := cos(17.*wave)+.44*cos(29.*wave+3.*t)+.24*sin(43.*a+7.*t)
			var line := .0032*ripple*smoothstep(0.,.13,t)*(1.-t)
			var taper := pow(maxf(.0,1.-pow(t,3.8)),.47)
			var flare := .87+.13*smoothstep(0.,.3,t)
			var jaw := 1.-smoothstep(.0,.45,t)
			var high := 1.621+.032*smoothstep(.3,.99,side)
			var y := 1.621-fall*t+(high-1.621)*jaw+.008*ripple*t*(1.-t)
			var front := lerpf(.103,.132,smoothstep(.0,.015,fall*t))
			front = lerpf(front,throat+.033,smoothstep(.02,.112,fall*t))
			front = lerpf(front,depth+.045,smoothstep(.09,.22,fall*t))
			var radius := lerpf(.067,.034,smoothstep(0.,.16,fall*t))
			var center := front-radius
			var p := Vector3(x*(width*taper*flare+line),y,center+z*(radius*taper+line))
			p.z += .005*jaw*side
			p.x *= 1.-.33*jaw*smoothstep(.0,.7,-z)
			var ridge := .13*sin(17.*wave)+.06*sin(29.*wave+3.*t)
			var n := Vector3(x+ridge*z,-.10-.92*pow(t,3.),z*1.32-ridge*x).normalized()
			tool.set_normal(n)
			tool.set_color(base.darkened(.055*(1.-ripple)+.11*jaw))
			tool.add_vertex(p)
			vertices += 1
			if i>0:
				var l := start+i*N+j
				var r := start+i*N+(j+1)%N
				for k in [l-N,r-N,l,l,r-N,r]: tool.add_index(k)
	for side in [-1.,1.]:
		var x: float = side
		_tube([Vector3(.071*x,1.706,.019),Vector3(.076*x,1.678,.032),
			Vector3(.076*x,1.646,.046),Vector3(.067*x,1.61,.065),Vector3(.06*x,1.58,.075)],
			[.004,.011,.015,.015,.003],base.darkened(.10))
		_tube([Vector3(0,1.643,.107),Vector3(.014*x,1.644,.115),
			Vector3(.032*x,1.636,.111),Vector3(.046*x,1.62,.102),
			Vector3(.056*x,1.605,.093),Vector3(.064*x,1.599,.088)],
			[.006,.010,.013,.014,.011,.001],base.darkened(.05))


var last_time := -1.
var last_mode := -1
var last_anchor := Vector3.ZERO
var drift := Vector3.ZERO
var velocity := Vector3.ZERO
var flexibility := 1.


func simulate(time: float,mode: int,anchor: Vector3) -> void:
	var dt := time-last_time
	if last_mode!=mode or dt<0. or dt>.16:
		drift = Vector3.ZERO
		velocity = Vector3.ZERO
	elif dt>.00001:
		# Damped spring in character space. Substep slow preview frames.
		var count := ceili(dt*120.)
		var h := dt/count
		var travel := (anchor-last_anchor)/count
		for i in count:
			drift -= travel
			velocity -= (drift*235.+velocity*20.)*h
			drift = (drift+velocity*h).limit_length(.032)
		last_anchor = anchor
	elif dt==0.:
		return
	last_mode = mode
	last_anchor = anchor
	last_time = time
	var offset := drift*flexibility
	mat.set_shader_parameter("swing",Vector3(offset.x,offset.y*.4,clampf(offset.z,-.005,.017)))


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
