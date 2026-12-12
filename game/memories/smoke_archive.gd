extends RefCounted
## Sidecars live inside the world folder so Fresh World moves them with the
## village. An unreadable memory must never prevent the world from loading.
const MAGIC := 0x314D5348 # HSM1, little endian
const HEADER := 12
const HASH_SIZE := 32
const MAX_CARD := 8192
const MAX_PACKED := 2 * 1024 * 1024
const MAX_RAW := 8 * 1024 * 1024
const AUTO := {"embers":"The first firewood", "cabin":"Our first cabin",
	"garden":"A garden of our own", "road":"The lantern road"}

var folder := ""


func _init(directory: String) -> void:
	folder = directory.path_join("smoke")


static func valid_id(id: String) -> bool:
	if AUTO.has(id):
		return true
	var n := id.trim_prefix("manual-")
	return n.length() <= 6 and n.is_valid_int() and int(n) > 0 and id == "manual-%d" % int(n)


static func _hash(data: PackedByteArray) -> PackedByteArray:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish()


static func _card(clip: Dictionary, stamp: String) -> Dictionary:
	var names := []
	for person: Dictionary in clip.people.values():
		names.append(person.name)
	return {"id":clip.id, "title":clip.title, "duration":clip.duration,
		"moment":clip.moment, "participants":names, "stamp":stamp}


static func encode(clip: Dictionary, stamp: String) -> PackedByteArray:
	var raw := var_to_bytes(clip)
	var meta := var_to_bytes(_card(clip, stamp))
	if raw.size() > MAX_RAW or meta.size() > MAX_CARD:
		return PackedByteArray()
	var data := PackedByteArray()
	data.resize(HEADER)
	data.encode_u32(0, MAGIC)
	data.encode_u32(4, meta.size())
	data.encode_u32(8, raw.size())
	data.append_array(meta)
	data.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	if data.size() + HASH_SIZE > MAX_PACKED:
		return PackedByteArray()
	data.append_array(_hash(data))
	return data


static func _metadata(data: PackedByteArray) -> Dictionary:
	if data.size() <= HEADER + HASH_SIZE or data.size() > MAX_PACKED or data.decode_u32(0) != MAGIC:
		return {}
	var split := HEADER + data.decode_u32(4)
	if split > MAX_CARD + HEADER or split >= data.size() - HASH_SIZE or data.decode_u32(8) > MAX_RAW:
		return {}
	if _hash(data.slice(0, -HASH_SIZE)) != data.slice(-HASH_SIZE):
		return {}
	var meta: Variant = bytes_to_var(data.slice(HEADER, split))
	if not meta is Dictionary or not meta.get("id") is String or not valid_id(meta.id):
		return {}
	if not meta.get("title") is String or not meta.get("stamp") is String or not meta.get("participants") is Array:
		return {}
	if not _time(meta.get("moment")) or not _time(meta.get("duration")) or meta.moment > meta.duration:
		return {}
	return meta


static func _time(value: Variant) -> bool:
	return (value is float or value is int) and value >= 0.0 and value <= 64.0


static func _coords(p: Variant) -> bool:
	if not p is Array or p.size() < 3:
		return false
	for axis in 3:
		if not (p[axis] is float or p[axis] is int) or not is_finite(float(p[axis])):
			return false
	return true


static func _valid(clip: Dictionary) -> bool:
	if not _coords(clip.get("focus")) or not clip.get("people") is Dictionary or clip.people.size() > 64:
		return false
	for key in clip.people:
		var person: Variant = clip.people[key]
		if not key is String or not person is Dictionary or not person.get("name") is String or not person.get("color") is String or not person.get("look") is Dictionary:
			return false
	if not clip.get("frames") is Array or clip.frames.is_empty() or clip.frames.size() > 1300:
		return false
	var last := -1.0
	for row in clip.frames:
		if not row is Array or row.size() != 2 or not _time(row[0]) or row[0] < last or row[0] > clip.duration + .001 or not row[1] is Dictionary or row[1].size() > 8:
			return false
		last = row[0]
		for key in row[1]:
			var p: Variant = row[1][key]
			if not clip.people.has(key) or not _coords(p) or p.size() != 7:
				return false
			if not (p[3] is float or p[3] is int) or not (p[5] is float or p[5] is int) or not is_finite(p[3]) or not is_finite(p[5]) or not p[4] is String or not p[6] is String:
				return false
	if not clip.get("events") is Array or clip.events.size() > 512:
		return false
	for event in clip.events:
		if not event is Dictionary or not _time(event.get("t")) or not _coords(event.get("pos")) or not event.get("verb") is String or not event.get("actor") is String or not event.get("target") is String:
			return false
	return true


static func decode(data: PackedByteArray) -> Dictionary:
	var meta := _metadata(data)
	if meta.is_empty():
		return {}
	var raw := data.slice(HEADER + data.decode_u32(4), -HASH_SIZE).decompress(data.decode_u32(8), FileAccess.COMPRESSION_ZSTD)
	if raw.size() != data.decode_u32(8):
		return {}
	# Object deserialization is disabled for disk and network data.
	var clip: Variant = bytes_to_var(raw)
	if not clip is Dictionary or clip.get("id") != meta.id or clip.get("title") != meta.title or clip.get("duration") != meta.duration or clip.get("moment") != meta.moment:
		return {}
	return clip if _valid(clip) else {}


func read(id: String) -> PackedByteArray:
	if not valid_id(id):
		return PackedByteArray()
	var file := FileAccess.open(folder.path_join(id + ".smoke"), FileAccess.READ)
	if not file or file.get_length() > MAX_PACKED:
		return PackedByteArray()
	return file.get_buffer(file.get_length())


func cards() -> Array:
	var entries := []
	if DirAccess.dir_exists_absolute(folder):
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".smoke"):
				var id := file.get_basename()
				var meta := _metadata(read(id))
				if meta.get("id") == id:
					meta.recording = false
					entries.append(meta)
	entries.sort_custom(func(a,b): return a.stamp > b.stamp)
	return entries


func store_clip(clip: Dictionary, stamp: String) -> Dictionary:
	if not valid_id(clip.id):
		return {}
	if not _valid(clip):
		push_warning("Invalid smoke memory %s (%d samples, %d events)" % [clip.id, clip.frames.size(), clip.events.size()])
		return {}
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return {}
	var data := encode(clip, stamp)
	if data.is_empty():
		return {}
	var path := folder.path_join(clip.id + ".smoke")
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		return {}
	var written := file.store_buffer(data)
	file.flush()
	var ok := written and file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		return {}
	return _card(clip, stamp)
