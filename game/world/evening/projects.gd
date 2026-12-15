extends RefCounted
## Authoritative decisions ride in the existing town snapshot. Materials are
## spent once, at hand-in. A helper never has to enter build mode.
const Town = preload("res://world/evening/village_morning.gd")
const Opening = preload("res://world/evening/opening.gd")
const HOLD := 2.4
static var sites: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/projects.json"))

static func stage(town: Dictionary, id: String) -> int:
	if not town.welcomed:
		return 0
	var chapter := Opening.chapter(town)
	if id=="band" and chapter>=3:
		return 4 if chapter>4 or (chapter==4 and town.has("dusk_at")) else 3
	var built := 1 if id=="band" else 0
	if town.get("band_frame",false) and id=="band":
		built = 2
	if town.get("cottage",false) and id=="cottage":
		built = 1
	if built>0 and town.get("letter",false):
		for i in sites[id].mornings.size():
			if id!="band" and chapter>=int(sites[id].mornings[i]):
				built = maxi(built,i+1)
	return built

static func near(town: Dictionary, p: Vector3, actor: String) -> String:
	if int(town.get("chapter",0))!=2 or town.has("dusk_at"):
		return ""
	var choices := {}
	match int(town.step):
		1:
			if not town.has("carrier"):
				choices["job-post"] = sites.post
			elif town.carrier==actor:
				choices["job-frame"] = sites.frame
		2:
			choices["job-wall"] = sites.wall
		3:
			for i in sites.poles.size():
				if (int(town.get("ribbons",0)) & (1<<i))==0:
					choices["job-pin%d"%i] = sites.poles[i]
	for id: String in choices:
		if p.distance_to(Town.ground(Town.point(choices[id]))+Vector3.UP*.9)<2.5:
			return id
	return ""

static func ready(town: Dictionary, now: float) -> bool:
	return Town.mayor_at(town,now).distance_to(Vector2(46,10.95))<.12

static func cost(step: int, count: int) -> Vector2i:
	var extra := mini(2,roundi((count-1)/3.0))
	return Vector2i(20+extra*3,0) if step==1 else Vector2i(10+extra*2,5+extra)

static func enough(pile: Dictionary, price: Vector2i) -> bool:
	return pile.wood>=price.x and pile.stone>=price.y

static func tick(net) -> void:
	var town: Dictionary = net.evening.data.town
	for key: String in ["carrier","brace"]:
		if not town.has(key):
			continue
		var holder: String = town[key]
		var keep := false
		for peer: int in net._bodies:
			var body = net._bodies[peer]
			if body.stable_id!=holder or body.downed:
				continue
			var p: Vector3 = body.position if peer==1 else net._motion[peer].position
			keep = int(town.chapter)==2 and ((key=="carrier" and int(town.step)==1) or (
				key=="brace" and near(town,p,holder)=="job-wall" and Time.get_ticks_msec()-int(town.get("brace_ms",0))<12000))
		if not keep:
			town.erase(key)
			net.evening._log(holder,"project_released",key,[0,0,0],1)

static func use(net, actor: String, p: Vector3, task: String, action: String) -> void:
	var town: Dictionary = net.evening.data.town
	var pile: Dictionary = net.gathering.stockpile
	var price := cost(int(town.step),net._bodies.size())
	var now: float = net.evening_time()
	var spent := Vector2i.ZERO
	match task:
		"job-post":
			town.carrier = actor
		"job-frame":
			if not enough(pile,price):
				return
			spent = price
			town.erase("carrier")
			town.band_frame = true
			town.step = 2
			var park: Array = sites.hitch
			if Opening.clear_site(net.registry,park,Vector2(4.6,1.6)) and net.registry.Fixtures.clear(net.registry,net.registry.fixture_positions,"park",park,false):
				net.registry.fixture_positions.park = park.duplicate()
		"job-wall":
			if action=="begin" and not town.has("brace") and enough(pile,price) and ready(town,now):
				town.brace = actor
				town.braced_at = now
				town.brace_ms = Time.get_ticks_msec()
			elif town.get("brace","")==actor:
				var elapsed := (Time.get_ticks_msec()-int(town.brace_ms))*.001
				if action=="finish" and elapsed<HOLD:
					return
				town.erase("brace")
				if action=="finish" and elapsed>=HOLD and elapsed<12 and enough(pile,price):
					spent = price
					town.cottage = true
					town.step = 3
			else:
				return
		_:
			var i := task.trim_prefix("job-pin").to_int()
			town.ribbons = int(town.get("ribbons",0)) | (1<<i)
			if town.ribbons==15:
				town.letter = true
				town.step = 4
	if spent.x>0:
		pile.wood -= spent.x
		pile.stone -= spent.y
		for peer: int in net._bodies:
			net._send_farm(peer)
	net.evening._log(actor,"project_helped",task,[p.x,p.y,p.z],net.registry.sector_at(p).get("number",1),
		{"action":action,"step":town.step,"wood":spent.x,"stone":spent.y})
	net._publish_evening()
