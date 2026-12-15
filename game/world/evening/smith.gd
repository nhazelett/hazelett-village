extends RefCounted
const Walk = preload("res://world/evening/schedule.gd")
const Open = preload("res://world/evening/opening.gd")
const Town = Open.Town
const POINTS := [Vector2(0,2),Vector2(6,1),Vector2(1.8,1.4)]
const JOBS := ["smith-build","smith-mine","smith-pump"]

static func site(t: Dictionary) -> Vector2:
	return Town.point(t.get("smith_site",[31,13]))

static func tick(net) -> void:
	var t: Dictionary = net.evening.data.town
	if not t.has("smith_site"):
		for x in [31,19,7,-5,-17,-29,-41,-53]:
			if Open.clear_site(net.registry,[x+2,13],Vector2(6,4)):
				t.smith_site = [x,13]
				break
	if int(t.chapter)==3 and not t.has("forge_cost"):
		t.forge_cost = 20+2*mini(2,roundi((net._bodies.size()-1)/3.0))
		net.evening._log("world","smith_arrived","forge",[site(t).x,0,site(t).y],1)

static func level(t: Dictionary) -> int:
	var day := Open.chapter(t)
	return 3 if day>3 else (clampi(int(t.get("step",0)),0,3) if day==3 else -1)

static func near(t: Dictionary, p: Vector3) -> String:
	var i := level(t)
	if i<0 or i>=3:
		return ""
	if p.distance_to(Town.ground(site(t)+POINTS[i])+Vector3.UP*.9)<2.7:
		return JOBS[i]
	return ""

static func trade(t: Dictionary, pile: Dictionary, task: String) -> bool:
	var price := int(t.get("forge_cost",20))
	match task:
		"smith-build":
			if pile.wood<price or pile.stone<price:
				return false
			pile.wood -= price
			pile.stone -= price
			t.step = 1
		"smith-mine":
			pile.ore = int(pile.get("ore",0))+1
			t.ore_mined = int(t.get("ore_mined",0))+1
			if t.ore_mined>=price/2:
				t.step = 2
		"smith-pump":
			t.heat = int(t.get("heat",0))+1
			if t.heat>=price:
				t.step = 3
		_:
			return false
	return true

static func use(net, actor: String, p: Vector3, task: String) -> void:
	var t: Dictionary = net.evening.data.town
	var pile: Dictionary = net.gathering.stockpile
	if near(t,p)!=task or not trade(t,pile,task):
		return
	net.evening._log(actor,"forge_work",task,[p.x,p.y,p.z],net.registry.sector_at(p).get("number",1),
		{"step":t.step,"ore":pile.get("ore",0),"heat":t.get("heat",0),"wood":pile.wood,"stone":pile.stone})
	if task!="smith-pump":
		for peer: int in net._bodies:
			net._send_farm(peer)
	net._publish_evening()
