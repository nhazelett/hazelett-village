extends RefCounted
const Wear = preload("res://characters/headwear.gd")
const Body = preload("res://characters/settler_body.gd")
const SKIN := ["ffdfc1","f3c6a5","e7af86","d89b74","c18662","ab6e50","90563e","754432","583527","42291f"]
const HAIR := ["302522","674333","97532e","ab6946","cb9c60","efd08f","968a7e","ddd5ca"]
const EYES := ["60381a","81623c","637e48","427c96","84979e","342725"]
const FACES := ["Classic","Round","Angular","Freckled","Weathered","Soft"]
const BROWS := ["Natural","Straight","Arched","Full"]
const OPTIONS := {"skin":SKIN,"face":FACES,"eyes":EYES,"brows":BROWS,"hair_color":HAIR,"beard_color":HAIR}
const BASE := {"skin":2,"face":0,"eyes":0,"brows":0,"hair_color":1,"beard_color":1}

static func clean(data: Variant) -> Dictionary:
	var result := Body.clean(data)
	for key in OPTIONS:
		var n: Variant = data.get(key) if data is Dictionary else null
		result[key] = clampi(n,0,OPTIONS[key].size()-1) if n is int else BASE[key]
		if n is float and is_finite(n):
			result[key] = roundi(clampf(n,0,OPTIONS[key].size()-1))
	for kind in Wear.KINDS:
		var ids := Wear.ids(kind)
		var value: Variant = data.get(kind) if data is Dictionary else null
		result[kind] = value if value is String and ids.has(value) else ids[0]
	return result


static func apply(view: MeshInstance3D, look: Dictionary) -> void:
	preload("res://characters/face_paint.gd").paint_settler(view,look,Color(SKIN[look.skin]),Color(HAIR[look.hair_color]),Color(EYES[look.eyes]))
	Wear.fit(view,look,Color(HAIR[look.hair_color]),Color(HAIR[look.beard_color]))
