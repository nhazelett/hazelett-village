extends RefCounted
const DayCycle = preload("res://world/sky/sky_driver.gd")
const Ground = preload("res://world/ground.gd")
static var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/crops.json"))
var plots := {}
var picked := {}
var offset := 0.0

# The meadow strip is beyond the 32 m Hearth and south of the wagon
# track, lane and market. Its farthest corner is inside the first lot ring.
const Build = preload("res://world/build_rules.gd")
static func bushes() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 710533
	var sites := {}
	for i in 24:
		var x := -52.5 + 15.0*(i%8) + rng.randf_range(-3.,3.)
		var z := -39.0 - 8.*floori(i/8.) + rng.randf_range(-2.,2.)
		sites["bush_wild-%d"%i] = Vector3(x,Ground.height_at(x,z),z)
	return sites

static func clear_site(pos: Vector3, registry) -> bool:
	var at := Vector2(pos.x,pos.z)
	for deed in Ground.old_deeds:
		if deed.grow(.8).has_point(at):
			return false
	for id in registry.nearby(pos):
		var record: Dictionary = registry.objects.get(id,{})
		if not record.has("piece") or Build.point(record).distance_squared_to(pos)>144.:
			continue
		for box: AABB in Build.bounds(record):
			if Rect2(box.position.x,box.position.z,box.size.x,box.size.z).grow(.8).has_point(at):
				return false
	return true

func now() -> float:
	return Time.get_unix_time_from_system()+offset

func ready(id: String, clock: float) -> bool:
	if not plots.has(id):
		return false
	var plot: Dictionary = plots[id]
	return clock >= float(plot.at)+float(data.crops[plot.crop].days)*DayCycle.CYCLE

func snapshot() -> Dictionary:
	return {"plots":plots.duplicate(true),"picked":picked.duplicate()}

static func valid(state: Variant) -> bool:
	if not state is Dictionary or not state.get("plots") is Dictionary or not state.get("picked") is Dictionary:
		return false
	for id in state.plots:
		var row: Variant = state.plots[id]
		if not row is Dictionary or not data.crops.has(row.get("crop")) or typeof(row.get("at")) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(row.at):
			return false
	for at in state.picked.values():
		if typeof(at) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(at):
			return false
	return true

func restore(state: Dictionary) -> void:
	plots = state.get("plots",{}).duplicate(true)
	picked = state.get("picked",{}).duplicate()

static func seeds(items: Array) -> Array:
	var choices := []
	for item: Dictionary in items:
		if item.kind=="seed" and item.count>0 and data.crops.has(item.id):
			choices.append(item.id)
	return choices

func action(id: String, crop: String, items: Array, clock: float) -> Dictionary:
	if plots.has(id):
		if crop!="" or not ready(id,clock):
			return {}
		return {"verb":"crop_harvested","crop":plots[id].crop}
	if not seeds(items).has(crop):
		return {}
	return {"verb":"crop_planted","crop":crop}

func apply(id: String, plan: Dictionary, items: Array, pile: Dictionary, clock: float) -> void:
	if plan.verb=="crop_planted":
		for item: Dictionary in items:
			if item.kind=="seed" and item.id==plan.crop and item.count>0:
				item.count -= 1
				if item.count==0:
					items.erase(item)
				plots[id] = {"at":clock,"crop":plan.crop}
				return
	elif plan.verb=="crop_harvested" and ready(id,clock):
		var spec: Dictionary = data.crops[plots[id].crop]
		plots.erase(id)
		pile[spec.item] = int(pile.get(spec.item,0))+int(spec.amount)
