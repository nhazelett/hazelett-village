extends RefCounted
## Daylight is a function of the shared mission record. Only dusk fades with
## play time. The simulation clock still drives movement, music and regrowth.
const DUSK := 60.0
const CLOCK := {"morning":36.0,"midday":150.0,"afternoon":264.0}
static var chapters := _read_chapters()

static func _read_chapters() -> Dictionary:
	var files := {}
	var directory := "res://world/data/chains/"
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".json"):
			var row: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory+file))
			if row.has("order"):
				files[int(row.order)] = row
	return files

## The lesson ships with chapter four. Builds without the lesson and free
## play have no way to collect a blade, so leave those controls available.
static func waiting_for_blade(town: Dictionary, actor: String) -> bool:
	if not town.get("story_gates",false) or not chapters.has(4):
		return false
	var day := int(town.get("chapter",1))
	if day<4:
		return true
	# Older practice worlds can start beyond the lesson with no gift ledger.
	if day>4 and not town.has("blades"):
		return false
	return not town.get("blades",{}).has(actor)

static func active(town: Dictionary) -> bool:
	return chapters.has(int(town.get("chapter",0))) and int(town.chapter) <= 11

static func last(day: int) -> int:
	var row: Dictionary = chapters[day]
	for i in row.missions.size():
		if row.missions[i].id == row.last:
			return i
	return row.missions.size()-1

static func block(town: Dictionary, now: float) -> String:
	if not active(town):
		return "timed"
	if town.has("dusk_at"):
		return "night" if now-float(town.dusk_at)>=DUSK else "dusk"
	var step := int(town.get("step",0))
	if step == 0:
		return "morning"
	return "afternoon" if step == last(int(town.chapter)) else "midday"

static func migrate(state: Dictionary) -> void:
	var town: Dictionary = state.town
	if not town.has("chapter"):
		town.chapter = 2 if town.welcomed else 1
		town.step = (0 if town.claims.is_empty() else 1) if town.welcomed else maxi(0,int(state.index))
		if town.chapter == 1 and state.flags.has("wagon_arrived"):
			town.dusk_at = state.flags.wagon_arrived
	town.erase("brace")
	town.erase("carrier")
	# A loaded world has no online sleepers yet.
	town.sleeping = []

static func sync(state: Dictionary, now: float) -> void:
	var town: Dictionary = state.town
	if not active(town):
		return
	var day := int(town.chapter)
	if day == 1:
		town.step = maxi(0,int(state.index))
	elif day == 2 and not town.claims.is_empty() and int(town.step)==0:
		town.step = 1
	if int(town.step)>last(day) and not town.has("dusk_at"):
		town.dusk_at = now

static func at_bed(net, p: Vector3, actor: String) -> bool:
	var state: Dictionary = net.evening.data
	if block(state.town, net.evening_time()) != "night":
		return false
	if state.spawn.size() == 3 and p.distance_to(Vector3(state.spawn[0],state.spawn[1],state.spawn[2])) <= 2.8:
		return true
	# A private cabin floor on the player's own deed doubles as a bedroll.
	var deed: Dictionary = state.town.claims.get(actor,{})
	if not deed.is_empty() and net.Morning.rect(deed.rect).has_point(Vector2(p.x,p.z)):
		for id: String in net.registry.nearby(p):
			var item: Dictionary = net.registry.objects[id]
			if item.get("piece")=="floor" and net.Build.point(item).distance_to(p)<1.9:
				return true
	# The shortcut and old saves without a recorded cabin need a safe return.
	return state.spawn.is_empty() and p.distance_to(Vector3.UP)<5.0

static func put_to_bed(net, actor: String, p: Vector3) -> void:
	var town: Dictionary = net.evening.data.town
	if not at_bed(net,p,actor):
		return
	if actor in town.sleeping:
		town.sleeping.erase(actor)
	else:
		town.sleeping.append(actor)
	net.evening._log(actor,"bed_entered" if actor in town.sleeping else "bed_left","cabin",[p.x,p.y,p.z],net.registry.sector_at(p).get("number",1))

static func tick(net) -> void:
	var state: Dictionary = net.evening.data
	var town: Dictionary = state.town
	if not active(town) or town.sleeping.is_empty():
		return
	var present := []
	for peer: int in net._bodies:
		var body = net._bodies[peer]
		var p: Vector3 = body.position if peer==1 else net._motion[peer].position
		if body.stable_id in town.sleeping and not body.downed and at_bed(net,p,body.stable_id):
			present.append(body.stable_id)
	if present.size()!=town.sleeping.size():
		town.sleeping = present
		net.evening._log("world","bed_roll_call","cabin",[0,0,0],1)
	if not present.is_empty() and present.size()==net._bodies.size():
		morning(net)

static func morning(net) -> void:
	var state: Dictionary = net.evening.data
	var town: Dictionary = state.town
	var now: float = net.gathering.play_seconds
	var next := int(town.chapter)+1
	town.chapter = next
	town.step = 0
	town.sleeping = []
	town.erase("dusk_at")
	town.start = now
	# Reset the scene latch before rebasing the town clock. Only an actual
	# welcome event may start the Mayor's speech again.
	net.welcome_live = false
	if next == 2:
		net.Morning.welcome(net.evening,net._world.players,now,true,net.registry)
	net.evening._log("world","story_morning",str(next),[0,0,0],1)

static func shortcut(net, action: String, day := 0) -> void:
	if net.state != net.State.HOST or not Preferences.testing_enabled():
		return
	var story = net.evening
	var town: Dictionary = story.data.town
	var now: float = net.gathering.play_seconds
	if action=="jump":
		if day < 1 or day > chapters.size()+1:
			return
		town.chapter = day
		town.step = 0
		town.start = now
		town.sleeping = []
		town.erase("dusk_at")
		town.welcomed = day>=2
		net.welcome_live = false
		story.data.index = -1 if day==1 else chapters[1].missions.size()
		story.data.flags = {} if day==1 else {"bright_fire":0,"wagon_arrived":0,"duet_at":0,"clem_present":true}
		if day>=2:
			town.hearth.level = maxi(2,town.hearth.level)
		story.data.amount = 0
		story.data.goal = 0
		story.data.erase("feedback")
	elif not active(town):
		return
	elif action=="morning":
		if int(town.chapter)==1:
			_skip_first(story,now)
		morning(net)
	elif action in ["finish","dusk"]:
		if town.has("dusk_at"):
			return
		if int(town.chapter)==1:
			var next := maxi(int(story.data.index),0)+1
			if action=="dusk" or next>last(1):
				_skip_first(story,now)
			else:
				story.data.flags[chapters[1].missions[next-1].unlock] = now
				story._accept(next,"world",net.evening_roster(),[0,0,0],1,now)
		else:
			town.step = last(int(town.chapter))+1 if action=="dusk" else int(town.step)+1
	else:
		return
	story._log("world","story_shortcut",action,[0,0,0],1,{"day":day})
	net._publish_evening()

static func _skip_first(story,now: float) -> void:
	story.data.index = chapters[1].missions.size()
	story.data.flags.merge({"bright_fire":0,"wagon_arrived":now-60,"duet_at":now,"clem_present":true},true)
	story.data.erase("feedback")
