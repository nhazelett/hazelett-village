extends RefCounted

const Slots = preload("res://network/player_slots.gd")
const Events = preload("res://persistence/event_log.gd")
const Movement = preload("res://world/movement.gd")
const Registry = preload("res://world/world_registry.gd")
const Gathering = preload("res://world/gathering.gd")
const Evening = preload("res://world/evening/first_evening.gd")
const CombatWorld = preload("res://world/combat_world.gd")
const CritterSave = preload("res://world/critter_save.gd")
const Gear = preload("res://world/gear.gd")
const VERSION := 19
const WORLD := "hazelett"
const DIRECTORY := "user://worlds/hazelett"
const INTERVAL_MS := 60000

var directory: String
var failure := ""
var archived_path := ""
var players: Dictionary = {}
var terrain_pins := {}
var object_changes: Dictionary = {}
var gathering := Gathering.new()
var evening := Evening.new()
var created_at := ""
var events := Events.new()
var combat := CombatWorld.new()
var critters := {}
var _previous := "" # Exact validated primary. Never back up a corrupt or unsupported file.


func _init(folder := DIRECTORY) -> void:
	directory = ProjectSettings.globalize_path(folder)


func _report(action: String, result: String, bytes: int, start: int, level := "INFO") -> void:
	SessionLog.sink.write_line(level, "World %s %s bytes=%d elapsed_ms=%.3f" %
		[action, result, bytes, (Time.get_ticks_usec() - start) / 1000.0])


func _refuse(message: String, bytes: int, start: int) -> bool:
	failure = message
	_report("load", message, bytes, start, "ERROR")
	return false


static func _valid_slot(value: Variant) -> bool:
	return _number(value) and value == int(value) and Slots.contains_slot(int(value))


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


# v1 seat records have no Steam account information. Preserve their original keys.
static func migrate(from_version: int, document: Dictionary) -> Dictionary:
	if from_version < 1 or from_version > VERSION:
		return {}
	if from_version < 3:
		document["object_changes"] = {}
	if from_version < 4:
		document["gathering"] = Gathering.new().snapshot()
	if from_version < 8:
		document["missions"] = Evening.fresh()
	if from_version == 8 and document.get("missions") is Dictionary:
		var story: Dictionary = document.missions
		story.erase("patch")
		if story.get("fixture_positions") is Dictionary:
			story.fixture_positions.erase("garden")
		if story.get("index") == 2:
			story.erase("feedback")
			story.amount = 0
			story.goal = 3
	if from_version < 10 and document.get("missions") is Dictionary:
		document.missions["town"] = Evening.Morning.fresh()
	if from_version<11 and Registry.valid_changes(document.get("object_changes")):
		document.terrain_pins = Movement.Ground.legacy_pins(document.object_changes)
	if from_version<13 and Registry.valid_changes(document.get("object_changes")) and document.get("terrain_pins",{}) is Dictionary:
		var preserved: Dictionary = document.get("terrain_pins",{})
		Movement.Ground.preserve_foundations(preserved,document.object_changes)
		document.terrain_pins = preserved
	if from_version < 14:
		document.combat = CombatWorld.new().snapshot()
	if from_version < 15:
		document.critters = {}
	if from_version<16 and document.get("combat") is Dictionary:
		document.combat.lit = {}
	if from_version<17 and document.get("gathering") is Dictionary and not document.gathering.has("farm"):
		document.gathering.farm = {"plots":{},"picked":{}}
	if from_version < 18 and document.get("players") is Dictionary:
		for player in document.players.values():
			if player is Dictionary:
				if not player.has("gear"):
					player.gear = Gear.starter()
	if from_version < 19 and document.get("missions") is Dictionary and document.missions.get("town") is Dictionary:
		var town: Dictionary = document.missions.town
		if not town.has("story_gates"):
			town.story_gates = false
	document["schema_version"] = VERSION
	return document



func _read(path: String) -> Dictionary:
	var result := {"data": {}, "text": "", "bytes": 0, "error": "", "newer": false, "source_version": 0}
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		result.error = error_string(FileAccess.get_open_error())
		return result
	result.bytes = file.get_length()
	var raw := file.get_buffer(result.bytes)
	file.close()
	if raw.size() != result.bytes:
		result.error = "incomplete read"
		return result
	result.text = raw.get_string_from_utf8()
	var parser := JSON.new()
	if parser.parse(result.text) != OK or not parser.data is Dictionary:
		result.error = "invalid world JSON"
		return result
	var data: Dictionary = parser.data
	var version: Variant = data.get("schema_version")
	if not _number(version) or floorf(float(version)) != float(version):
		result.error = "invalid schema_version"
		return result
	if version > VERSION:
		result.newer = true
		result.error = "Save schema %s is newer than supported schema %d. Update the game to open this world." % [version, VERSION]
		return result
	result.source_version = int(version)
	data = migrate(int(version), data)
	if data.get("world") != WORLD or not data.get("players") is Dictionary or not data.get("created_at") is String or not data.get("last_saved_at") is String:
		result.error = "unsupported or incomplete world record"
		return result
	if data.created_at.is_empty() or data.last_saved_at.is_empty():
		result.error = "missing world timestamps"
		return result
	for id in data.players:
		var record: Variant = data.players[id]
		if not record is Dictionary or not record.get("name") is String or not _valid_slot(record.get("slot")) or not record.get("color") is String:
			result.error = "invalid player record for %s" % id
			return result
		var gear: Variant = record.get("gear", Gear.starter())
		if not gear is Dictionary or gear.get("kind") not in ["sword","hammer"] or not gear.get("pick") is Dictionary or not Gear.valid_pick(gear.pick) or not gear.get("hits") is Dictionary:
			result.error = "invalid gear for %s" % id
			return result
		gear.pick = Gear.normalize(gear.pick)
		for kind in ["sword", "hammer"]:
			var hits: Variant = gear.hits.get(kind)
			if not _number(hits) or hits < 0 or int(hits) != hits:
				result.error = "invalid mastery for %s" % id
				return result
	if not Registry.valid_changes(data.get("object_changes")):
		result.error = "invalid player world layer"
		return result
	if not data.get("terrain_pins",{}) is Dictionary or not data.get("terrain_pins",{}).values().all(_number):
		result.error = "invalid terrain vertices"
		return result
	if not Evening.valid(data.get("missions")):
		result.error = "invalid first evening layer"
		return result
	if not Gathering.valid(data.get("gathering")):
		result.error = "invalid gathering layer"
		return result
	if not CombatWorld.valid(data.get("combat")):
		result.error = "invalid player combat layer"
		return result
	CritterSave.fit_old_health(data.get("critters"))
	if not CritterSave.valid(data.get("critters")):
		result.error = "invalid wild critter layer"
		return result
	if int(version)<13:
		Evening.Morning.grow_claims(data.missions.town)
	result.data = data
	return result


## Only called after the transport and exclusive local host lease are acquired.
## Rename the entire directory in one operation, including unrecognized files.
func archive_current(stamp := "") -> bool:
	if not DirAccess.dir_exists_absolute(directory):
		if FileAccess.file_exists(directory):
			failure = "The world path is not a folder."
			return false
		return true
	if stamp.is_empty():
		stamp = Time.get_datetime_string_from_system().replace(":","-")
	var backups := directory.get_base_dir().path_join("backups")
	if FileAccess.file_exists(backups):
		failure = "Cannot back up your world because worlds/backups is occupied by a file."
		return false
	var err := DirAccess.make_dir_recursive_absolute(backups)
	var base := backups.path_join(directory.get_file()+"-"+stamp)
	var dest := base
	var suffix := 1
	while FileAccess.file_exists(dest) or DirAccess.dir_exists_absolute(dest):
		dest = base+"-"+str(suffix)
		suffix += 1
	if err == OK:
		err = DirAccess.rename_absolute(directory,dest)
	if err != OK:
		failure = "Could not back up your world: "+error_string(err)
		return false
	archived_path = dest
	SessionLog.sink.write_line("INFO","Previous world moved to "+dest)
	return true

func open_world() -> bool:
	var start := Time.get_ticks_usec()
	var err := DirAccess.make_dir_recursive_absolute(directory)
	if err != OK:
		return _refuse("Cannot open world directory: " + error_string(err), 0, start)
	var bad: Array[String] = []
	var source := ""
	var source_version := VERSION
	var bytes := 0
	for name in ["world.json", "world.json.bak"]:
		var path := directory.path_join(name)
		if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path) and not DirAccess.get_files_at(directory).has(name):
			continue
		var candidate := _read(path)
		bytes = candidate.bytes
		if candidate.newer:
			return _refuse("%s: %s" % [name, candidate.error], bytes, start)
		if not candidate.error.is_empty():
			_report("load", "%s failed: %s" % [name, candidate.error], bytes, start, "ERROR")
			bad.append(path)
			continue
		source = name
		source_version = candidate.source_version
		combat.restore(candidate.data.combat)
		terrain_pins = candidate.data.get("terrain_pins",{})
		object_changes = candidate.data.object_changes
		critters = candidate.data.critters
		gathering.restore(candidate.data.gathering)
		evening.data = candidate.data.missions
		players = candidate.data.players
		created_at = candidate.data.created_at
		if name == "world.json":
			_previous = candidate.text
		break
	for path in bad:
		var aside := "%s.bad-%d-%d" % [path, OS.get_process_id(), Time.get_ticks_usec()]
		err = DirAccess.rename_absolute(path, aside)
		if err != OK:
			if source.is_empty():
				return _refuse("Could not preserve %s: %s" % [path, error_string(err)], bytes, start)
			_report("load", "Using backup; could not move unreadable primary: " + error_string(err), bytes, start, "ERROR")
			continue
		SessionLog.sink.write_line("WARN", "Preserved unreadable save at " + aside)
	err = events.open(directory.path_join("events.jsonl"))
	if err != OK:
		return _refuse("Cannot open event log: " + error_string(err), bytes, start)
	if source.is_empty():
		created_at = Events.utc()
		_report("load", "starting fresh", 0, start)
		events.append("world", "world_created", WORLD, null, {})
		if not save("created"):
			failure = "Could not create world.json. See the instance log."
			events.close()
			return false
	else:
		_report("load", "loaded " + source, bytes, start)
		events.append("world", "world_loaded", WORLD, null, {"source": source, "bytes": bytes})
		if source_version < VERSION and not save("migration"):
			failure = "Could not save the upgraded world. See the instance log."
			events.close()
			return false
	return true


func _stage(path: String, content: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	var written := file.store_string(content)
	file.flush()
	var err := file.get_error()
	if not written or file.get_length() != content.to_utf8_buffer().size():
		err = ERR_FILE_CANT_WRITE
	file.close()
	return err


func save(reason: String) -> bool:
	var start := Time.get_ticks_usec()
	var doc := {"schema_version": VERSION, "world": WORLD, "created_at": created_at,
		"last_saved_at": Events.utc(), "players": players, "object_changes": object_changes, "gathering": gathering.snapshot(), "missions": evening.data, "terrain_pins":terrain_pins,"combat":combat.snapshot(),"critters":critters}
	var content := JSON.stringify(doc, "\t", true, true) + "\n"
	var bytes := content.to_utf8_buffer().size()
	var path := directory.path_join("world.json")
	var err := _stage(path + ".tmp", content)
	if err == OK and not _previous.is_empty():
		err = _stage(path + ".bak.tmp", _previous)
		if err == OK:
			err = DirAccess.rename_absolute(path + ".bak.tmp", path + ".bak")
	if err == OK:
		err = DirAccess.rename_absolute(path + ".tmp", path)
	if err != OK:
		_report("save", "%s failed: %s (attempted)" % [reason, error_string(err)], bytes, start, "ERROR")
		return false
	_previous = content
	_report("save", "saved " + reason, bytes, start)
	events.append("world", "world_saved", WORLD, null, {"reason": reason, "bytes": bytes})
	return true


func spawn_pose(id: String, slot: int, registry: Registry = null) -> Vector4:
	var spawn := Movement.spawn_position(slot)
	if evening.data.spawn.size() == 3:
		var home: Array = evening.data.spawn
		spawn = Vector3(home[0],home[1],home[2])
	var facing := atan2(spawn.x, spawn.z)
	if players.has(id):
		var saved: Dictionary = players[id]
		var p: Variant = saved.get("position")
		if p is Array and p.size() == 3 and _number(p[0]) and _number(p[1]) and _number(p[2]) and _number(saved.get("yaw")):
			var point := Vector3(p[0], p[1], p[2])
			if point.is_finite() and absf(point.x) <= Movement.EDGE and absf(point.z) <= Movement.EDGE:
				var floor_y := Movement.Ground.height_at(point.x, point.z) + Movement.HALF_HEIGHT
				if point.y >= floor_y - 0.05 and point.y <= Registry.Build.ceiling_at(registry,point) + Movement.HALF_HEIGHT + Movement.JUMP_HEIGHT + 0.15:
					return Vector4(point.x, point.y, point.z, saved.yaw)
		SessionLog.sink.write_line("WARN", "Invalid saved pose for %s; using campfire spawn." % id)
	return Vector4(spawn.x, spawn.y, spawn.z, facing)
