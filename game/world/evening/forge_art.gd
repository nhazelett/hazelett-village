extends RefCounted
## Original village smithy and hematite outcrop. Bake once per shape, including
## all the tile, stone and metalwork, so rebuilding the day costs two draws.
static var models := {}
var tool := SurfaceTool.new()
var dice := RandomNumberGenerator.new()

func place(parent: Node3D, at: Vector3, ore := false) -> MeshInstance3D:
	if not models.has(ore):
		dice.seed = 473 if ore else 117
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		if ore:
			outcrop()
		else:
			smithy()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = .88
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		tool.set_material(mat)
		models[ore] = tool.commit()
	var model := MeshInstance3D.new()
	model.name = "IronSeam" if ore else "Smithy"
	model.mesh = models[ore]
	parent.add_child(model)
	model.position = at
	return model

func tri(a: Vector3,b: Vector3,c: Vector3,col: Color) -> void:
	var n := (b-a).cross(c-a).normalized()
	for p in [a,c,b]:
		tool.set_normal(n)
		tool.set_color(col)
		tool.add_vertex(p)

func face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,col: Color) -> void:
	tri(a,b,c,col)
	tri(a,c,d,col)

func block(pos: Vector3,size: Vector3,ink: String,axes := Basis.IDENTITY) -> void:
	var x := axes.x*size.x*.5
	var y := axes.y*size.y*.5
	var z := axes.z*size.z*.5
	var col := Color(ink)
	for i in 3:
		face(pos+x-y-z,pos+x+y-z,pos+x+y+z,pos+x-y+z,col)
		face(pos-x-y-z,pos-x-y+z,pos-x+y+z,pos-x+y-z,col)
		var temp := x
		x = y
		y = z
		z = temp

func pick(colors: Array) -> String:
	return colors[dice.randi_range(0,colors.size()-1)]

func spindle(a: Vector3,b: Vector3,r: float,end: float,ink: String) -> void:
	var axis := (b-a).normalized()
	var side := axis.cross(Vector3.RIGHT if absf(axis.x)<.8 else Vector3.UP).normalized()
	for i in 10:
		var u := side.rotated(axis,TAU*i/10)
		var v := side.rotated(axis,TAU*(i+1)/10)
		face(a+u*r,a+v*r,b+v*end,b+u*end,Color(ink))
		tri(b,b+u*end,b+v*end,Color(ink))
		tri(a,a+v*r,a+u*r,Color(ink))

func smithy() -> void:
	var slate := ["756961","645e60","696164","83776d","857970","554f53"]
	# Stone footing, iron shoes, scarf braces and pegged ties.
	for sx in [-1.0,1.0]:
		for sz in [-1.0,1.0]:
			var foot := Vector3(sx*2.58,0,sz*1.71)
			block(foot+Vector3.UP*.12,Vector3(.57,.56,.56),"655c58")
			block(foot+Vector3.UP*.4,Vector3(.48,.12,.48),"a8967b")
			block(foot+Vector3.UP*1.49,Vector3(.32,2.13,.32),"79472e")
			for y in [.56,.81,2.21]:
				block(foot+Vector3.UP*y,Vector3(.36,.102,.36),"39393f")
				block(foot+Vector3(0,y,sz*.19),Vector3(.055,.055,.036),"d79a50")
			block(foot+Vector3(-sx*.45,2.29,0),Vector3(.15,1.26,.2),"905839",Basis(Vector3.BACK,sx*.78))
			block(foot+Vector3(0,2.16,-sz*.45),Vector3(.17,1.20,.15),"71412c",Basis(Vector3.RIGHT,-sz*.78))
		block(Vector3(0,2.63,sx*1.71),Vector3(5.95,.25,.26),"663724")
		block(Vector3(0,3.29,sx*1.71),Vector3(.21,1.25,.24),"804328")
		block(Vector3(2.58*sx,2.53,0),Vector3(.34,.19,4.5),"562e25")
		# Laid clay pantiles with staggered joints and raised lips.
		var slope := Basis(Vector3.BACK,-sx*.455)
		var ridge := Vector3(0,4.08,0)
		block(ridge+slope*Vector3(1.73*sx,0,0),Vector3(3.51,.18,4.48),"67352b",slope)
		for z in [-2.24,2.24]:
			block(ridge+slope*Vector3(1.75*sx,-.05,z),Vector3(3.66,.27,.14),"a96337",slope)
			block(ridge+slope*Vector3(1.75*sx,-.14,z*1.037),Vector3(3.64,.045,.045),"e0a562",slope)
		for row in 8:
			for j in 12:
				var z := -2.2+j*.4-.2*(row%2)
				var lo := maxf(z,-2.25)
				var hi := minf(z+.393,2.25)
				if hi-lo<.04:
					continue
				var center := ridge+slope*Vector3((.22+row*.43)*sx,.136+dice.randf_range(0,.018),(lo+hi)/2)
				var clay := pick(["b44e32","a0472d","bd5d38","98402b","ad4c31","c5673d"])
				block(center,Vector3(.54,.085,hi-lo),clay,slope)
				block(center+slope*Vector3(0,.05,(hi-lo)/2),Vector3(.5,.065,.048),clay,slope)
	for i in 12:
		spindle(Vector3(0,4.2,-2.34+.39*i),Vector3(0,4.2,-1.94+.39*i),.17,.15,"d17a45")
	# Tapered brick flue with a double cap.
	for i in 16:
		var w := maxf(.88,1.84-.086*i)
		var pos := Vector3(.66,.1+.312*i,-.85)
		block(pos,Vector3(w-.05,.318,w-.05),"413938")
		for j in 2:
			var delta := (j-.5)*w/2
			var spin := Basis(Vector3.UP,PI*.5*(i%2))
			block(pos+spin*Vector3(delta,0,0),Vector3(w/2-.014,.30,w),pick(slate),spin)
	for y in [4.74,5.02]:
		block(Vector3(.66,y,-.85),Vector3(1.17,.16,1.17),"9a7961")
	block(Vector3(.66,5.11,-.85),Vector3(.72,.04,.72),"362d2d")
	block(Vector3(.66,.42,.12),Vector3(2.15,.86,1.18),"544949")
	for i in 4:
		for j in 3:
			block(Vector3(-.14+.538*i,.115+.283*j,.72),Vector3(.525,.265,.15),pick(slate))
	block(Vector3(.66,.86,.18),Vector3(2.25,.17,1.43),"978075")
	block(Vector3(.66,1.26,.105),Vector3(1.45,.77,.25),"271f25")
	for sx in [-1,1]:
		block(Vector3(.66+sx*.747,1.16,.12),Vector3(.34,.45,.86),"855845")
	for i in 11:
		var theta := PI*(i+.5)/11
		var arch := Vector3(.66,1.37,.14)+Vector3(cos(theta),sin(theta),0)*.74
		block(arch,Vector3(.36 if i!=5 else .48,.213,.86),"c69765" if i==5 else "a66947",Basis(Vector3.BACK,theta))
	for i in 20:
		block(Vector3(dice.randf_range(.19,1.13),.97,dice.randf_range(.34,.73)),Vector3(.17,.105,.135),pick(["412e2d","ad4925","fa8a32"]),Basis(Vector3.UP,i))
	# Steel anvil with a tapered horn and a banded end-grain stump.
	var base := Vector3(-1.32,0,1.04)
	spindle(base-Vector3.UP*.15,base+Vector3.UP*.67,.43,.38,"72432c")
	for y in [.14,.53]:
		spindle(base+Vector3.UP*y,base+Vector3.UP*(y+.064),.43,.43,"36323a")
	for tier in [[.72,.75,.42],[.80,.52,.36],[.93,.33,.28],[1.05,.69,.36],[1.16,.93,.42]]:
		block(base+Vector3.UP*tier[0],Vector3(tier[1],.14,tier[2]),"777982" if tier[0]>1.1 else "393745")
	spindle(base+Vector3(-.42,1.105,0),base+Vector3(-.98,1.19,0),.14,.024,"565561")
	for row in 4:
		for k in range(5-row):
			var log_at := Vector3(-2.04+.30*k+.15*row,.12+.26*row,-1.25)
			var tip := log_at+Vector3.BACK*dice.randf_range(.95,1.19)
			spindle(log_at,tip,.15,.147,"593622")
			spindle(tip,tip+Vector3.BACK*.016,.114,.115,"dfaa67")

func outcrop() -> void:
	for data in [[-.81,.08,.54,.92],[.78,-.12,.6,1.14],[0,0,.81,1.58],[-.38,.58,.39,.54],[.67,.49,.32,.44]]:
		crag(Vector3(data[0],0,data[1]),data[2],data[3])
	for i in 24:
		var theta := dice.randf_range(0,TAU)
		var size := dice.randf_range(.054,.21)
		block(Vector3(cos(theta)*1.39,.03,sin(theta)*.97),Vector3(size,size*.78,size),pick(["986042","545261","45414a","a67858"]),Basis(Vector3.UP,theta))

func crag(pos: Vector3,r: float,h: float) -> void:
	var rings := []
	var lean := dice.randf_range(-.28,.2)
	for layer in 4:
		var ring := PackedVector3Array()
		for i in 8:
			var angle := TAU*i/8+.18*layer
			var radius: float = [1.05,1,.75,.44][layer]*r*dice.randf_range(.82,1.12)
			var y: float = ([-.22,.27,.74,.96][layer]+dice.randf_range(-.09,.09))*h
			ring.append(pos+Vector3(cos(angle)*radius+y*lean,y,sin(angle)*radius))
		rings.append(ring)
	for i in 8:
		var j := (i+1)%8
		tri(rings[3][j],rings[3][i],pos+Vector3(lean*h,h*1.04,0),Color("716977"))
		for k in 3:
			var a: Vector3 = rings[k][i]
			var b: Vector3 = rings[k+1][i]
			var c: Vector3 = rings[k+1][j]
			var d: Vector3 = rings[k][j]
			var rock := Color(pick(["43404c","383641","515261","55515e","686174"]))
			tri(a,b,c,rock)
			tri(a,c,d,rock.darkened(.12))
			if i%3==0 or (k==1 and i%2==0):
				var lift := Vector3(cos(TAU*(i+.5)/8),.32,sin(TAU*(i+.5)/8))
				# A rusty rind around the broken silver face.
				for band in 2:
					var mid := (a+b+c+d)/4+lift*(.046+.032*band)
					var width := .39-.17*band
					var u := a.lerp(d,.5-width)+lift*(.012+.021*band)
					var v := a.lerp(d,.5+width)+lift*(.012+.021*band)
					var w := b.lerp(c,.51+width)+lift*(.012+.021*band)
					var x := b.lerp(c,.47-width)+lift*(.012+.021*band)
					var ink := Color("dc793e" if band==0 else "c4c7ce")
					tri(u,x,mid,ink)
					tri(x,w,mid,ink.lightened(.35))
					tri(w,v,mid,ink.darkened(.31))
					tri(v,u,mid,ink.darkened(.48))
