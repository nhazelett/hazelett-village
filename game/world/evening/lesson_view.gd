extends Node3D
const Lesson = preload("res://world/evening/lesson.gd")
const Smith = preload("res://world/evening/smith_view.gd")
const Town = Lesson.Town
const P = Smith.P
var glade_lamp: OmniLight3D
var crystal: MeshInstance3D
var wren
var pip: Node3D
var hare: Node3D
var prints: Node3D
var seen := {}
var nameplate: Label3D
var started := false

func build(t: Dictionary) -> void:
	started = true
	var stone := P.cylinder(self,Town.ground(Vector2(-243,13))+Vector3.UP*.6,.59,.39,1.4,"626758",7)
	for i in 3:
		P.cylinder(stone,Vector3.UP*(.55+.12*i),.57-.05*i,.6-.05*i,.12,"928569",7)
	crystal = P.cylinder(stone,Vector3.UP*1.12,.3,.06,.7,"7c8671",6)
	glade_lamp = OmniLight3D.new()
	stone.add_child(glade_lamp)
	glade_lamp.position.y = 1.5
	glade_lamp.light_color = Color("80ffd6")
	glade_lamp.omni_range = 6
	glade_lamp.light_energy = 3

	var stake := P.cylinder(self,Town.ground(Lesson.post(t))+Vector3.UP*.96,.19,.15,2,"77442a")
	P.cylinder(stake,Vector3.UP*.42,.27,.28,.75,"9b6139",12)
	for j in 8:
		P.cylinder(stake,Vector3.UP*(.1+j*.09),.295,.295,.06,"c49551",12)
	P.beam(stake,Vector3(-.72,.32,0),Vector3(.72,.32,0),.14,"734126")
	var mark := P.cylinder(self,Town.ground(Lesson.MARKER)+Vector3.UP*1.05,.12,.09,2.25,"714229")
	for i in 3:
		var board := P.box(mark,Vector3(-.2,.35+i*.24,.12),Vector3(1.39,.23,.08),"36554a")
		board.rotation.z = -.08
		if i==1:
			var label := Label3D.new()
			label.text = "WHISPERWOOD"
			board.add_child(label)
			label.position = Vector3(.09,0,.052)
			label.pixel_size = .0038
			label.font_size = 32
		P.beam(board,Vector3(-.69,0,.06),Vector3(-.49,.1,.06),.046,"f0cc8c")
		P.beam(board,Vector3(-.69,0,.06),Vector3(-.49,-.1,.06),.046,"f0cc8c")
	pip = Smith.Art.fit(preload("res://art/meshy/characters/pip.glb"),.43)
	add_child(pip)
	wren = Smith.person(self,{"height":172,"frame":100,"skin":4,"hair":"hair_braid","hair_color":1,"brows":4,"face":3},Color("305a45"))
	# Copy only the seated pose onto the standard skeleton. Keep the original library intact.
	var sit: Animation = preload("res://characters/villager_clips.res").get_animation("Sit").duplicate()
	var library := AnimationLibrary.new()
	var skeleton: Skeleton3D = wren.get_node("Model/Rig/GeneralSkeleton")
	for i in range(sit.get_track_count()-1,-1,-1):
		var bone := sit.track_get_path(i).get_concatenated_subnames()
		if skeleton.find_bone(bone)<0 or sit.track_get_type(i)!=Animation.TYPE_ROTATION_3D:
			sit.remove_track(i)
		else:
			sit.track_set_path(i,NodePath("Rig/GeneralSkeleton:"+bone))
	library.add_animation("Sit",sit)
	wren.animation.add_animation_library("roof",library)
	hare = Smith.Art.fit(preload("res://art/meshy/animals/hare.glb"),.57)
	add_child(hare)
	prints = Node3D.new()
	add_child(prints)
	for i in range(1,16):
		for side in [-1,1]:
			var mark_at := Town.ground(Lesson.MARKER+Vector2(-i+.18*side,sin(i*.48)*.5+.16*side))
			var foot := P.cylinder(prints,mark_at+Vector3.UP*.08,.15,.15,.045,"edc88a",8)
			foot.scale.z = .57
			foot.material_override = P.material("ffce7d",true)
			P.cylinder(foot,Vector3(-.19,0,0),.05,.05,.045,"fff4b8")
	nameplate = Label3D.new()
	add_child(nameplate)
	nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nameplate.font_size = 33
	nameplate.outline_size = 8
	nameplate.modulate = Color("ffdc97")

func update(body,t: Dictionary,now: float,talk,smith,morning) -> void:
	visible = int(t.get("chapter",0))>=4
	if not visible:
		return
	if not started:
		build(t)
	var blade: String = t.get("blades",{}).get(body.stable_id,"")
	if int(t.chapter)==4 and int(t.step)==0 and morning and (talk.who=="Tobin" or not seen.has("gift")):
		morning.mayor.position = Town.ground(Vector2(-2.86,3.17))
	var cue := ""
	var target: Vector3 = smith.tobin.position
	var step := int(t.step) if int(t.chapter)==4 else 5
	var phase := Lesson.Smith.Walk.phase(t,now)
	var roof := phase in ["afternoon","dusk","night"]
	var elapsed := now-float(t.get("guide_at",now))
	var player = body
	for b in NetTransport._bodies.values():
		if b.stable_id==t.get("perch",""):
			player = b
	var entrance: bool = step==1 and t.has("guide_at") and (elapsed<9 or not seen.has("tracks") or talk.who in ["Mayor","Wren"])
	var row: Dictionary = Lesson.Smith.Walk.table.chapters["4"]
	wren.position = Town.ground(Town.point(row.wren[phase]))
	if roof and step>=4:
		wren.position = Town.ground(Vector2(52,-7.37))+Vector3.UP*1.9
		wren.rotation.y = 0
		if wren.animation.current_animation!="roof/Sit":
			wren.animation.play("roof/Sit")
			wren.animation.seek(.6,true)
			wren.animation.pause()
	elif wren.animation.assigned_animation=="roof/Sit":
		wren.animation.play("Idle")
	wren.visible = step>=2 or (entrance and elapsed>=1.35) or (t.has("guide_at") and elapsed>=1.35)
	pip.visible = t.has("guide_at") or step>=2
	pip.position = wren.position+Vector3(.57,.71 if roof and step>=4 else .05,0)
	if entrance:
		var shoulder: Vector3 = player.position+player.transform.basis*Vector3(.34,.56,0)
		var u := clampf(elapsed/1.2,0,1)
		pip.position = shoulder+Vector3(1,2,1)*(1-u)
		wren.position = Town.ground(Vector2(player.position.x,player.position.z+1.9))
		if morning:
			morning.mayor.position = Town.ground(Vector2(player.position.x-1.4,player.position.z+.15))
			morning.mayor.rotation.y = 0
			if elapsed>=1.45 and not seen.has("entrance"):
				cue = "entrance"
				target = morning.mayor.position
			elif seen.has("entrance") and not seen.has("tracks"):
				cue = "tracks"
				target = wren.position
	glade_lamp.visible = t.has("glade_at") or int(t.chapter)>4
	crystal.material_override = P.material("7dffdc",true) if glade_lamp.visible else P.material("7c8671")
	if step==2:
		var path: Array = Lesson.Smith.Open.Areas.woods.path
		var lead: Vector3 = player.position
		var index := 0
		var best := INF
		for i in range(17):
			var dist := Town.ground(Town.point(path[i])).distance_to(lead)
			if dist<best:
				best = dist
				index = i
		var mark := Town.ground(Town.point(path[mini(index+1,16)]))
		var ahead := lead.move_toward(mark,5)
		var spot := Vector2(ahead.x+.9,ahead.z)
		# Ease onto the far shoulder as we pass the animal. Keep the last
		# track visible from the direction the family approached it.
		var distance := absf(spot.x-Lesson.HARE.x)
		if absf(spot.y-Lesson.HARE.y)<3.0 and distance<5.0:
			spot.y = lerpf(Lesson.HARE.y-2.45,spot.y,smoothstep(2.2,5.0,distance))
		wren.position = Town.ground(spot)
		wren.rotation.y = atan2(mark.x-lead.x,mark.z-lead.z)
		pip.position = wren.position+Vector3(.46,1.4,0)
	if step==3:
		wren.position = Town.ground(Vector2(-244,16))
		wren.rotation.y = 0
		pip.position = wren.position+Vector3(.52,1.4,0)
		if t.has("glade_at") and not seen.has("glade") and now-float(t.glade_at)<12:
			cue = "glade"
			target = wren.position
	if step==4 and not seen.has("letter") and phase=="night":
		seen["letter"] = true
		get_parent()._say("mayor",Smith.Days.chapters[4].lines.letter.text)
	if step==0 and blade!="" and not seen.has("gift"):
		cue = "gift"
		smith.tobin.arm(5.0)
	if cue!="" and not talk.active and body.controls_enabled:
		var line: Dictionary = Smith.Days.chapters[4].lines[cue]
		seen[cue] = true
		talk.begin(line.speaker,body,target)
		if cue=="gift":
			for guest in NetTransport._bodies.values():
				var rig = guest.get_node_or_null("Settler")
				if rig and rig.visible:
					rig.hide()
					talk._hidden.append(rig)
		talk.portrait = target+Vector3.UP*1.42
		talk.say(line)
		talk.hint.text = "Space   Continue"
	nameplate.visible = blade!="" and (talk.who=="Tobin" or (not talk.active and body.position.distance_to(Town.ground(Lesson.post(t)))<4))
	nameplate.text = "Iron sword  ·  "+blade
	nameplate.position = smith.tobin.position+Vector3.UP*1.98 if talk.who=="Tobin" else Town.ground(Lesson.post(t))+Vector3.UP*2.4
	prints.visible = step==1 and t.has("guide_at")
	hare.visible = prints.visible or (step==2 and body.position.distance_to(Town.ground(Lesson.HARE))<12)
	var flee := clampf((float(t.get("bolt_until",0))-now)/5,0,1)
	var run := sin(flee*PI)
	hare.position = Town.ground(Lesson.HARE+Vector2(-run*10,run*3))
	hare.position.y += absf(sin(now*12))*.27*run
	hare.rotation.y = -1.25 if flee>.5 else 1.25

static func guide(body,t: Dictionary,now: float) -> String:
	var has_blade: bool = t.get("blades",{}).has(body.stable_id)
	var where := Lesson.FIRE
	var line := "E at the fire for your sword"
	match int(t.step):
		0:
			if has_blade:
				where = Lesson.post(t)
				line = "Left click at the practice post"
		1:
			where = Lesson.MARKER
			line = "E at the trail marker south of camp"
			if t.has("guide_at"):
				where = Lesson.HARE
				line = "Walk the prints. Stop 4 m away."
				if float(t.get("bolt_until",0))>now:
					return "The hare bolted. Go back to the first print."
		2:
			where = Vector2(-241,39)
			line = "Follow Wren. E at the waystone"
		3:
			where = Vector2(-246,14)
			line = "Clear the glade"
			if t.has("glade_at"):
				where = Vector2(-244,38)
				line = "Everyone out through the gate"
		_:
			return Smith.Days.chapters[4].missions[int(t.step)].objective
	var d: Vector3 = Town.ground(where)-body.position
	return line+"  ·  %d m %s"%[d.length(),["E","SE","S","SW","W","NW","N","NE"][posmod(roundi(atan2(d.z,d.x)*4/PI),8)]]

static func tally(body,t: Dictionary) -> String:
	if int(t.step)==0:
		return "%s   ·   %d / 3 swings"%[t.get("blades",{}).get(body.stable_id,"Iron sword"),t.get("practice",0)]
	return "%d / 3 tracks"%t.get("track",0) if int(t.step)==1 else ""
