extends Node
## Command file bridge used only by the disposable four-process story test.
@onready var game = get_parent()
var folder := OS.get_environment("PROOF")
var seat: int
var seen := -1
const Work = preload("res://world/evening/projects.gd")
const Town = Work.Town
var busy := false

func _ready() -> void:
	seat = SessionLog.arguments.instance
	if seat==1:
		RenderingServer.frame_post_draw.connect(frame)
	NetTransport.build_hint.connect(func(line): hint = line; print("FAM check ",line))
	connect_game.call_deferred()

func connect_game() -> void:
	game.address_field.text = "127.0.0.1"
	var launch: Callable = game._host if seat==1 else game._join.bind(true)
	game._begin(launch)
	if game.panels.page=="card":
		game.panels.name_field.text = ["Juniper","Ash","Rowan","Fern","Oak","Cedar","Ivy","Pine"][seat-1]
		game.panels.creator.randomize_look()
		game.panels.apply_card.disabled = false
		print("FAM porch ",seat," ",game.panels.creator.look)
		await get_tree().create_timer(2.6 if seat==1 else .4).timeout
		game.panels.apply_card.pressed.emit()

func write(name_tag: String, data: Dictionary) -> void:
	var path := folder.path_join(name_tag+"-%d.json"%seat)
	var temp := FileAccess.open(path+".tmp",FileAccess.WRITE)
	temp.store_string(JSON.stringify(data))
	temp.close()
	DirAccess.rename_absolute(path+".tmp",path)

func _process(_delta: float) -> void:
	if busy or NetTransport.state not in [NetTransport.State.HOST,NetTransport.State.CLIENT]:
		return
	var town: Dictionary = NetTransport.evening.data.town
	var now := NetTransport.evening_time()
	var body = get_tree().get_first_node_in_group("local_player")
	if not body or not town.has("chapter"):
		return
	var status := {"day":town.chapter,"step":town.step,"phase":NetTransport.Days.block(town,now),
		"beds":town.sleeping.size(),"peers":NetTransport._bodies.size(),"ready":seen,"welcome":NetTransport.welcome_active()}
	status.merge({"actor":body.stable_id,"near":NetTransport.nearby_speaker(body.position),
		"wood":NetTransport.gathering.stockpile.wood,"stone":NetTransport.gathering.stockpile.stone,
		"carry":town.has("carrier"),"brace":town.has("brace"),"letter":town.get("letter",false),
		"band":Work.stage(town,"band"),"cottage":Work.stage(town,"cottage"),"pins":town.get("ribbons",0),
		"park":NetTransport.evening.position_of("park"),"held":Input.is_action_pressed("gather_once")})
	var built := {}
	for id: String in NetTransport.registry.changes:
		var obj: Dictionary = NetTransport.registry.objects.get(id,{})
		if obj.get("kind")=="building":
			built[id] = obj.piece
	var story: Dictionary = NetTransport.evening.data
	status.merge({"name":body.player_name,"look":body.look,"at":[body.position.x,body.position.z],
		"index":story.index,"lit":story.lit.size(),"spawn":story.spawn,"road":NetTransport.evening.road(),
		"built":built,"food":NetTransport.gathering.stockpile.get("food",0),"claims":town.claims,
		"seeds":NetTransport.seed_choices,"planted":NetTransport.gathering.farm.plots.size(),
		"gear":body.gear,"battle":battle,"down":body.downed,"gates":town.get("story_gates",false),
		"hint":hint,"open":body.controls_enabled,"mayor":Work.ready(town,now) if int(town.chapter)==2 and int(town.step)==2 else false})
	status.merge({"ore":NetTransport.gathering.stockpile.get("ore",0),"heat":town.get("heat",0),
		"forge":town.get("smith_site",[]),"cost":town.get("forge_cost",0),"scene":game.evening_view.talk.who})
	status.merge({"blades":town.get("blades",{}),"practice":town.get("practice",0),"track":town.get("track",0),
		"guide":town.has("guide_at"),"rack":game.gear_rack.visible,"stone_lit":NetTransport.combat.lit.has("wood_gate")})
	status["wall"] = is_instance_valid(game.gear_rack.barrier) and game.gear_rack.barrier.visible
	status["cleared"] = town.has("glade_at")
	status["guardian"] = town.get("guardian",false)
	status["smith_level"] = NetTransport.Smith.level(town)
	status["foes"] = {}
	if seat==1:
		for id: String in NetTransport.critters.brains:
			var brain = NetTransport.critters.brains[id]
			if brain.zone.begins_with("whisperwood") and brain.health>0:
				status.foes[id] = [brain.health,brain.position.x,brain.position.z]
	var oak = NetTransport.critters.views.get("whisperwood-stump")
	status["oak"] = oak.health if is_instance_valid(oak) else -1
	if is_instance_valid(oak):
		status["oak_at"] = [oak.position.x,oak.position.z]
	status["preview"] = town.get("stump_preview",false)
	write("state",status)
	var path := folder.path_join("command.json")
	if not FileAccess.file_exists(path):
		return
	var raw := FileAccess.get_file_as_string(path)
	if raw.is_empty():
		return
	var cmd: Dictionary = JSON.parse_string(raw)
	if int(cmd.serial)<=seen or not cmd.seats.any(func(value): return int(value)==seat):
		return
	busy = true
	print("FAM command ",seat," ",cmd," ",status.phase," ",status.step)
	match cmd.action:
		"finish_step":
			NetTransport.Days.shortcut(NetTransport,"finish")
		"toggle":
			NetTransport.Days.shortcut(NetTransport,"gates")
		"measure":
			var samples := []
			var last := Time.get_ticks_usec()
			for n in 60:
				await RenderingServer.frame_post_draw
				var stamp := Time.get_ticks_usec()
				samples.append((stamp-last)*.001)
				last = stamp
			samples.sort()
			print("FRAME_MS ",cmd.place," median ",samples[30]," p95 ",samples[56])
		"practice_save":
			if seat==1 and NetTransport._bodies.size()==1:
				NetTransport._capture(body)
				NetTransport.critters.capture()
				assert(NetTransport._world.save("practice start"))
				var file := FileAccess.open(folder.path_join("practice-"+str(seen)+".json"),FileAccess.WRITE)
				file.store_string(FileAccess.get_file_as_string("user://worlds/hazelett/world.json"))
				file.close()
		"oak":
			NetTransport.critters.preview_stump()
		"recover":
			for peer: int in NetTransport._bodies:
				if NetTransport.combat.is_down(peer):
					NetTransport.combat._start_hold(peer,"respawn",-1)
			await get_tree().create_timer(4).timeout
		"stone":
			NetTransport.combat._light(1,"wood_gate")
		"duel_stump":
			await duel_stump(body,cmd.defend)
		"close":
			if cmd.id=="whisperwood-stump":
				body.orbit.pitch = -.24
			var target = NetTransport.critters.brains[cmd.id]
			var index := 0
			for peer: int in NetTransport._bodies:
				var p := Vector2(target.position.x,target.position.z)+Vector2(0,1.86 if target.species=="old_stump" else (2.1 if target.species=="mossback" else 1.37)).rotated(index*TAU/NetTransport._bodies.size())
				index += 1
				jump(peer,Town.ground(p)+Vector3.UP*.95)
			await get_tree().create_timer(.3).timeout
		"hit":
			var target = NetTransport.critters.views.get(cmd.id)
			if is_instance_valid(target):
				body.lock.set_target(target)
				var taps := int(cmd.get("taps",1))
				for n in taps:
					Input.action_press("gather_click")
					await get_tree().physics_frame
					await get_tree().physics_frame
					Input.action_release("gather_click")
					await get_tree().create_timer(.38 if n+1<taps else .78).timeout
				body.lock.release()
		"strike_post":
			var at := NetTransport.Lesson.post(town)
			jump(1,Town.ground(at+Vector2(0,1.58))+Vector3.UP*.95)
			body.rotation.y = 0
			body.orbit.yaw = 0
			await get_tree().create_timer(.42).timeout
			Input.action_press("gather_click")
			await get_tree().physics_frame
			await get_tree().physics_frame
			Input.action_release("gather_click")
			await get_tree().create_timer(1.1).timeout
		"jump_day":
			NetTransport.Days.shortcut(NetTransport,"jump",int(cmd.day))
		"next":
			if game.evening_view.talk.active:
				game.evening_view.talk.advance()
		"party":
			var index := 0
			for peer: int in NetTransport._bodies:
				var p := Town.point(cmd.xy)+Vector2.from_angle(index*TAU/NetTransport._bodies.size())*float(cmd.get("radius",1.55))
				jump(peer,Town.ground(p)+Vector3.UP*.95)
				index += 1
			await get_tree().create_timer(.85).timeout
		"photo":
			var cam := Camera3D.new()
			add_child(cam)
			cam.global_position = Town.ground(Vector2(cmd.eye[0],cmd.eye[2]))+Vector3.UP*float(cmd.eye[1])
			cam.look_at(Town.ground(Vector2(cmd.aim[0],cmd.aim[2]))+Vector3.UP*float(cmd.aim[1]))
			cam.fov = float(cmd.get("fov",45))
			cam.make_current()
			await get_tree().create_timer(.45).timeout
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_jpg(folder.path_join(cmd.key+".jpg"),.89)==OK)
			cam.queue_free()
			if game.evening_view.talk.active:
				game.evening_view.talk.camera.make_current()
			else:
				body.orbit.camera.make_current()
		"midday":
			var elapsed := fposmod(NetTransport.evening_time()-float(town.start),600.0)
			NetTransport.gathering.play_seconds += fposmod(100-elapsed,600.0)
			NetTransport._publish_evening()
		"age":
			NetTransport.gathering.play_seconds += float(cmd.seconds)
			NetTransport._publish_evening()
		"bed":
			NetTransport.converse("bed")
		"move":
			jump(1,Town.ground(Town.point(cmd.xy))+Vector3.UP*.95)
			await get_tree().create_timer(.8).timeout
		"home":
			var spawn: Array = NetTransport.evening.data.spawn
			assert(spawn.size()==3)
			var index := 0
			for peer: int in NetTransport._bodies:
				var point := Vector3(spawn[0],spawn[1],spawn[2])+Vector3(.46 if index%2==1 else -.46,0,.46 if index>=2 else -.46)
				index += 1
				jump(peer,point)
			await get_tree().create_timer(.9).timeout
		"site":
			var point := Town.point(NetTransport.evening.position_of("bramble"))
			jump(1,Town.ground(point+Vector2(0,1.85))+Vector3.UP*.95)
		"work":
			var material: String = "wood" if cmd.kind=="pine" else "stone"
			var attempts := 0
			while NetTransport.gathering.stockpile[material]<int(cmd.goal) and attempts<1:
				attempts += 1
				var used := []
				var round_targets := {}
				for peer: int in NetTransport._bodies:
					var best := INF
					var chosen := ""
					var aim := Vector2.RIGHT.rotated(TAU*round_targets.size()/4)*35
					for id: String in NetTransport.registry.objects:
						var obj: Dictionary = NetTransport.registry.objects[id]
						if obj.kind!=cmd.kind or id in used or NetTransport.gathering.site_for(id,obj).has("regrow_at"):
							continue
						var gap := Town.point([obj.pos[0],obj.pos[2]]).distance_squared_to(aim)
						if gap<best and not NetTransport.gathering.blocked(obj):
							best = gap
							chosen = id
					if chosen.is_empty():
						continue
					used.append(chosen)
					round_targets[peer] = chosen
					var at := NetTransport.Build.point(NetTransport.registry.objects[chosen])
					jump(peer,Town.ground(Vector2(at.x,at.z+1.72))+Vector3.UP*.95)
				await get_tree().create_timer(.8).timeout
				for i in 5:
					var due := Time.get_ticks_msec()+NetTransport.Gathering.swing_ms()+10
					for peer: int in round_targets:
						NetTransport._accept_gather(peer,round_targets[peer],false)
					while Time.get_ticks_msec()<due:
						await get_tree().process_frame
				print("FAM gathered ",material," ",NetTransport.gathering.stockpile)
		"piece":
			var aim := Town.ground(Town.point(cmd.xy))+Vector3.UP*float(cmd.get("height",0))
			NetTransport.build("place",cmd.piece,aim,0,cmd.get("anchor",""))
			await get_tree().create_timer(.35).timeout
		"seed":
			for id: String in NetTransport.Gathering.Farm.bushes():
				var pos: Vector3 = NetTransport.Gathering.Farm.bushes()[id]
				if not NetTransport.Gathering.Farm.clear_site(pos,NetTransport.registry):
					continue
				jump(1,pos+Vector3(0,.95,1.55))
				await get_tree().create_timer(.42).timeout
				NetTransport.tend(id,"")
				if not NetTransport.seed_choices.is_empty():
					break
		"crop":
			var farm = NetTransport.gathering.farm
			if cmd.harvest:
				farm.offset += NetTransport.Gathering.Farm.DayCycle.CYCLE+1
			NetTransport.tend(cmd.id,"" if cmd.harvest else NetTransport.seed_choices[0])
		"gear":
			NetTransport.select_gear("sword",{"whole":5})
		"fight":
			await duel(body,cmd.species)
		"trail":
			var areas = preload("res://world/world_areas.gd")
			jump(1,Town.ground(areas.threshold+Vector2(0,17))+Vector3.UP*.95)
			body.orbit.yaw = 0
			await get_tree().create_timer(.6).timeout
			# Software rendering can spend several real seconds per simulated second.
			var start := Engine.get_physics_frames()
			var end := Time.get_ticks_msec()+42000
			var ticks := Engine.physics_ticks_per_second
			print("FAM trail start ",body.position)
			Input.action_press("walk_forward")
			while body.position.z>areas.threshold.y+.55 and Time.get_ticks_msec()<end:
				if (Engine.get_physics_frames()-start)%ticks==0:
					print("FAM trail ",Engine.get_physics_frames()-start," ",body.position)
				if Engine.get_physics_frames()-start>ticks*12:
					break
				body.orbit.yaw = 0
				await get_tree().physics_frame
			Input.action_release("walk_forward")
			print("FAM trail end ",Engine.get_physics_frames()-start," ",body.position)
		"claim":
			for edges: Array in Town.plots(town).values():
				if Town.free_plot(town,edges,NetTransport.registry):
					jump(1,Town.ground(Town.marker(edges))+Vector3.UP*.95)
					await get_tree().create_timer(.65).timeout
					NetTransport.converse(NetTransport.nearby_speaker(body.position))
					break
		"pin":
			var i := int(cmd.i)
			var target := Town.ground(Town.point(Work.sites.poles[i]))
			jump(1,target+Vector3.UP*.95+Vector3.BACK)
			await get_tree().create_timer(.65).timeout
			NetTransport.converse("job-pin%d"%i)
		"align":
			body.orbit.yaw = float(cmd.yaw)
		"hold":
			Input.action_press("gather_once")
			var press := InputEventAction.new()
			press.action = &"gather_once"
			press.pressed = true
			assert(game.evening_view.handle(press,body.position))
		"release":
			Input.action_release("gather_once")
		"help":
			NetTransport.converse(cmd.get("task",status.near),cmd.get("request",""))
		"quit":
			# The observer used to tear down the tree in the very frame
			# that leave queued player nodes for deletion. Drain those
			# frees and the audio mix before ending this test process.
			game._quitting = true
			game.hint.persist()
			await game._leave()
			for kind in ["AudioStreamPlayer","AudioStreamPlayer3D","AudioStreamPlayer2D"]:
				for audio in get_tree().root.find_children("*",kind,true,false):
					audio.stop()
					audio.stream = null
			for tick in 12:
				await get_tree().process_frame
			get_tree().quit()
			return
	seen = int(cmd.serial)
	busy = false


var battle := {}
var last_frame := -1000
var frame_id := 0
var mark := ""
var hint := ""

func frame() -> void:
	if Time.get_ticks_msec()-last_frame<190 and not FileAccess.file_exists(folder.path_join("full-rate")):
		return
	last_frame = Time.get_ticks_msec()
	var path := folder.path_join("record")
	if not FileAccess.file_exists(path):
		return
	var key := FileAccess.get_file_as_string(path).strip_edges()
	if key.is_empty():
		return
	if mark!=key:
		mark = key
		frame_id = 0
	frame_id += 1
	var file := OS.get_environment("FRAMES").path_join("%s-%05d.jpg"%[mark,frame_id])
	assert(get_viewport().get_texture().get_image().save_jpg(file,.88)==OK)

func jump(peer: int, point: Vector3) -> void:
	NetTransport._motion[peer].position = point
	NetTransport._bodies[peer].correct_pose(point,0)
	if peer!=1:
		NetTransport.correct_move.rpc_id(peer,point,0)
	else:
		NetTransport._bodies[peer].orbit.yaw = 0

func duel(body, species: String) -> void:
	battle = {"species":species,"hits":0}
	var mob = null
	for candidate in NetTransport.critters.brains.values():
		if candidate.species==species and candidate.health>0 and not candidate.zone.is_empty():
			mob = candidate
			break
	if not mob:
		print("FAM missing ",species)
		return
	var start: float = mob.health
	var attacks := 0
	while mob.health>0 and attacks<10 and not body.downed:
		if body.position.distance_to(mob.position)>2.25:
			var point := Town.ground(Vector2(mob.position.x,mob.position.z+1.48))
			jump(1,point+Vector3.UP*.95)
			await get_tree().create_timer(.20).timeout
		var actor = NetTransport.critters.views.get(mob.id)
		if is_instance_valid(actor):
			body.lock.set_target(actor)
		attacks += 1
		Input.action_press("gather_click")
		await get_tree().physics_frame
		await get_tree().physics_frame
		Input.action_release("gather_click")
		await get_tree().create_timer(.8).timeout
		print("FAM swing ",mob.id," ",start," -> ",mob.health," control ",body.controls_enabled)
	battle = {"species":species,"zone":mob.zone,"before":start,"after":mob.health,"hits":body.gear.hits.sword}
	body.lock.release()

# One approach on foot. Only normal local inputs after staging at six metres.
# Use the client warning and its local animation clock, never the host's strike.
func duel_stump(body, defend: bool) -> void:
	var view = NetTransport.critters.views["whisperwood-stump"]
	body.lock.set_target(view)
	body.orbit.yaw = body.lock.facing_yaw(body.position)
	var start := Time.get_ticks_msec()
	var next := 0
	var handled := -INF
	var pressed := ""
	var closest := INF
	var furthest := 0.0
	var origin: Vector3 = view.position
	while is_instance_valid(view) and view.health>0 and not body.downed and Time.get_ticks_msec()-start<95000:
		await get_tree().process_frame
		body.orbit.pitch = -.25
		if pressed!="":
			Input.action_release(pressed)
			pressed = ""
		if not is_instance_valid(view) or view.health<=0 or body.downed:
			break
		furthest = maxf(furthest,origin.distance_to(view.position))
		var gap := Vector2(body.position.x-view.position.x,body.position.z-view.position.z).length()
		closest = minf(closest,gap)
		var active: bool = view.attack_phase=="active"
		var warning: bool = view.attack_phase=="windup" or active
		var now := Time.get_ticks_msec()
		var age: float = view._clock-view._phase_at
		var due: float = view._impact*view._phase_duration-age if active else view._phase_duration-age+.25
		if gap>2.05 and not (defend and warning and due<.42):
			Input.action_press("walk_forward")
		else:
			Input.action_release("walk_forward")
		if defend and warning and due<.71:
			if active and due<=.14 and due>0 and view._phase_at>handled+.5:
				handled = view._phase_at
				pressed = "block" if view.telegraph_kind=="gold" else "dodge"
				next = now+400
		elif gap<2.36 and now>=next:
			pressed = "gather_click"
			next = now+380
		if not pressed.is_empty():
			Input.action_press(pressed)
	for key in ["walk_forward","block","dodge","gather_click"]:
		Input.action_release(key)
	body.lock.release()
	print("DUEL defend=",defend," down=",body.downed," health=",NetTransport.combat.get_vitals(1).health," boss=",view.health if is_instance_valid(view) else 0," closest=",closest," walk=",furthest," ms=",Time.get_ticks_msec()-start)
