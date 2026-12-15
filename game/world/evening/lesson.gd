extends RefCounted
## Host only. A name belongs to the stable player, including a returning guest.
const Smith = preload("res://world/evening/smith.gd")
const Town = Smith.Town
const MARKER := Vector2(-10,72)
const HARE := Vector2(-30,72)
const FIRE := Vector2(2.15,-1.7)

static func post(t: Dictionary) -> Vector2:
	return Smith.site(t)+Vector2(-4,1)

static func task(t: Dictionary,p: Vector3,actor: String) -> String:
	if int(t.get("chapter",0))<4:
		return ""
	var flat := Vector2(p.x,p.z)
	var handover := int(t.chapter)==4 and int(t.step)==0
	var in_reach := flat.length()<=5.8 if handover else flat.distance_to(post(t))<2.7
	if in_reach and not t.get("blades",{}).has(actor):
		return "lesson-gift"
	if int(t.chapter)==4 and int(t.step)==1 and not t.has("guide_at") and flat.distance_to(MARKER)<3:
		return "lesson-prints"
	return ""

static func use(net,body,p: Vector3,job: String) -> void:
	var t: Dictionary = net.evening.data.town
	if job!=task(t,p,body.stable_id):
		return
	if job=="lesson-gift":
		if not t.has("blades"):
			t.blades = {}
		t.blades[body.stable_id] = body.player_name
		body.gear.kind = "sword"
		body.apply_gear(body.gear)
		net._capture(body)
		for id: int in net._links:
			net.gear_update.rpc_id(id,body.peer_id,body.gear)
	elif job=="lesson-prints":
		t.guide_at = net.evening_time()
		t.perch = body.stable_id
	else:
		return
	record(net,body.stable_id,job,p)

static func record(net,id: String,verb: String,p: Vector3) -> void:
	var t: Dictionary = net.evening.data.town
	net.evening._log(id,verb,"wren",[p.x,p.y,p.z],net.registry.sector_at(p).get("number",1),
		{"step":t.step,"practice":t.get("practice",0)})
	net._publish_evening()

static func swing(net,peer: int,at: Vector3,yaw: float,stats: Dictionary) -> void:
	var t: Dictionary = net.evening.data.town
	var body = net._bodies[peer]
	if int(t.get("chapter",0))!=4 or int(t.step)!=0 or body.gear.kind!="sword" or not t.get("blades",{}).has(body.stable_id):
		return
	var delta := post(t)-Vector2(at.x,at.z)
	if delta.length()>float(stats.reach)+.55 or delta.normalized().dot(Vector2(-sin(yaw),-cos(yaw)))<.3:
		return
	t.practice = int(t.get("practice",0))+1
	if t.practice>=3:
		t.step = 1
	record(net,body.stable_id,"practice_swing",at)

static func tick(net) -> void:
	var t: Dictionary = net.evening.data.town
	if int(t.get("chapter",0))!=4 or int(t.step)!=1 or not t.has("guide_at"):
		return
	var now: float = net.evening_time()
	if now<float(t.get("bolt_until",0)):
		return
	for peer: int in net._bodies:
		var b = net._bodies[peer]
		if b.downed:
			continue
		var p: Vector3 = b.position if peer==1 else net._motion[peer].position
		var at := Vector2(p.x,p.z)
		var d := at.distance_to(HARE)
		var prev: Array = net.trail_samples.get(peer,[at,now])
		net.trail_samples[peer] = [at,now]
		var pace := at.distance_to(prev[0])/maxf(.01,now-float(prev[1]))
		if d<2.2 or (d<10 and pace>4.9):
			t.bolt_until = now+5
			t.erase("track")
			record(net,b.stable_id,"hare_fled",p)
			return
		if absf(p.z-HARE.y)>2.6:
			continue
		var print_index := int(t.get("track",0))
		if print_index<3 and absf(p.x-(-14-4*print_index))<1.7:
			t.track = print_index+1
			record(net,b.stable_id,"print_found",p)
		elif print_index==3 and d<=5.3:
			t.step = 2
			record(net,b.stable_id,"hare_found",p)
			return
