extends RefCounted
const Wear = preload("res://characters/headwear.gd")
const Body = preload("res://characters/settler_body.gd")
const SKIN := ["ffdfc1","f3c6a5","e7af86","d89b74","c18662","ab6e50","90563e","754432","583527","42291f"]
const HAIR := ["302522","674333","97532e","ab6946","cb9c60","efd08f","968a7e","ddd5ca"]
const EYES := ["60381a","81623c","637e48","427c96","84979e","342725"]
const FACES := ["Classic","Round","Angular","Freckled","Weathered","Soft"]
const BROWS := ["Natural","Straight","Arched","Full","Thin","Thin arched"]
const OPTIONS := {"skin":SKIN,"face":FACES,"eyes":EYES,"brows":BROWS,"hair_color":HAIR,"beard_color":HAIR}
const BASE := {"skin":2,"face":0,"eyes":0,"brows":0,"hair_color":1,"beard_color":1}

# Only this complete studio combination has a game skin. Keep legacy
# cards unchanged and reconstruct the recipe from a single trusted ID.
const PORCH := {"body":"form_06","head":3,"hair":"swept","outfit":"homespun_09","beard":"","hat":"","face":0,"brows":0}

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
	if data is Dictionary and result.frame == 0 and data.get("outfit") is String and data.outfit == PORCH.outfit:
		result.merge(PORCH,true)
	return result


static func apply(view: MeshInstance3D, look: Dictionary) -> void:
	preload("res://characters/face_paint.gd").paint_settler(view,look,Color(SKIN[look.skin]),Color(HAIR[look.hair_color]),Color(EYES[look.eyes]))
	Wear.fit(view,look,Color(HAIR[look.hair_color]),Color(HAIR[look.beard_color]))


## Random only defaults the slots. Manual combinations remain independent.
static func roll(rng: RandomNumberGenerator) -> Dictionary:
	var look := {}
	for key in Body.LIMITS:
		var limits: Array = Body.LIMITS[key]
		look[key] = rng.randi_range(limits[0],limits[1])
	# One body per sex (Nick): keep the rolled height and sex, snap the rest.
	look.merge(Body.clean(look),true)
	for key in OPTIONS:
		look[key] = rng.randi_range(0,OPTIONS[key].size()-1)
	var feminine: bool = look.frame>=50
	if feminine and rng.randf()<.68:
		look.brows = rng.randi_range(4,5)
	look.beard = _piece(rng,"beard") if not feminine and rng.randf()<.35 else ""
	look.hat = _piece(rng,"hat") if rng.randf()<.40 else ""
	var long_hair := ["hair_bun","hair_braid","hair_ponytail","hair_wavy"]
	var choices := []
	for id in Wear.ids("hair"):
		if id=="bare":
			continue
		var weight := 3 if (id in long_hair)==feminine else 1
		for i in weight:
			choices.append(id)
	look.hair = "bare" if rng.randf()<.05 else choices[rng.randi_range(0,choices.size()-1)]
	var shade: int = look.hair_color
	look.beard_color = shade
	if rng.randf()<.2:
		# Natural browns and blondes form one ramp, silvers another.
		if shade>=6:
			look.beard_color = 13-shade
		elif look.face==4 and rng.randf()<.5:
			look.beard_color = 6
		else:
			look.beard_color = shade+(1 if shade==0 or (shade<5 and rng.randf()<.5) else -1)
	return look


static func _piece(rng: RandomNumberGenerator, kind: String) -> String:
	var choices := Wear.ids(kind)
	return choices[rng.randi_range(1,choices.size()-1)] if choices.size()>1 else ""
