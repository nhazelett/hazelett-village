extends RefCounted
## A shape is five integers. Only the height is in cm. Build and shoulders
## use signed percentages. Belly and frame run from 0 to 100.
const LIMITS := {"height":[155,195], "build":[-100,100], "belly":[0,100], "shoulders":[-100,100], "frame":[0,100]}
const LINEUP := {
	"default":{"height":181, "build":0, "belly":0, "shoulders":0, "frame":0},
	"tall_lean":{"height":195, "build":-95, "belly":0, "shoulders":-20, "frame":10},
	"short_stout":{"height":155, "build":95, "belly":48, "shoulders":55, "frame":22},
	"big_belly":{"height":178, "build":75, "belly":100, "shoulders":10, "frame":0},
	"broad_strong":{"height":191, "build":85, "belly":0, "shoulders":100, "frame":0},
	"slight_feminine":{"height":160, "build":-60, "belly":0, "shoulders":-85, "frame":100},
}

static func clean(value: Variant) -> Dictionary:
	var result: Dictionary = LINEUP.default.duplicate()
	if value is Dictionary:
		for key in LIMITS:
			var n: Variant = value.get(key)
			if (n is int or n is float) and is_finite(float(n)):
				result[key] = roundi(clampf(n, LIMITS[key][0], LIMITS[key][1]))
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
	span = .014 + .032 * build + .051 * shoulders - .016 * frame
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
				projection.append(Vector2(point.x,point.y) if point.z>.018 else Vector2(-1,-1))
			arrays[Mesh.ARRAY_TEX_UV2] = projection
		if surface=="Hair":
			# Quaternius groups the eyebrows with the scalp. Mark their
			# triangles in rest space, so head pieces can hide just the scalp.
			var mask := PackedVector2Array()
			for j in vertices.size():
				var p := vertices[j]
				var brow := p.z>.035 and p.y<1.74 and absf(p.x)<.067
				mask.append(Vector2.ONE if brow else Vector2.ZERO)
				if brow and brows:
					var t := clampf((absf(p.x)-.01)/.046,0.,1.)
					var center := 1.707+.016*t
					var offset := p.y-center
					if brows==1:
						p.y = 1.712+offset*.74
					elif brows==2:
						p.y = 1.712+offset*.65+.011*sin(PI*t)
					else:
						p.y = center+offset*1.25+.003
					vertices[j] = p
			arrays[Mesh.ARRAY_TEX_UV2] = mask
			arrays[Mesh.ARRAY_VERTEX] = vertices
		if surface not in ["Hair", "Eyes"]:
			for j in vertices.size():
				vertices[j] = _shape(vertices[j], surface)
			arrays[Mesh.ARRAY_VERTEX] = vertices
		fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		fitted.surface_set_material(i, source.surface_get_material(i))
	if brows == 0 and face == 0 and shape == LINEUP.default:
		standard = fitted
	view.mesh = fitted
	guard = preload("res://characters/body_guard.gd").build(rig,view)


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
		p.x *= 1.0 + jaw * (.14*build - .18*frame)
		p.z += jaw * .012 * build
		var cheek := smoothstep(1.585,1.649,y)*(1.-smoothstep(1.65,1.704,y))
		var nose := (1.-smoothstep(.008,.025,x))*smoothstep(.061,.09,p.z)
		p.x *= 1.+cheek*float([0.,.14,-.08,.065,-.025,.04][face])+jaw*float([0.,.07,.12,-.06,.09,-.21][face])
		p.z -= .009*frame*jaw
		p.z += nose*cheek*float([0.,-.007,.01,-.004,.013,-.009][face])
		return p
	var sleeve := smoothstep(.155,.265,x) * smoothstep(1.23,1.34,y)
	if surface == "Arms":
		sleeve = 1.0
	var bicep := sleeve * (1.0-smoothstep(.41,.69,x)) * (.15 + .23*build + .16*shoulders - .07*frame)
	var leg := smoothstep(.22,.84,y)
	var hip := smoothstep(.64,.93,y) * (1.0-smoothstep(.98,1.22,y))
	var waist := smoothstep(.93,1.08,y) * (1.0-smoothstep(1.10,1.31,y))
	var chest := smoothstep(1.13,1.36,y) * (1.0-smoothstep(1.42,1.55,y))
	var front := smoothstep(-.055,.105,p.z)
	var width := (.065 + .20*build)*leg + hip*(.19*frame+.08*build) + waist*(.21*belly-.16*frame+.09*build) + chest*(.22*shoulders-.11*frame)
	var torso := (1.0-sleeve) * (1.0-smoothstep(1.47,1.56,y))
	var roundness := smoothstep(.87,1.09,y) * (1.0-smoothstep(1.13,1.43,y))
	p.x += (p.x - signf(p.x)*.073*(1.0-smoothstep(.65,.98,y))) * width * torso
	p.z += ((p.z+.025)*(.06+.22*build+.10*hip*frame)*leg + front*(.151*belly*roundness+.060*frame*chest+.024*shoulders*chest)) * torso
	p.y += (p.y-1.45)*bicep
	p.z += (p.z+.065)*bicep
	return p
