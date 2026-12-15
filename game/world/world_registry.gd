extends RefCounted
## Resolves authored content and sparse player edits. All records use JSON-compatible values.
const ROOT := "res://world/data"
const CELL_METRES := 32
const KINDS := ["pine", "boulder", "campfire", "crate", "fallen_stick", "loose_stone", "building", "critter_loot"]
const FIELDS := ["kind", "pos", "yaw", "scale", "variant","piece","level","open","builder","paid","up","supports","span","rise","loot"]
const VERBS := {"add": "object_added", "change": "object_changed", "remove": "object_removed"}
const Events = preload("res://persistence/event_log.gd")
const CritterData = preload("res://world/critter_data.gd")
const Areas = preload("res://world/world_areas.gd")

const Fixtures = preload("res://world/fixture_sites.gd")
var fixture_positions := {}
var fixture_stage := -1
var town := {}
var objects := {}       # Stable ID -> resolved placement, including its sector number.
var changes := {}       # Sparse player layer, including dormant edits.
var drop_ops: Array = [] # Ordered host-authored layer sent on admission.
var critter_zones: Array = []
var critter_loot_tables := {}
var failure := ""
var _spatial := {}
const Build = preload("res://world/build_rules.gd")

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / 6), floori(p.z / 6))

func _index(id: String, r: Dictionary, adding: bool) -> void:
	var cell := _cell(Build.point(r))
	if adding:
		if not _spatial.has(cell):
			_spatial[cell] = {}
		_spatial[cell][id] = true
	elif _spatial.has(cell):
		_spatial[cell].erase(id)

func _reindex() -> void:
	_spatial.clear()
	for id: String in objects:
		_index(id,objects[id],true)

func nearby(p: Vector3) -> Array:
	var ids := []
	var cell := _cell(p)
	for x in range(-1,2):
		for z in range(-1,2):
			var bucket: Dictionary = _spatial.get(cell+Vector2i(x,z),{})
			ids.append_array(bucket.keys())
	return ids

var _cells := {}
var _authored := {}     # Base + drops, before player changes.


static func cell_at(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL_METRES + 0.5), floori(point.z / CELL_METRES + 0.5))


func sector_at(point: Vector3) -> Dictionary:
	var sector: Dictionary = _cells.get(cell_at(point), {})
	if not sector.is_empty() and Areas.inside(point):
		return {"number":sector.number,"name":Areas.whisperwood.name}
	return sector


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _integer(value: Variant) -> bool:
	return _number(value) and value == floorf(value)


static func _valid_id(id: Variant) -> bool:
	if not id is String or id.is_empty() or id.length() > 80:
		return false
	for c in id:
		if c not in "abcdefghijklmnopqrstuvwxyz0123456789-_":
			return false
	return true


static func _fields_ok(fields: Variant, full: bool) -> bool:
	if not fields is Dictionary or fields.is_empty() or (full and not fields.has_all(["kind", "pos"])):
		return false
	for key in fields:
		var value: Variant = fields[key]
		match key:
			"kind":
				if value not in KINDS:
					return false
			"pos":
				if not value is Array or value.size() != 3 or not value.all(_number):
					return false
			"yaw":
				if not _number(value):
					return false
			"scale":
				if not _number(value) or value <= 0:
					return false
			"piece":
				if not value is String or not Build.catalog.pieces.has(value):
					return false
			"span":
				if not _number(value) or value < .25 or value > 2.51:
					return false
			"rise":
				if not _number(value) or absf(value)>8:
					return false
			"up":
				if not value is Array or value.size() != 3 or not value.all(_number):
					return false
				if absf(Vector3(value[0], value[1], value[2]).length_squared() - 1.0) > 0.01 or value[1] < 0.49:
					return false
			"supports":
				if not value is Array or value.size() > 8 or not value.all(_valid_id):
					return false
			"builder":
				if not value is String or value.is_empty() or value.length() > 80:
					return false
			"open":
				if not value is bool:
					return false
			"level":
				if not _integer(value) or value < 0 or value > 1:
					return false
			"paid":
				if not value is Dictionary or value.size() != 2 or not value.has_all(["wood","stone"]):
					return false
				for n in value.values():
					if not _integer(n) or n < 0 or n > 10000:
						return false
			"variant":
				if not _integer(value) or value < 0 or value > 2:
					return false
			"loot":
				if not CritterData.valid_items(value):
					return false
			_:
				return false
	return true


static func valid_edit(edit: Variant) -> bool:
	if not edit is Dictionary:
		return false
	match edit.get("op"):
		"remove":
			return edit.size() == 1
		"add", "change":
			return edit.size() == 2 and _fields_ok(edit.get("fields"), edit.op == "add")
	return false


static func valid_changes(layer: Variant) -> bool:
	if not layer is Dictionary:
		return false
	for id in layer:
		if not _valid_id(id) or not valid_edit(layer[id]):
			return false
	return true


func _bad(message: String) -> bool:
	failure = message
	return false


func _read_layer(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file:
		var json := JSON.new()
		if json.parse(file.get_as_text()) == OK and json.data is Dictionary and json.data.get("format") == 1:
			return json.data
	return {}

func _read_rows(path: String, key: String) -> Array:
	var data := _read_layer(path)
	if data.get(key) is Array:
		return data[key]
	_bad("Could not read %s from %s." % [key, path])
	return []


func _read_grid(rows: Array) -> bool:
	var numbers := {}
	for row in rows:
		if not row is Dictionary or not _integer(row.get("number")) or row.number < 1 or not row.get("name") is String or row.name.strip_edges().is_empty():
			return _bad("Invalid sector number or name.")
		var cell: Variant = row.get("cell")
		if not cell is Array or cell.size() != 2 or not cell.all(_integer):
			return _bad("Invalid grid cell for sector %s." % row.number)
		var key := Vector2i(cell[0], cell[1])
		if _cells.has(key) or numbers.has(int(row.number)):
			return _bad("Repeated sector number or cell at %s." % key)
		numbers[int(row.number)] = true
		_cells[key] = {"number": int(row.number), "name": row.name}
	return not _cells.is_empty() or _bad("The sector grid is empty.")


# Use a fresh registry for each session. Only the host discovers drop files; guests
# receive its operations. Both start from the base shipped in this game version.
func load_layers(root := ROOT, host_drops: Variant = null) -> bool:
	var next := new()
	if not next._read_layers(root, host_drops):
		return _bad(next.failure)
	_cells = next._cells
	_authored = next._authored
	drop_ops = next.drop_ops
	critter_zones = next.critter_zones
	critter_loot_tables = next.critter_loot_tables
	objects = _authored.duplicate()
	changes = {}
	_reindex()
	failure = ""
	return true


func _read_layers(root: String, host_drops: Variant) -> bool:
	var grid := _read_rows(root.path_join("sectors.json"), "sectors")
	if not failure.is_empty() or not _read_grid(grid):
		return false
	var base := _read_rows(root.path_join("clearing.json"), "objects")
	if root==ROOT or FileAccess.file_exists(root.path_join("wilds.json")):
		var wilds := _read_layer(root.path_join("wilds.json"))
		if not wilds.get("objects") is Array or not wilds.get("critter_zones",[]) is Array:
			return _bad("Could not read the wilds layer.")
		base.append_array(wilds.objects)
		critter_zones = wilds.get("critter_zones",[])
		# Keep original sector numbers; outer cells have permanent row-major numbers.
		for z in range(-10,11):
			for x in range(-10,11):
				var cell := Vector2i(x,z)
				if not _cells.has(cell):
					_cells[cell] = {"number":100+(z+10)*21+x+10,"name":"Valley wilds"}
	for row in base:
		if not row is Dictionary:
			return _bad("Invalid base placement.")
		var fields: Dictionary = row.duplicate()
		fields.erase("id")
		if not _apply_authored(row.get("id"), {"op":"add", "fields":fields}):
			return false
	if not failure.is_empty():
		return false
	if host_drops == null:
		var folder := root.path_join("drops")
		if not DirAccess.dir_exists_absolute(folder):
			return _bad("Missing world drop folder: " + folder)
		var names := DirAccess.get_files_at(folder)
		names.sort()
		for name in names:
			if name.get_extension() == "json":
				var path := folder.path_join(name)
				var data := _read_layer(path)
				if not data.get("ops") is Array:
					return _bad("Could not read drop operations from " + path)
				if not _apply_drop(data.ops) or not _read_critter_loot(data.get("loot",{})):
					return _bad("%s: %s" % [name, failure])
	elif not host_drops is Array or not _apply_drop(host_drops):
		return false
	return true


func _read_critter_loot(tables: Variant) -> bool:
	if not tables is Dictionary:
		return _bad("Expected critter loot tables.")
	for species: Variant in tables:
		if not CritterData.rules.species.has(species) or not CritterData.valid_items(tables[species]):
			return _bad("Invalid loot for critter '%s'." % str(species))
		critter_loot_tables[species] = tables[species]
	return true


func _apply_drop(ops: Array) -> bool:
	for operation in ops:
		if not operation is Dictionary:
			return _bad("Expected a drop operation.")
		var edit: Dictionary = operation.duplicate()
		edit.erase("id")
		if not _apply_authored(operation.get("id"), edit):
			return false
		drop_ops.append(operation)
	return true


func _apply_authored(id: Variant, edit: Dictionary) -> bool:
	var after: Variant = _resolve(_authored, id, edit)
	if after == null:
		return _bad("Invalid placement or operation for '%s'." % str(id))
	if not after.is_empty() and after.kind != "building":
		var p := Build.point(after)
		after.pos = [p.x,Build.Ground.height_at(p.x,p.z),p.z]
	_put(_authored, id, after)
	return true


# A null result means invalid, an empty record means removal.
func _resolve(table: Dictionary, id: Variant, edit: Dictionary) -> Variant:
	if not _valid_id(id) or not valid_edit(edit):
		return null
	if (edit.op == "add") == table.has(id):
		return null
	if edit.op == "remove":
		return {}
	var record: Dictionary = table.get(id, {"yaw":0.0, "scale":1.0, "variant":0}).duplicate()
	record.merge(edit.fields, true)
	if (record.kind == "critter_loot") != record.has("loot"):
		return null
	if record.kind == "building" and not record.has_all(["piece","level","paid","builder","open"]):
		return null
	if record.has("span") != record.has("rise") or (record.has("span") and record.get("piece") not in Build.RAILS):
		return null
	var pos: Array = record.pos
	var sector := sector_at(Vector3(pos[0], pos[1], pos[2]))
	if sector.is_empty():
		return null
	record.sector = sector.number
	return record


static func _put(table: Dictionary, id: String, record: Dictionary) -> void:
	if record.is_empty():
		table.erase(id)
	else:
		table[id] = record


func restore(layer: Dictionary) -> bool:
	if not valid_changes(layer):
		return _bad("Invalid player world layer.")
	var resolved := _authored.duplicate()
	for id in layer:
		var edit: Dictionary = layer[id]
		if edit.op == "add":
			resolved.erase(id) # A player-authored placement wins a later ID collision.
		elif not resolved.has(id):
			continue # Retain tombstones and patches if a later DM drop retires an ID.
		var after: Variant = _resolve(resolved, id, edit)
		if after == null:
			return _bad("Cannot resolve saved object '%s' on this map." % id)
		_put(resolved, id, after)
	# F8 06. Both the host and guests resolve the starter crate after old
	# builds have loaded. An authored move, player structure or settlement wins.
	const CRATE := "stockpile-01"
	if resolved.has(CRATE) and not layer.has(CRATE) and Vector2(resolved[CRATE].pos[0],resolved[CRATE].pos[2]).is_equal_approx(Vector2(2.65,.3)):
		var site := Vector3(8.84,Build.Ground.height_at(8.84,-.17),-.17)
		var clear := true
		var footprint := Rect2(site.x-.9,site.z-.9,1.8,1.8)
		for id: String in layer:
			var row: Dictionary = resolved.get(id,{})
			if row.get("kind") == "building" and preload("res://world/evening/village_morning.gd").intersects(Build.bounds(row),footprint):
				clear = false
				break
		if clear:
			var crate = _resolve(resolved,CRATE,{"op":"change","fields":{"pos":[site.x,site.y,site.z]}})
			if crate != null:
				_put(resolved,CRATE,crate)
	objects = resolved
	_reindex()
	changes = layer.duplicate(true)
	failure = ""
	return true


# Prepare without mutating state. NetTransport writes this exact row before applying
# it locally and delivering it reliably to the guests.
func event_for(actor: String, id: String, edit: Dictionary) -> Dictionary:
	var after: Variant = _resolve(objects, id, edit)
	if after == null or after == objects.get(id):
		return {}
	var location: Dictionary = objects[id] if after.is_empty() else after
	return Events.row(actor, VERBS[edit.op], id, location.pos, {"sector":location.sector, "object":after})


func apply_event(event: Dictionary) -> void:
	if event.details.has("segments"):
		for segment: Dictionary in event.details.segments:
			apply_event(segment)
		return
	var id: String = event.target
	var after: Dictionary = event.details.object
	if objects.has(id):
		_index(id,objects[id],false)
	_put(objects, id, after)
	if not after.is_empty():
		_index(id,after,true)
	var base: Dictionary = _authored.get(id, {})
	if after == base:
		changes.erase(id)
	elif after.is_empty():
		changes[id] = {"op":"remove"}
	else:
		var fields := {}
		for key in FIELDS:
			if after.has(key) and after[key] != base.get(key):
				fields[key] = after[key]
		changes[id] = {"op":"add" if base.is_empty() else "change", "fields":fields}
