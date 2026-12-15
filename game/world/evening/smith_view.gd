extends Node3D
const Smith = preload("res://world/evening/smith.gd")
const P = preload("res://world/evening/evening_props.gd")
const Town = Smith.Town
const Days = Smith.Walk.Days
const Art = preload("res://art/meshy/meshy_model.gd")
const Sound = preload("res://world/camp_sounds.gd")
var last := ""
var tobin
var soot: Node3D
var bass: Node3D
var pump: Node3D
var light: OmniLight3D
var ring: AudioStreamPlayer3D
var seen := {}
var feather: Node3D
var owl: Node3D
var pulse := 0.0
var next_blow := 0.0

static func person(parent: Node3D, look: Dictionary, color: Color):
	var actor = preload("res://world/settler_visual.gd").new()
	var model := preload("res://characters/settler.glb").instantiate()
	model.name = "Model"
	actor.add_child(model)
	parent.add_child(actor)
	actor.set_shape(look)
	actor.tint_clothing(color)
	return actor

static func prop(parent: Node3D, id: String, at: Vector3) -> Node3D:
	var item := (load("res://art/ashgrove/"+id+".glb") as PackedScene).instantiate() as Node3D
	parent.add_child(item)
	item.position = at
	return item

func rebuild(t: Dictionary, stage: int) -> void:
	for child in get_children():
		child.queue_free()
	var origin := Town.ground(Smith.site(t))
	var hut := prop(self,"smithy" if stage>0 else "ruin",origin)
	if stage<0:
		return
	tobin = person(self,{"height":159,"skin":2,"hair":"hair_tousled","beard":"beard_full","hair_color":3,"beard_color":3,"face":2},Color("9c512b"))
	soot = Art.fit(preload("res://art/meshy/characters/soot.glb"),.5)
	add_child(soot)
	bass = prop(tobin,"bass",Vector3(.38,0,.34))
	bass.rotation.z = -.14
	light = OmniLight3D.new()
	hut.add_child(light)
	light.position = Vector3(.66,1.35,.6)
	light.light_color = Color("ff8a39")
	light.omni_range = 6
	ring = AudioStreamPlayer3D.new()
	hut.add_child(ring)
	ring.bus = &"Effects"
	ring.stream = Sound.harvest("stone_pick")
	ring.max_distance = 45
	ring.volume_db = -9
	for smoke in [true,false]:
		var effect := CPUParticles3D.new()
		hut.add_child(effect)
		effect.position = Vector3(.66,5 if smoke and stage>0 else 1,.04)
		effect.amount = 18
		effect.lifetime = 3 if smoke else .85
		effect.direction = Vector3.UP
		effect.gravity = Vector3(.36,.55,0) if smoke else Vector3(0,-4,0)
		effect.initial_velocity_min = .7 if smoke else 2.3
		effect.initial_velocity_max = 1.15 if smoke else 3.6
		effect.scale_amount_min = .15 if smoke else .012
		effect.scale_amount_max = .44 if smoke else .036
		var m := SphereMesh.new()
		m.radial_segments = 6
		m.rings = 3
		var ink := P.material("797579" if smoke else "ffb553",not smoke).duplicate() as StandardMaterial3D
		if smoke:
			ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ink.albedo_color.a = .27
		m.material = ink
		effect.mesh = m
	if stage>0:
		pump = prop(hut,"bellows",Vector3(1.65,.8,.64))
		pump.rotation.y = .65
		P.cylinder(hut,Vector3(1.65,.39,.64),.34,.32,.8,"75452e")
		if stage==3:
			P.box(hut,Vector3(.66,1,.06),Vector3(1.15,.24,.44),"fb7426").material_override = P.material("fa6321",true)
	if stage==3:
		var post := P.box(self,Town.ground(Vector2(44,9))+Vector3.UP*.59,Vector3(.14,1.18,.14),"815738")
		P.box(post,Vector3.UP*.71,Vector3(.6,.45,.5),"345458")
		P.box(post,Vector3.UP*.95,Vector3(.7,.09,.6),"aa6435")
		P.box(post,Vector3(0,.78,.26),Vector3(.46,.068,.025),"191821")
		feather = P.beam(post,Vector3(.05,.76,.28),Vector3(.43,1.23,.52),.026,"fff6ca")
		for i in 11:
			var vane := P.box(feather,Vector3(0,i*.041-.18,0),Vector3(.17*sin((i+1)*PI/12),.038,.019),"f9dfa4" if i%4 else "9cb8a2")
			vane.rotation.z = .3
		owl = Art.fit(preload("res://art/meshy/characters/pip.glb"),.52)
		post.add_child(owl)
	var rock := Town.ground(Smith.site(t)+Smith.POINTS[1])
	for j in 3:
		var ore := P.cylinder(self,rock+Vector3((j-1)*.62,.3,0),.76,.48,1.45-.4*absf(j-1.0),"50535a",7)
		ore.rotation.z = .35*(1-j)
		for v in 3:
			P.box(ore,Vector3(.12*(v-1),.1,.54),Vector3(.07,.65,.15),"d39458").rotation.z = -.3

func update(body, t: Dictionary, now: float, speaker: String, talk) -> void:
	if not t.has("chapter"):
		return
	var stage := Smith.level(t)
	var key := str([Smith.site(t),stage])
	if last!=key:
		last = key
		rebuild(t,stage)
	if stage<0:
		return
	var block := Smith.Walk.phase(t,now)
	var roster: Dictionary = Smith.Walk.table.chapters["3"]
	var offset := Smith.site(t)-Vector2(0,-32)
	var from := Town.point(roster.tobin.afternoon)+offset
	var to := Town.point(roster.tobin.dusk)
	var at := Town.point(roster.tobin[block])+offset
	var elapsed := now-float(t.get("dusk_at",now))
	var walk := clampf((elapsed-22)/27,0,1)
	if stage==3:
		var drop := clampf((elapsed-56)/3,0,1) if int(t.chapter)==3 else 1.0
		feather.visible = drop>0
		feather.position.y = 1.0+3.7*(1-drop)
		owl.visible = elapsed>51 and elapsed<62 and int(t.chapter)==3
		owl.position = Vector3((elapsed-56)*2.2,4.6+.08*pow(elapsed-56,2),.5)
	if block=="night":
		walk = 1
	if block in ["dusk","night"]:
		at = from.lerp(to,walk)
	if int(t.chapter)==4 and int(t.step)==0:
		at = Vector2(2.15,-1.7)
	tobin.position = Town.ground(at)
	soot.position = Town.ground(Town.point(roster.soot[block])+offset)
	soot.rotation.y = -1.3+.15*sin(now)
	bass.visible = walk>0
	tobin.rotation.y = atan2(-at.x,-at.y) if walk==1 else 0.0
	tobin.update_motion(Vector3.BACK*1.4 if walk>0 and walk<1 else Vector3.ZERO,true)
	if bass.visible:
		bass.rotation.z = -.14+.04*sin(now*5.6)
	light.light_energy = (3.3 if stage==3 else .64+.1*float(t.get("heat",0)))+.22*sin(now*13)
	if stage>0:
		pump.scale.y = 1-.52*maxf(0,1-(now-pulse)*3)
	if stage==3 and now>next_blow:
		next_blow = now+19
		ring.play()
	if speaker in ["smith-mine","smith-pump"] and Input.is_action_pressed("gather_once") and body.controls_enabled and now>pulse+.64:
		pulse = now
		NetTransport.converse(speaker)
		if speaker=="smith-mine":
			ring.play()
	if int(t.chapter)!=3 or talk.active or not body.controls_enabled:
		return
	var cue := "soot" if stage==0 else ("trio" if stage==3 and elapsed<22 else "")
	if cue!="" and not seen.has(cue):
		seen[cue] = true
		talk.begin("Tobin",body,tobin.position)
		talk.portrait = tobin.position+Vector3.UP*1.29
		talk.say(Days.chapters[3].lines[cue])
		talk.hint.text = "Space   Continue"

static func prompt(id: String) -> String:
	return {"smith-build":"E   Restore the forge","smith-mine":"Hold E   Mine iron","smith-pump":"Hold E   Work the bellows"}[id]

static func guide(body,t: Dictionary) -> String:
	var i := int(t.step)
	var target := Town.ground(Smith.site(t)+Smith.POINTS[i])
	var d: Vector3 = target-body.position
	return ["Restore the smoking ruin","Mine the striped rocks","Work the bellows by the chimney"][i]+"  ·  %d m %s"%[d.length(),["E","SE","S","SW","W","NW","N","NE"][posmod(roundi(atan2(d.z,d.x)*4/PI),8)]]

static func tally(t: Dictionary) -> String:
	var cost := int(t.get("forge_cost",20))
	var pile := NetTransport.gathering.stockpile
	return ["Wood %d/%d    Stone %d/%d"%[pile.wood,cost,pile.stone,cost],"Ore %d/%d"%[t.get("ore_mined",0),cost/2],"Heat %d%%"%[100.0*t.get("heat",0)/cost]][int(t.step)]
