extends RefCounted
## One host clock, sampled at 20 Hz. Pending moments share immutable history
## entries. Only the public clip has relative times and anonymous cast numbers.

const BEFORE := 30.0
const AFTER := 30.0
const MAX_FRAMES := 1300 # 1,201 at 20 Hz, plus headroom for timing jitter.
const MAX_EVENTS := 512
const MAX_PENDING := 8
const MAX_PEOPLE := 64 # Includes guests who left before the end of the clip.
const FireflyPath = preload("res://wonders/firefly_path.gd")
const StagPath = preload("res://wonders/stag_path.gd")


class Ring:
	var rows: Array = []
	var first := 0
	var capacity: int

	func _init(limit: int) -> void:
		capacity = limit

	func push(row: Array) -> void:
		if rows.size() < capacity:
			rows.append(row)
		else:
			rows[first] = row
			first = (first + 1) % capacity

	func since(start: float) -> Array:
		var result := []
		for i in rows.size():
			var row: Array = rows[(first + i) % rows.size()]
			if row[0] >= start:
				result.append(row)
		return result


var _frames := Ring.new(650)
var _events := Ring.new(256)
var _pending := {}
var _cast := {}
var _last_sample := -INF


func sample(now: float, poses: Dictionary, people: Dictionary) -> void:
	if now <= _last_sample:
		return
	_last_sample = now
	var tracks := {}
	var cast := {}
	for key: String in poses:
		if tracks.size() >= 8:
			break
		if not people.has(key):
			continue
		# Reuse appearance between edits. Retain only the public card fields.
		var person: Dictionary = people[key]
		var card: Dictionary = _cast.get(key, {})
		var pick: Dictionary = person.get("pick", {})
		if card.is_empty() or card.name != person.name or card.color != person.color or card.look != person.look or card.pick != pick:
			card = {"name":person.name, "color":person.color, "look":person.look.duplicate(true), "pick":pick.duplicate()}
		cast[key] = card
		tracks[key] = poses[key].duplicate()
	_cast = cast
	var frame := [now, tracks, cast]
	_frames.push(frame)
	for pending: Dictionary in _pending.values():
		if now <= pending.at + AFTER and pending.frames.size() < MAX_FRAMES:
			pending.frames.append(frame)


# Some gameplay events target player accounts. Only carry over known world IDs.
static func _world_target(verb: String, target: String) -> String:
	match verb:
		"wonder_witnessed":
			if target in ["sky_whales", "glowing_deer", "firefly_swarm"]:
				return target
		"hearth_song":
			if target == "two_old_friends":
				return target
		"mission_completed":
			if target in ["embers", "cabin", "garden", "road"]:
				return target
		"request_completed":
			if target in ["fire_ring", "fireside_seat"]:
				return target
		"piece_placed", "piece_removed":
			if target.begins_with("p-"):
				return target
		"tree_felled", "rock_mined", "item_picked_up":
			for prefix in ["pine-", "rock-", "stick-", "stone-"]:
				if target.begins_with(prefix):
					return target
	return ""


func event(now: float, row: Dictionary) -> void:
	if not row.get("pos") is Array or row.pos.size() != 3:
		return
	var extra := {}
	if row.verb == "hearth_song":
		for field: String in ["offset", "night_age", "night_left"]:
			extra[field] = float(row.details[field])
	if row.verb == "wonder_witnessed" and row.target == "firefly_swarm":
		var age: Variant = row.get("details", {}).get("migration_time")
		if not FireflyPath.valid_time(age):
			return
		extra.migration_time = age
	if row.verb == "wonder_witnessed" and row.target == "sky_whales":
		# Older producers can report a sighting without a pose clock.
		# Keep the player recording, but never invent a time for the pair.
		if not row.get("details", {}).has("flight_time"):
			return
		extra.flight_time = row.details.flight_time
	if row.verb == "wonder_witnessed" and row.target == "glowing_deer":
		var visit: Dictionary = row.get("details", {})
		if not StagPath.valid_event(visit):
			return
		# Store the path and gesture only. The cast alias identifies the guest.
		extra = {"home":visit.home.duplicate(), "axis":visit.axis.duplicate(),
			"bow":visit.bow, "visit_time":visit.visit_time}
	var entry := [now, row.get("actor", ""), row.verb, _world_target(row.verb, row.get("target", "")), row.pos.duplicate(), extra]
	_events.push(entry)
	for pending: Dictionary in _pending.values():
		if now <= pending.at + AFTER and pending.events.size() < MAX_EVENTS:
			pending.events.append(entry)


func mark(now: float, id: String, title: String, focus: Vector3) -> bool:
	if id.is_empty() or _pending.has(id) or _pending.size() >= MAX_PENDING:
		return false
	var frames := _frames.since(now - BEFORE)
	if frames.is_empty():
		return false
	_pending[id] = {
		"id":id, "title":title, "at":now, "focus":[focus.x, focus.y, focus.z],
		"frames":frames, "events":_events.since(frames[0][0])
	}
	return true


## Persist a partial clip as soon as the milestone happens, without closing it.
func snapshot(now: float, id := "") -> Array:
	var clips := []
	for pending: Dictionary in _pending.values():
		if id.is_empty() or pending.id == id:
			clips.append(_clip(pending, now))
	return clips


## Force on orderly world close to keep the part captured before everyone left.
func drain(now: float, force := false) -> Array:
	var clips := []
	for id: String in _pending.keys():
		var pending: Dictionary = _pending[id]
		if force or now >= pending.at + AFTER:
			clips.append(_clip(pending, now))
			_pending.erase(id)
	return clips


static func _clip(pending: Dictionary, now: float) -> Dictionary:
	var start: float = pending.frames[0][0]
	var moment: float = pending.at - start
	var duration := maxf(0.05, clampf(now - start, moment, moment + AFTER))
	var aliases := {}
	var people := {}
	var frames := []
	for frame: Array in pending.frames:
		var tracks := {}
		for key: String in frame[1]:
			if not aliases.has(key):
				if aliases.size() >= MAX_PEOPLE:
					continue
				aliases[key] = str(aliases.size() + 1)
			var alias: String = aliases[key]
			# Prefer the appearance at the moment, even if someone later edits it.
			if not people.has(alias) or frame[0] <= pending.at:
				people[alias] = frame[2][key]
			tracks[alias] = frame[1][key].duplicate()
		frames.append([frame[0] - start, tracks])
	var events := []
	for row: Array in pending.events:
		events.append({
			"t":row[0] - start, "actor":aliases.get(row[1], ""), "verb":row[2],
			"target":row[3], "pos":row[4].duplicate()
		}.merged(row[5].duplicate(true)))
	return {
		"id":pending.id, "title":pending.title, "moment":moment, "duration":duration,
		"focus":pending.focus.duplicate(), "people":people.duplicate(true),
		"frames":frames, "events":events
	}
