extends RefCounted
## The host evaluates committed world actions. Clients receive a snapshot and speech.
const Home = preload("res://world/evening/homestead.gd")
const Events = preload("res://persistence/event_log.gd")
const Garden = preload("res://world/evening/garden_enclosure.gd")
const Morning = preload("res://world/evening/village_morning.gd")
const CHAIN_FILE := "res://world/data/chains/bramble.json"
static var chain: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHAIN_FILE))
static var requests := load_requests()
var data := fresh()
var rows: Array = []
var speech: Array = []

static func load_requests() -> Dictionary:
	var catalog := {}
	var dir := "res://world/data/requests/"
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			var entry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + file))
			catalog[entry.id] = entry
	return catalog

static func valid_catalog() -> bool:
	var ids := {}
	for m: Dictionary in chain.missions:
		if ids.has(m.id) or m.condition not in ["gather","enclosed_cabin","fenced_bed","lantern_road"] or not chain.items.has(m.reward) or m.accept.is_empty() or m.done.is_empty():
			return false
		ids[m.id] = true
	for q: Dictionary in requests.values():
		if q.condition not in ["gather","place"] or not chain.items.has(q.reward) or q.amount < 1:
			return false
	return not ids.is_empty() and not requests.is_empty()

static func fresh() -> Dictionary:
	return {"schema_version":4, "index":-1, "amount":0, "goal":0, "flags":{}, "people":{},
		"family_items":{}, "board":{}, "new_parts":{}, "lit":[], "spawn":[],
		"first_wood":"", "lamplighter":"", "last_progress":0.0, "idle":{}, "hinted":false, "half":false,"town":Morning.fresh()}

static func valid(value: Variant) -> bool:
	if not value is Dictionary or not Morning.valid(value.get("town")):
		return false
	var base := fresh()
	for key in base:
		if not value.has(key):
			return false
		if typeof(base[key]) in [TYPE_INT, TYPE_FLOAT]:
			if typeof(value[key]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value[key])):
				return false
		elif typeof(value[key]) != typeof(base[key]):
			return false
	if value.schema_version != 4 or value.index != floorf(value.index) or value.index < -1 or value.index > chain.missions.size() or value.amount < 0 or value.goal < value.amount:
		return false
	for key in ["spawn"]:
		if value[key].is_empty():
			continue
		if value[key].size() != (3 if key == "spawn" else 2):
			return false
		for n: Variant in value[key]:
			if typeof(n) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(n)):
				return false
	var sites: Variant = value.get("fixture_positions",{})
	if not sites is Dictionary:
		return false
	for pair: Variant in sites.values():
		if not pair is Array or pair.size() != 2:
			return false
		for coordinate: Variant in pair:
			if typeof(coordinate) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(coordinate)):
				return false
	for flag: String in ["bright_fire","shared_spawn","garden_fenced","wagon_arrived","duet_at"]:
		if value.flags.has(flag) and (typeof(value.flags[flag]) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value.flags[flag]))):
			return false
	for field in ["family_items","new_parts","idle"]:
		for id in value[field]:
			if not id is String:
				return false
	for id in value.family_items:
		if not chain.items.has(id) or typeof(value.family_items[id]) not in [TYPE_INT,TYPE_FLOAT]:
			return false
	for person: Variant in value.people.values():
		if not person is Dictionary or not person.get("completed") is Array or not person.get("items") is Dictionary:
			return false
		for id in person.items:
			if not chain.items.has(id) or typeof(person.items[id]) not in [TYPE_INT,TYPE_FLOAT]:
				return false
	for id in value.board:
		if not requests.has(id) or not value.board[id] is Dictionary or not value.board[id].get("done") is bool or typeof(value.board[id].get("amount")) not in [TYPE_INT,TYPE_FLOAT]:
			return false
	return true

func mission() -> Dictionary:
	var i := int(data.index)
	return chain.missions[i] if i >= 0 and i < chain.missions.size() else {}

func configure_sites(registry) -> bool:
	registry.fixture_stage = int(data.index)
	var desired: Dictionary = chain.positions.duplicate(true)
	for i in chain.road.size():
		desired["road-%d"%i] = chain.road[i]
	var saved: Dictionary = data.get("fixture_positions",{}).duplicate(true)
	var layout: Dictionary = registry.Fixtures.resolve(registry,desired,saved)
	registry.fixture_positions = layout
	data.fixture_positions = layout
	return layout.size() == desired.size()

func sites_ready() -> bool:
	return not data.has("fixture_positions") or data.fixture_positions.size() == chain.positions.size()+chain.road.size()

func position_of(id: String) -> Array:
	return data.get("fixture_positions",chain.positions).get(id,[])

func road() -> Array:
	if not data.has("fixture_positions"):
		return chain.road
	var out := []
	for i in chain.road.size():
		out.append(data.fixture_positions["road-%d"%i])
	return out

func recheck(registry, actor: String, roster: Array, now: float, pos: Array, sector: int) -> void:
	if int(data.index) in [1,2,3]:
		apply({"verb":"mission_check","actor":actor,"target":"","pos":pos,"details":{"sector":sector}},registry,roster,now)

func arrived(id: String) -> Dictionary:
	if not data.people.has(id):
		data.people[id] = {"completed":[], "items":data.family_items.duplicate(), "last_talk":0}
	return data.people[id]

func _say(speaker: String, lines: Array, facts := {}) -> void:
	for line: String in lines:
		var rendered := line.format(facts)
		if "{" not in rendered:
			var entry := {"speaker":speaker,"text":rendered}
			if "{name}" in line and facts.has("name"):
				entry.addressee = facts.name
				entry.color = facts.get("color","")
			speech.append(entry)

func _log(actor: String, verb: String, target: String, pos: Array, sector: int, info := {}) -> void:
	var details := {"chain":chain.id, "sector":sector}
	details.merge(info)
	rows.append(Events.row(actor, verb, target, pos, details))

# Keep the shared objective in the existing save and network snapshot.
# Anyone at the fire can turn it in, including a guest who joined later.
func wood_ready() -> bool:
	return data.index == 0 and data.goal > 0 and data.amount == data.goal

func board_available() -> bool:
	return data.town.welcomed or not data.board.is_empty()

func talk(speaker: String, actor: String, label: String, roster: Array, pos: Array, sector: int, now: float, request := "", registry = null) -> void:
	var person := arrived(actor)
	if speaker == "board":
		if requests.has(request) and not data.board.has(request):
			data.board[request] = {"amount":0,"done":false}
			_log(actor,"mission_accepted",request,pos,sector,{"board":true})
		return
	if speaker != "bramble" and (speaker != "clem" or not data.flags.has("wagon_arrived")):
		return
	var today := int(Time.get_unix_time_from_system())
	var last := int(person.get("last_talk",0))
	person.last_talk = today
	if speaker == "bramble" and data.index == -1:
		_say(speaker,chain.arrival,{"name":label})
		_accept(0,actor,roster,pos,sector,now)
	elif speaker == "bramble" and wood_ready():
		_finish(actor,roster,pos,sector,now)
		if registry:
			recheck(registry,actor,roster,now,pos,sector)
	elif speaker == "bramble" and last == 0 and not data.flags.has("welcomed_second"):
		data.flags.welcomed_second = true
		_say(speaker,[chain.second])
	elif speaker == "bramble" and last > 0 and today-last >= 2*86400:
		_say(speaker,[chain.returning])
	else:
		var lines: Array = chain.idle[speaker]
		var index := (int(data.idle.get(speaker,-1))+1) % lines.size()
		data.idle[speaker] = index
		_say(speaker,[lines[index]])

func _accept(index: int, actor: String, roster: Array, pos: Array, sector: int, now: float) -> void:
	data.index = index
	data.erase("feedback")
	data.erase("roof_stalled")
	data.erase("roof_reminded")
	data.amount = 0
	data.last_progress = now
	data.hinted = false
	data.half = false
	data.new_parts.clear()
	var m := mission()
	match m.condition:
		"gather":
			data.goal = mini(int(m.cap),int(m.base)+roundi(float(m.extra_per_three)*(roster.size()-1)/3.0))
		"enclosed_cabin": data.goal = 7
		"fenced_bed": data.goal = 1
		"lantern_road": data.goal = chain.road.size()
	if m.has("accept_scaled") and data.goal != int(m.base):
		_say("bramble",m.accept_scaled,{"goal":str(data.goal)})
	else:
		_say("bramble",m.accept)
	_log(actor,"mission_accepted",m.id,pos,sector,{"goal":data.goal})

func _award(item: String) -> void:
	data.family_items[item] = int(data.family_items.get(item,0)) + 1
	for person: Dictionary in data.people.values():
		person.items[item] = int(person.items.get(item,0)) + 1

# Personal replay completion hook for a future replay UI. This cannot touch
# village flags, the stockpile, the scene clock, or another player's rewards.
func finish_personal_replay(actor: String, id: String) -> bool:
	var person := arrived(actor)
	for i in mini(int(data.index),chain.missions.size()):
		var m: Dictionary = chain.missions[i]
		if m.id == id and id not in person.completed:
			person.completed.append(id)
			person.items[m.reward] = int(person.items.get(m.reward,0))+1
			return true
	return false

func apply(event: Dictionary, registry, roster: Array, now: float) -> void:
	var verb: String = event.verb
	if verb not in ["tree_felled","rock_mined","item_picked_up","piece_placed","piece_removed","mission_check","lantern_missed"]:
		return
	for id: String in roster:
		arrived(id)
	var info: Dictionary = event.details
	for id: String in data.board:
		var receipt: Dictionary = data.board[id]
		if receipt.done:
			continue
		var q: Dictionary = requests[id]
		var earned := 0
		if q.condition == "gather" and info.get("material") == q.material:
			earned = int(info.amount)
		elif q.condition == "place" and verb == "piece_placed" and info.get("piece") == q.piece:
			if Vector2(event.pos[0],event.pos[2]).length() <= float(q.radius):
				earned = 1
		if earned:
			receipt.amount = mini(int(q.amount),int(receipt.amount)+earned)
			_log(event.actor,"mission_progress",id,event.pos,info.sector,{"board":true,"amount":receipt.amount})
			if receipt.amount >= q.amount:
				receipt.done = true
				_award(q.reward)
				_log(event.actor,"request_completed",id,event.pos,info.sector,{"reward":q.reward})
	var m := mission()
	if m.is_empty():
		return
	var progress := int(data.amount)
	var goal := int(data.goal)
	var facts := {}
	var report := {}
	match m.condition:
		"gather":
			if wood_ready() or info.get("material") != m.material:
				return
			progress = mini(goal,progress+int(info.amount))
			if data.first_wood == "":
				data.first_wood = event.actor
				facts.first_wood = event.actor
		"enclosed_cabin":
			if verb not in ["piece_placed","piece_removed","mission_check"]:
				return
			report = Home.footprint(registry)
			progress = report.amount
			goal = report.goal
			var previous: Dictionary = data.get("feedback",{})
			if report.floors > 0 and report.roof < report.floors and (report.roof > 0 or report.walls == report.perimeter):
				if not data.has("roof_stalled") or report.roof != previous.get("roof",-1):
					data.roof_stalled = now
			else:
				data.erase("roof_stalled")
			if not report.spawn.is_empty():
				data.spawn = report.spawn
		"fenced_bed":
			if verb not in ["piece_placed","piece_removed","mission_check"]:
				return
			report = Garden.check(registry)
			if report.bed and not data.get("bed_praised",false):
				data.bed_praised = true
				_say("bramble",[m.bed_placed])
			# Nick 2026-12-10: the mission is the bed. Fences and gates are the
			# family's own choice, so only a missing bed is reported.
			report = {"bed":report.bed,"spots":[],"reasons":[] if report.bed else ["Build a garden bed inside the village."]}
			goal = 1
			progress = int(report.bed)
		"lantern_road":
			if verb != "mission_check" and info.get("piece") not in ["lantern","hanging_lantern"]:
				return
			var markers := road()
			var off_marker := -1
			if verb in ["piece_placed","lantern_missed"]:
				var at := Home.Build.point(event)
				if Home.marker_index(at,markers,chain.marker_radius) >= 0:
					if verb == "piece_placed":
						data.new_parts[event.target] = true
				else:
					var nearest := INF
					for i in markers.size():
						var distance := at.distance_squared_to(Home.point(markers[i]))
						if distance < nearest:
							nearest = distance
							off_marker = i
			elif verb == "piece_removed":
				data.new_parts.erase(event.target)
			data.lit = Home.lit_markers(registry,markers,chain.marker_radius,data.new_parts)
			progress = data.lit.size()
			var spots := []
			for i in markers.size():
				if not data.lit.has(i):
					spots.append(Home.spot("lantern",Home.point(markers[i]),str(i+1)))
			var reasons := []
			if not spots.is_empty():
				if off_marker >= 0 and not data.lit.has(off_marker):
					reasons.append("Lantern %d of %d: not close enough. Place it within %d m of the marker." % [off_marker+1,goal,chain.marker_radius])
				else:
					reasons.append("Place a lantern within %d m of marker %s." % [chain.marker_radius,spots[0].side])
			report = {"reasons":reasons,"spots":spots}
			if progress == goal and verb == "piece_placed":
				data.lamplighter = event.actor
				facts.lamplighter = event.actor
	var changed: bool = report != data.get("feedback",{})
	if not report.is_empty():
		data.feedback = report
		if not report.reasons.is_empty():
			SessionLog.sink.write_line("INFO","Mission check %s actor=%s target=%s: %s" % [m.id,event.actor,event.target," ".join(report.reasons)])
			facts.reasons = report.reasons
	if progress == int(data.amount) and goal == int(data.goal) and not changed and progress != goal:
		return
	data.amount = progress
	data.goal = goal
	data.last_progress = now
	facts.merge({"amount":progress,"goal":goal})
	_log(event.actor,"mission_progress",m.id,event.pos,info.sector,facts)
	if progress < goal and progress*2 >= goal and not data.half and m.has("half"):
		data.half = true
		_say("bramble",[m.half])
	if progress < goal or wood_ready():
		return
	_finish(event.actor,roster,event.pos,info.sector,now)
	recheck(registry,event.actor,roster,now,event.pos,info.sector)

func _finish(actor: String, roster: Array, pos: Array, sector: int, now: float) -> void:
	var m := mission()
	data.flags[m.unlock] = now
	for id: String in roster:
		arrived(id).completed.append(m.id)
	_award(m.reward)
	_say("bramble",m.done)
	_log(actor,"mission_completed",m.id,pos,sector,{"reward":m.reward,"unlock":m.unlock})
	var next := int(data.index)+1
	if next < chain.missions.size():
		_accept(next,actor,roster,pos,sector,now)
	else:
		data.index = next
		data.new_parts.clear()
		data.flags.clem_present = true
		data.flags.duet_at = now + float(chain.scene.seat_seconds)
		_log(actor,"scene_played",chain.scene.id,pos,sector,{"first_wood":data.first_wood,"lamplighter":data.lamplighter})

func tick(now: float) -> void:
	if wood_ready():
		return
	var m := mission()
	if m.has("roof_hint") and data.has("roof_stalled") and not data.get("roof_reminded",false) and now-float(data.roof_stalled) >= float(m.roof_hint_seconds):
		data.roof_reminded = true
		_say("bramble",[m.roof_hint])
	elif m.has("hint_seconds") and not data.hinted and now-data.last_progress >= float(m.hint_seconds):
		data.hinted = true
		_say("bramble",[m.hint])
