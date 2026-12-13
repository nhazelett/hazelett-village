extends RefCounted
## Automatic memories have specific reasons to exist. The host chooses from
## witnessed, logged milestones, never from equipment tiers or particle counts.
const SONG := "hearth-song"
const LISTEN := 8.0
const WONDERS := {
	"sky_whales": "Whales above the valley",
	"glowing_deer": "When the Forest Remembered Us",
	"firefly_swarm": "The Night the Valley Came Home"
}
const TRIGGERS := ["boss_defeated", "critter_killed", "weapon_found", "profession_awarded",
	"magic_awakened", "wonder_witnessed", "hearth_song"]
const RARITIES := ["rare", "epic", "legendary"]
var _arrived := {}
var _last := -INF
var _cycle := -1


static func _once(kind: String, scope: String, title: String) -> Dictionary:
	# A stable key survives a reload or a name change. No account IDs in clips,
	# file names or the catalog sent to other players.
	return {"id":kind + "-" + scope.sha256_text().left(24), "title":title}


static func valid_key(id: String) -> bool:
	if id == SONG or (id.begins_with("wonder-") and id.trim_prefix("wonder-") in WONDERS):
		return true
	var parts := id.split("-")
	return parts.size() == 2 and parts[0] in ["boss", "weapon", "job", "magic"] \
		and parts[1].length() == 24 and parts[1].is_valid_hex_number(false)


# Subject keys are content IDs, not per-spawn or per-drop IDs. The caller
# supplies the present player's public name separately from the event.
static func choose(row: Dictionary, world: String, who: String) -> Dictionary:
	var info: Dictionary = row.get("details", {})
	var target: String = row.get("target", "")
	if target.is_empty() or target.begins_with("test-") or info.get("testing", false) or info.get("debug", false):
		return {}
	if row.verb == "hearth_song":
		if target == "two_old_friends" and info.get("listeners", 0) >= 2 and info.get("seconds", 0) >= LISTEN:
			return {"id":SONG, "title":"When the fireflies joined in"}
		return {}
	if who.is_empty() or row.get("actor", "").is_empty():
		return {}
	var label := str(info.get("name", target.capitalize())).strip_edges().left(42)
	var player := world + "/" + str(row.actor)
	match row.verb:
		"boss_defeated":
			return _once("boss", target, "The fall of " + label)
		"critter_killed":
			var species := str(info.get("species", ""))
			if info.get("boss", false) == true and not species.is_empty():
				return _once("boss", species, "The fall of " + str(info.get("name", species.capitalize())).left(42))
		"weapon_found":
			if info.get("rarity", "") in RARITIES:
				return _once("weapon", target, "%s found %s" % [who, label])
		"profession_awarded":
			return _once("job", player, "%s's calling  ·  %s" % [who, label])
		"magic_awakened":
			return _once("magic", player, "%s's first magic" % who)
		"wonder_witnessed":
			if WONDERS.has(target):
				return {"id":"wonder-" + target, "title":WONDERS[target]}
	return {}


# A real pair must stay. A series of passers-by, a time skip or the opening
# cutscene cannot make a music memory. The saved card retires this trigger.
func listening(now: float, cycle: int, nearby: Array) -> bool:
	if cycle < 0 or cycle != _cycle or now - _last > 1.0 or now < _last:
		_arrived.clear()
	_last = now
	_cycle = cycle
	if cycle < 0:
		return false
	for id in _arrived.keys():
		if not nearby.has(id):
			_arrived.erase(id)
	var heard := 0
	for id in nearby:
		if not _arrived.has(id):
			_arrived[id] = now
		if now - float(_arrived[id]) >= LISTEN:
			heard += 1
	return heard >= 2
