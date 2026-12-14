extends RefCounted
## A shape is five integers. Only the height is in cm. Build, belly and
## shoulders are fixed per fit (see FITS); frame picks the fit.
const LIMITS := {"height":[155,195], "build":[-100,100], "belly":[0,100], "shoulders":[-100,100], "frame":[0,100]}
## ONE BODY PER SEX (Nick, 2026-12-13, locked 2026-12-14): every character
## uses the standard male fit or the standard female fit. Height is the only
## size control. No Lean, Muscular, Large, Petite or any other build: the
## larger bodies looked wrong. clean() snaps build, belly, shoulders and frame
## to the chosen fit, so old saves, network data and Random can never make a
## third body. tests/test_one_body_rule.gd fails if one shows up again.
const FITS := {
	"male":{"height":181, "build":0, "belly":0, "shoulders":0, "frame":0},
	"female":{"height":172, "build":-20, "belly":0, "shoulders":-31, "frame":100},
}
## The fitting-room and doorway tests walk these. Exactly the two fits.
const LINEUP := {"default":FITS.male, "female":FITS.female}

static func fit_for(female: bool) -> Dictionary:
	return FITS.female if female else FITS.male

static func clean(value: Variant) -> Dictionary:
	var result: Dictionary = FITS.male.duplicate()
	if value is Dictionary:
		for key in LIMITS:
			var n: Variant = value.get(key)
			if (n is int or n is float) and is_finite(float(n)):
				result[key] = roundi(clampf(n, LIMITS[key][0], LIMITS[key][1]))
	var height: int = result.height
	result = fit_for(result.frame>=50).duplicate()
	result.height = height
	return result


static var standard: ArrayMesh
var size: float
var build: float
var belly: float
var shoulders: float
var frame: float
var face := 0
var span: float
var guard: RefCounted
var rig: Skeleton3D


func fit(view: MeshInstance3D, source: ArrayMesh, shape: Dictionary,face_set := 0, brows := 0) -> void:
	face = face_set
	rig = view.get_parent()
	size = shape.height * .01 / source.get_aabb().size.y
	build = shape.build * .01
	belly = shape.belly * .01
	shoulders = shape.shoulders * .01
	frame = shape.frame * .01
	span = .014 + .032 * build + .051 * shoulders - .016 * frame - .014*maxf(0.,-build)*(1.-frame)
	# Always start with the authored bind mesh. Never edit a shared resource.
	if brows == 0 and face == 0 and shape == LINEUP.default and standard:
		view.mesh = standard
		guard = preload("res://characters/body_guard.gd").build(rig,view)
		return
	var fitted := ArrayMesh.new()
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var surface := source.surface_get_material(i).resource_name
		if surface=="Face":
			var projection := PackedVector2Array()
			for point in vertices:
				projection.append(Vector2(point.x,point.y) if point.z>.018 else Vector2(point.x,1.5))
			arrays[Mesh.ARRAY_TEX_UV2] = projection
		if surface=="Hair":
			# Quaternius groups the eyebrows with the scalp. Mark their
			# triangles in rest space, so head pieces can hide just the scalp.
			var mask := PackedVector2Array()
			for j in vertices.size():
				var p := vertices[j]
				var brow := p.z>.051 and p.y<1.74 and absf(p.x)<.067
				mask.append(Vector2(1. if brow else 0.,p.y))
				if brow and p.y>=1.705 and (brows!=0 or frame>0.):
					var t := clampf((absf(p.x)-.01)/.046,0.,1.)
					var center := 1.707+.016*t
					var offset := p.y-center
					if brows==0:
						p.y = center+offset*(1.-.38*frame)+.008*frame
					elif brows==1:
						p.y = 1.712+offset*.74
					elif brows==2:
						p.y = 1.712+offset*.65+.011*sin(PI*t)
					elif brows==3:
						p.y = center+offset*1.25+.003
					else:
						var arch := .009 if brows==5 else .004
						p.y = 1.716+.004*t+arch*sin(PI*t)+.39*offset
					p.z -= frame*.003
					vertices[j] = p
			arrays[Mesh.ARRAY_TEX_UV2] = mask
			arrays[Mesh.ARRAY_VERTEX] = vertices
		if surface not in ["Hair", "Eyes"]:
			for j in vertices.size():
				vertices[j] = _shape(vertices[j], surface)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			if surface == "Tunic" or surface == "LeatherAndLinen" or (surface=="Face" and frame>0.):
				_relight(arrays)
		fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		fitted.surface_set_material(i, source.surface_get_material(i))
	if brows == 0 and face == 0 and shape == LINEUP.default:
		standard = fitted
	view.mesh = fitted
	guard = preload("res://characters/body_guard.gd").build(rig,view)


# Accumulate area-weighted normals on the existing split vertices so
# changes to the silhouette also affect the lighting on the fabric.
static func _relight(data: Array) -> void:
	var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var n := PackedVector3Array()
	n.resize(v.size())
	for i in range(0,ix.size(),3):
		var a := ix[i]
		var b := ix[i+1]
		var c := ix[i+2]
		var normal := (v[c]-v[a]).cross(v[b]-v[a])
		n[a] += normal
		n[b] += normal
		n[c] += normal
	for j in n.size():
		n[j] = n[j].normalized() if n[j].length_squared()>1e-15 else data[Mesh.ARRAY_NORMAL][j]
	data[Mesh.ARRAY_NORMAL] = n


## Sculpt the clothed rest mesh once per change. Windows overlap the seams
## between the shoulders, tunic, waistband and trousers.
func _shape(p: Vector3, surface: String) -> Vector3:
	var x := absf(p.x)
	var y := p.y
	if surface == "Face":
		# The neck extends through the tunic. Taper only the hidden base
		# so a lean chest never reveals a strip of skin below the collar.
		var collar := smoothstep(1.505,1.564,y)
		p.x *= lerpf(.56,1.,collar)
		p.z = -.04 + (p.z+.04)*lerpf(.55,1.,collar)
		var jaw := smoothstep(1.56,1.605,y) * (1.0-smoothstep(1.61,1.69,y))
		var neck := (1.-smoothstep(1.555,1.58,y))*(1.-smoothstep(.02,.05,p.z))
		p.x *= 1.0 + jaw * (.14*build - .16*frame) - .21*frame*neck
		p.z -= (p.z+.038)*.2*frame*neck
		p.y += .009*frame*jaw
		var brow := smoothstep(1.7,1.718,y)*(1.-smoothstep(1.72,1.742,y))*smoothstep(.048,.073,p.z)
		p.z -= .004*frame*brow
		p.z += jaw * .012 * build
		var cheek := smoothstep(1.585,1.649,y)*(1.-smoothstep(1.65,1.704,y))
		var nose := (1.-smoothstep(.008,.025,x))*smoothstep(.061,.09,p.z)
		p.x *= 1.+cheek*float([0.,.14,-.08,.065,-.025,.04][face])+jaw*float([0.,.07,.12,-.06,.09,-.21][face])
		p.z -= .007*frame*jaw
		p.z += nose*cheek*float([0.,-.007,.01,-.004,.013,-.009][face])
		# Leave temples, ears and eye sockets intact. Vary chin, cheeks
		# and nose continuously so changing Frame keeps the chosen face.
		var softness := frame*float([.92,1.,.79,1.,.87,1.][face])
		var chin := (1.-smoothstep(1.585,1.62,y))*smoothstep(.015,.058,p.z)
		var bridge := smoothstep(1.633,1.652,y)*(1.-smoothstep(1.66,1.689,y))
		var lip := smoothstep(1.606,1.619,y)*(1.-smoothstep(1.628,1.636,y))*(1.-smoothstep(.012,.029,x))*smoothstep(.069,.086,p.z)
		p.x *= 1.-softness*(.03*chin+.04*neck+.14*nose*bridge)
		p.z += softness*(.004*lip-.010*nose*bridge-.002*brow)
		p.y += softness*(.012*chin+.12*(y-1.623)*lip)
		return p
	var sleeve := smoothstep(.155,.265,x) * smoothstep(1.23,1.34,y)
	if surface == "Arms":
		sleeve = 1.0
	var bicep := sleeve * (1.0-smoothstep(.41,.69,x)) * (.15 + .23*build + .16*shoulders - .12*frame - .114*maxf(0.,-build)*(1.-frame))
	var leg := smoothstep(.22,.84,y)
	var hip := smoothstep(.6,.89,y) * (1.0-smoothstep(.97,1.115,y))
	var waist := smoothstep(.93,1.08,y) * (1.0-smoothstep(1.13,1.32,y))
	var chest := smoothstep(1.13,1.36,y) * (1.0-smoothstep(1.42,1.55,y))
	var front := smoothstep(-.055,.105,p.z)
	var lean := maxf(0.,-build)*(1.-frame)
	var thigh := smoothstep(.37,.61,y)*(1.-smoothstep(.82,.98,y))
	var width := (.065 + .20*build - .08*lean)*leg - .17*lean*thigh
	width += hip*(.185*frame+.08*build) + waist*(.31*belly-.108*frame+.09*build)
	width += chest*(.22*shoulders*(1.-.52*frame)+.018*frame)
	var bodice := smoothstep(1.18,1.31,y)*(1.-smoothstep(1.35,1.485,y))
	width += frame*bodice*.076
	var torso := (1.0-sleeve) * (1.0-smoothstep(1.47,1.56,y))
	# Spread fullness over the ribcage and lower hem. The buckle
	# sits on the curve of the tunic instead of forming its tip.
	var h := (y-1.107)/.316
	var roundness := sqrt(maxf(0.,1.-h*h))*smoothstep(.825,.968,y)
	roundness *= 1.-smoothstep(1.215,1.44,y)
	width += belly*(roundness-waist)*.18
	# Drape the belt over the lower abdomen while keeping the existing
	# ribcage and sleeve envelope for moving arms.
	var fullness := smoothstep(.65,1.,belly)*maxf(0.,build)
	var lower := smoothstep(.86,.99,y)*(1.-smoothstep(1.09,1.23,y))
	width += fullness*(.078*lower-.045*hip)
	width += frame*thigh*.082
	p.y -= fullness*.045*front*lower*torso
	p.z += fullness*.024*front*lower*torso
	p.x += (p.x - signf(p.x)*.073*(1.0-smoothstep(.65,.98,y))) * width * torso
	p.z += ((p.z+.025)*(.06+.22*build+.10*hip*frame)*leg + front*(.134*belly*roundness+frame*(.069*bodice-.017*waist)+.024*shoulders*chest)) * torso
	# Let the cloth bridge the chest, with a gentle fall to the belt.
	p.y -= .012*frame*bodice*front*torso
	p.y += (p.y-1.45)*bicep
	p.z += (p.z+.065)*bicep
	return p
