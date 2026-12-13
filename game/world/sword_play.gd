extends RefCounted
## C4b: which sword move a button press plays, and when its hits land.
## Pure bookkeeping (no nodes), so tests can drive it with fake clocks.
## Rules live in world/data/moveset.json; poses in world/data/combos.json.
##
## LMB: a quick click plays the next light in the chain (on release, so a
## hold can become a heavy instead). Hold LMB = heavy. While sprinting: dash
## cut / spinning leap. Right after a parry, a perfect dodge or a spell, LMB
## plays that counter. A short pause after light 2 branches into the thrust.
## Spell button: on its own a burst; right after a light hit, the finisher.
##
## Weapons (Nick, 2026-12-12): `weapon` picks a block in moveset.json
## "weapons" (its own lights and slots). The hammer's moves are two-handed
## swings (two_hand_swing.gd, feel.json swings) timed by "seconds"/"hits".

const ComboPose = preload("res://world/combo_pose.gd")
const Feel = preload("res://world/feel.gd")
const PATH := "res://world/data/moveset.json"

static var _rules: Dictionary = {}
static var _combos: Dictionary = {}

var weapon := "sword" # which block of moveset.json "weapons" the buttons use
var current := "" # move playing now ("" = none)
var started := 0.0
var length := 0.0
var combo: Dictionary = {}
var windows := {} # "parry" | "dodge" | "spell" -> open until (seconds)
var _press_at := -1.0
var _press_sprint := false
var _heavy_fired := false
var _queued := ""
var _queue_until := -INF
var _hit_index := 0 # next beat to check for a hit
var _last_light := "" # the light that played last
var _last_end := -INF # when the last move finished


static func rules() -> Dictionary:
	if _rules.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_rules = parsed if parsed is Dictionary else {}
	return _rules


## The combo for a move name (Combo Studio's saved version wins, like the studio).
static func combo_for(name: String) -> Dictionary:
	if _combos.is_empty():
		for item: Dictionary in ComboPose.load_all():
			_combos[str(item.get("name", ""))] = item
	return _combos.get(name, {})


static func punch() -> Dictionary:
	var block := combo_for(slot("block"))
	var item := combo_for(slot("parry")).duplicate(true)
	if block.get("beats", []).is_empty() or item.get("beats", []).is_empty():
		return {}
	item["_from"] = block.beats[0].pose
	item["_return"] = block.beats[0].pose
	# Give the forearm room to clear the shoulder before it comes back.
	# Stretch short parry tracks proportionally without editing the studio copy.
	var scale := 0.145 / maxf(float(item.beats[0].at), 0.001)
	if scale > 1.0:
		for beat: Dictionary in item.beats:
			beat.at = maxf(0.145, float(beat.at) * scale)
	item["recover"] = 0.185
	return item


static func reload() -> void:
	_rules = {}
	_combos = {}


static func stats(name: String) -> Dictionary:
	return rules().get("moves", {}).get(name, {})


static func slot(key: String) -> String:
	return str(rules().get("slots", {}).get(key, ""))


## The weapon's own rules (its lights, slots, pause move), over the defaults.
static func weapon_rules(kind: String) -> Dictionary:
	return rules().get("weapons", {}).get(kind, {})


static func slot_for(kind: String, key: String) -> String:
	var own: Dictionary = weapon_rules(kind).get("slots", {})
	return str(own.get(key, "")) if own.has(key) else slot(key)


static func lights_for(kind: String) -> Array:
	return weapon_rules(kind).get("lights", rules().get("lights", []))


## Which weapon a move belongs to (others see the right one in your hands).
static func weapon_of(move: String) -> String:
	return str(stats(move).get("weapon", "sword"))


static func weapons() -> Array:
	return rules().get("weapons", {"sword": {}}).keys()


## A move's timing: its Combo Studio combo, or for a two-handed swing a
## combo built from the move's "seconds" and "hits" (no poses to play).
static func timing(name: String) -> Dictionary:
	var item := combo_for(name)
	var stat := stats(name)
	if not item.is_empty() or not stat.has("swing"):
		return item
	var beats := []
	var last := 0.0
	for at in stat.get("hits", [0.5]):
		beats.append({"at": float(at), "type": str(stat.get("kind", "heavy")), "hit": true, "pose": {}})
		last = float(at)
	if beats.is_empty():
		last = float(stat.get("seconds", 0.3))
		beats.append({"at": last, "type": "", "hit": false, "pose": {}})
	return {"name": name, "swing": str(stat.swing), "beats": beats, "recover": maxf(float(stat.get("seconds", last + 0.4)) - last, 0.05)}


static func number(key: String, fallback: float) -> float:
	return float(rules().get(key, fallback))


## Change weapons (only between moves; a queued press is dropped).
func equip(kind: String) -> bool:
	if kind == weapon or not weapons().has(kind):
		return false
	weapon = kind
	_queued = ""
	_last_light = ""
	windows.clear()
	return true


func busy(now: float) -> bool:
	return current != "" and now < started + length


## Dodge, block and the next chained hit may cut in once the last hit of the
## current move has landed (or at the combo's own cancel_after).
func can_cancel(now: float) -> bool:
	if not busy(now):
		return true
	if combo.has("cancel_after"): # set by dragging the green edge in Combo Studio
		return now >= started + float(combo.cancel_after)
	var beats: Array = combo.get("beats", [])
	var last_hit := 0.0
	for beat: Dictionary in beats:
		if beat.get("hit", false):
			last_hit = float(beat.at)
	var delay := 0.05
	if weapon == "sword":
		var kind := str(stats(current).get("kind", ""))
		if kind in ["light", "heavy"]:
			delay = Feel.number("combat_flow", kind + "_cancel", 0.05)
	# Studio cancel_after is an absolute offset from the start of this move.
	return now >= started + maxf(last_hit, float(combo.get("cancel_after", last_hit + delay)))


func open_window(kind: String, now: float) -> void:
	windows[kind] = now + number("counter_seconds", 0.8)


func _window(kind: String, now: float) -> bool:
	return float(windows.get(kind, -INF)) > now


## LMB went down.
func press(now: float, sprinting: bool) -> void:
	_press_at = now
	_press_sprint = sprinting
	_heavy_fired = false


## LMB still down: returns a heavy move once the hold is long enough.
func held(now: float) -> String:
	if _press_at < 0.0 or _heavy_fired or now - _press_at < number("hold_seconds", 0.25):
		return ""
	_heavy_fired = true
	# A held fourth press also finishes the chain. A standalone hold
	# and sprint + hold keep their original ground and travelling slams.
	if weapon == "hammer" and not _press_sprint:
		var active_rise := current == "Hammer rising uppercut"
		var recent_rise := current.is_empty() and _last_light == "Hammer rising uppercut" and now-_last_end <= number("chain_grace",.35)
		if active_rise or recent_rise:
			return _request("Hammer hop slam",now)
	return _request(slot_for(weapon, "leap") if _press_sprint else slot_for(weapon, "heavy"), now)


## LMB came up: a quick click plays the next light (or a counter).
func release(now: float, sprinting: bool) -> String:
	var was_heavy := _heavy_fired
	_press_at = -1.0
	_heavy_fired = false
	if was_heavy:
		return ""
	_finish_expired(now)
	return _request(_light_choice(now, sprinting), now)


## Spell side button.
func spell(now: float) -> String:
	_finish_expired(now)
	var lights := lights_for(weapon)
	var after_light: bool = current in lights and busy(now) or (_last_light != "" and now - _last_end <= number("chain_grace", 0.35))
	var name := slot_for(weapon, "spell_finisher") if after_light else slot_for(weapon, "spell")
	return _request(name, now)


func _light_choice(now: float, sprinting: bool) -> String:
	for kind in ["parry", "dodge", "spell"]:
		if _window(kind, now):
			windows.erase(kind)
			return slot_for(weapon, {"parry": "riposte", "dodge": "dodge_counter", "spell": "spell_dash"}[kind])
	if sprinting and not busy(now):
		return slot_for(weapon, "dash")
	var lights := lights_for(weapon)
	if lights.is_empty():
		return ""
	if busy(now) and current in lights:
		return lights[(lights.find(current) + 1) % lights.size()]
	var since := now - _last_end
	var pause_after := str(weapon_rules(weapon).get("pause_after", rules().get("pause_after", "")))
	if _last_light == pause_after and pause_after != "" and since >= number("pause_min", 0.25) and since <= number("pause_max", 0.9):
		return slot_for(weapon, "pause")
	if _last_light in lights and since <= number("chain_grace", 0.35) and _last_light != lights[-1]:
		return lights[lights.find(_last_light) + 1]
	return lights[0]


## Start now if the current move allows it; otherwise queue it for the
## moment it can be cancelled (button presses are never lost mid-swing).
# A queued attack should finish the outgoing arc. Dodge and guard still
# have their existing cancel window, independent of the attack queue.
func _can_chain(now: float) -> bool:
	if not can_cancel(now):
		return false
	if weapon != "hammer" or not busy(now) or combo.has("cancel_after"):
		return true
	var follow := float(stats(current).get("follow_through",0.0))
	return combo.beats.is_empty() or now >= started + float(combo.beats.back().at) + follow


static func impact_pause(move: String) -> float:
	var item := stats(move)
	var fallback := float(rules().get("hitstop",{}).get(str(item.get("kind","light")),0.05))
	return float(item.get("hit_pause",fallback))


func _request(name: String, now: float) -> String:
	if name.is_empty():
		return ""
	if _can_chain(now):
		return begin(name, now)
	_queued = name
	_queue_until = now + maxf(0.3, Feel.number("combat_flow", "buffer", 0.35)) if weapon == "sword" else INF
	return ""


## Per frame: starts a queued move once allowed; returns it if it started.
func tick(now: float) -> String:
	_finish_expired(now)
	if now > _queue_until:
		_queued = ""
	if _queued != "" and _can_chain(now):
		var name := _queued
		_queued = ""
		return begin(name, now)
	return ""


func begin(name: String, now: float) -> String:
	if current != "":
		_finish(now)
	_queued = ""
	combo = timing(name)
	current = name
	started = now
	length = ComboPose.length_of(combo)
	_hit_index = 0
	return name


# Input can arrive on the very tick recovery ends, before tick() runs.
# Record the outgoing light before choosing the next light or spell.
func _finish_expired(now: float) -> void:
	if current != "" and not busy(now):
		_finish(now)


func _finish(now: float) -> void:
	if current in lights_for(weapon):
		_last_light = current
	else:
		_last_light = ""
	_last_end = minf(now, started + length)
	current = ""
	combo = {}


func cancel(now: float) -> void:
	_queued = ""
	if current != "":
		_finish(now)


## Hit beats whose moment has passed since the last call (indices into beats).
func due_hits(now: float) -> Array:
	var out := []
	var beats: Array = combo.get("beats", [])
	while _hit_index < beats.size() and now >= started + float(beats[_hit_index].at):
		if beats[_hit_index].get("hit", false):
			out.append(_hit_index)
		_hit_index += 1
	return out


## Who a swing reaches: `targets` maps id -> position. Flat distance within
## reach (plus each target's own radius), and inside the arc in front.
static func reached(targets: Dictionary, at: Vector3, yaw: float, reach: float, arc_degrees: float, radius := 0.6) -> Array:
	var out := []
	var facing := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var half := deg_to_rad(clampf(arc_degrees, 0.0, 360.0) * 0.5)
	for id in targets:
		var away: Vector3 = targets[id] - at
		if absf(away.y) > 2.5:
			continue
		away.y = 0.0
		var distance := away.length()
		if distance > reach + radius:
			continue
		if arc_degrees < 360.0 and distance > radius:
			var angle := facing.angle_to(away / distance)
			if angle > half:
				continue
		out.append(id)
	return out


## Most moves hit one foe (the nearest in front); sweeps hit everyone they
## reach (Nick: "most moves single-target, some sweep"). "targets": 0 = all.
static func limit(reached_ids: Array, targets: Dictionary, at: Vector3, count: int) -> Array:
	if count <= 0 or reached_ids.size() <= count:
		return reached_ids
	var sorted := reached_ids.duplicate()
	sorted.sort_custom(func(a, b): return at.distance_squared_to(targets[a]) < at.distance_squared_to(targets[b]))
	return sorted.slice(0, count)


## Host: what happens when a foe's strike reaches a player.
## "dodged" (perfect dodge), "parried" (RMB tapped just before, parryable
## gold attack), "blocked" (holding RMB, parryable attack), or "" (hit).
## Red attacks (not parryable) can only be dodged.
static func guard_outcome(dodge_safe: bool, parry_until: float, blocking: bool, now: float, parryable: bool) -> String:
	if dodge_safe:
		return "dodged"
	if parryable and parry_until > now:
		return "parried"
	if parryable and blocking:
		return "blocked"
	return ""
