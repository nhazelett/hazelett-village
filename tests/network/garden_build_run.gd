extends "res://tests/network/evening_capture.gd"
const Fence = preload("res://world/fence_line.gd")
const Place = preload("res://world/build_placement.gd")
var scenario := OS.get_environment("HV_GARDEN_CASE")
var controls
var player
var world
var deny := ""
var last_id := ""
var failures := 0

func expect(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message+" (last build response: "+deny+")")

func surface(p: Vector2) -> Vector3:
	return Vector3(p.x,Build.Ground.height_at(p.x,p.y),p.y)

func run() -> void:
	if NetTransport.state!=NetTransport.State.HOST:
		get_tree().quit(1)
		return
	world = NetTransport.registry
	view = $Session.evening_view
	player = get_tree().get_first_node_in_group("local_player")
	player.set_physics_process(false)
	controls = $Session.construction
	controls.set_physics_process(false)
	controls.active = true
	add_child(lens)
	NetTransport.object_event.connect(func(row): last_id=row.target)
	NetTransport.build_hint.connect(func(why): deny=why)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if scenario=="restore":
		expect(NetTransport.evening.data.index==3,"Completed garden regressed on restart")
	elif scenario=="existing":
		finish_existing()
	else:
		await fresh_garden()
	print("GARDEN_RUN case=",scenario," stage=",NetTransport.evening.data.index," wood=",NetTransport.gathering.stockpile.wood," failures=",failures)
	NetTransport.leave()
	$Session._show_menu("")
	await get_tree().create_timer(.15).timeout
	get_tree().quit(int(failures>0))

func click(p: Vector2,pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	controls.aimed = true
	controls.aim = surface(p)
	controls.handle(event)

func line(a: Vector2,b: Vector2,drag: bool) -> void:
	var before: int = NetTransport.gathering.stockpile.wood
	controls.select("fence")
	click(a,true)
	if not drag:
		click(a,false)
		click(b,true)
	click(b,false)
	expect(NetTransport.gathering.stockpile.wood<before,"Fence run rejected %s to %s"%[a,b])

func swap(id: String) -> void:
	if not world.objects.has(id):
		expect(false,"Missing gate segment")
		return
	var before: int = NetTransport.gathering.stockpile.wood
	var segment: Dictionary = world.objects[id].duplicate(true)
	NetTransport.build("place","gate",Build.point(segment),0,id)
	expect(world.objects[id].piece=="gate" and world.objects[id].pos==segment.pos,"Gate did not replace the fence in place")
	expect(NetTransport.gathering.stockpile.wood==before+segment.paid.wood-Build.catalog.pieces.gate.cost.wood,"Incorrect gate receipt")

# Optional private playtest fixture, copied into the isolated profile by the runner.
func finish_existing() -> void:
	expect(NetTransport.evening.data.index>=2,"Expected the saved garden mission or later")
	var original := {}
	for id: String in world.objects:
		if world.objects[id].kind=="building":
			original[id]=world.objects[id].pos.duplicate()
	player.position = surface(Vector2(-6,14))+Vector3.UP
	var top := Vector2(-8.358,7.662)
	var bottom := Vector2(-8.358,11.662)
	var west := -9.72
	line(top,Vector2(west,top.y),true)
	line(bottom,Vector2(west,bottom.y),false)
	line(Vector2(west,bottom.y),Vector2(west,top.y),true)
	swap(last_id)
	for id: String in original:
		expect(world.objects.has(id) and world.objects[id].pos==original[id],"Existing piece moved")
	expect(NetTransport.evening.data.index==3,"Saved garden failed to advance")
	print("SAVED_BUILD_TRANSFORMS preserved=",original.size())

func steepest() -> Vector2:
	# Rank all whole-metre bed centers by local triangle slope. Check actual bed
	# clearance and each full guide edge, including reserved lots and resources.
	var ranked := []
	for x in range(-64,65):
		for z in range(-64,65):
			var p := Vector2(x,z)
			if p.length()>63:
				continue
			var center := surface(p)
			var gradient := Vector2(surface(p+Vector2(.01,0)).y-center.y,surface(p+Vector2(0,.01)).y-center.y)*100
			ranked.append([gradient.length_squared(),p])
	ranked.sort_custom(func(a,b): return a[0]>b[0])
	for candidate: Array in ranked:
		var p: Vector2 = candidate[1]
		var center := surface(p)
		var observer := center+Vector3(0,1,5)
		var plan := Place.resolve("garden_bed",center,0,"",Vector3.UP,world,player.get_world_3d().direct_space_state)
		if Build.validate(plan,world,NetTransport.gathering,observer,[observer],false,player.stable_id)!="":
			continue
		var corners := Fence.guide(plan,world)
		var clear := true
		for i in 4:
			var plans := Fence.plans(corners[i],corners[(i+1)%4],world,false)
			if Fence.check(plans,world,NetTransport.gathering,observer,[observer],player.stable_id)!="":
				clear = false
				break
		if clear:
			print("STEEPEST center=",p," grade=",sqrt(candidate[0]))
			return p
	return Vector2.INF

func photo(id: String,eye: Vector3,center: Vector3,fov: float) -> void:
	if folder!="":
		await shot(id,eye,center,fov)

func fresh_garden() -> void:
	if scenario=="legacy":
		var old := {}
		for ix in range(-39,40):
			for iz in range(-39,40):
				old[Build.Ground.vertex_key(ix*2,iz*2)] = Build.Ground.legacy_vertex(ix*2,iz*2)
		Build.Ground.pins = old
		$Session/World/Floor.refresh()
		world.load_layers()
		$Session/World/Objects.display(world,NetTransport.gathering)
		await get_tree().physics_frame
		await get_tree().physics_frame
	NetTransport.gathering.stockpile = {"wood":100,"stone":40}
	NetTransport.evening.data.index = 2
	NetTransport.evening.configure_sites(world)
	NetTransport.evening.recheck(world,player.stable_id,[player.stable_id],0,[0,0,0],1)
	NetTransport._publish_evening()
	if scenario!="legacy" and folder!="":
		view.hud.hide()
		$Session/HUD.hide()
		await photo("village-dusk",Vector3(12,10,22),Vector3(0,.5,0),57)
		$Session/HUD.show()
		view.hud.show()
	var p := steepest()
	if not p.is_finite():
		expect(false,"No suitable garden site")
		return
	var center := surface(p)
	player.position = center+Vector3(0,1,5)
	NetTransport.build("place","garden_bed",center,0,"")
	if not world.objects.has(last_id) or world.objects[last_id].get("piece")!="garden_bed":
		expect(false,"Could not plant bed")
		return
	expect(NetTransport.evening.data.index==3,"The bed alone should finish the garden")
	var corners := Fence.guide(world.objects[last_id],world)
	view.queue.clear()
	view.bubble.hide()
	view.tracker.hide()
	await photo("garden-guide",center+Vector3(6,5,7),center,42)
	view.tracker.show()
	var first := ""
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i+1)%4]
		if i==1 and scenario=="legacy":
			var plans := Fence.plans(a,b,world,true)
			controls.preview_fence(plans,"")
			controls.help.show()
			var middle := surface((a+b)*.5)+Vector3.UP*.42
			view.tracker.hide()
			await photo("slope-fence-run",middle+Vector3(3.7,4.0,-.8),middle,64)
			view.tracker.show()
			controls.clear_preview()
			controls.help.hide()
		line(a,b,i%2==0)
		if i==0:
			var midpoint: Vector2 = (a+b)*.5
			var distance := INF
			for id: String in world.objects:
				var piece: Dictionary = world.objects[id]
				if piece.get("piece")=="fence":
					var delta := Fence.flat(Build.point(piece)).distance_to(midpoint)
					if delta<distance:
						distance = delta
						first = id
	swap(first)
	expect(NetTransport.evening.data.index==3,"Completed garden failed")
	view.queue.clear()
	view.bubble.hide()
	await photo("completed-garden",center+Vector3(6,4,-7),center+Vector3.UP*.35,44)
	# A sloping gate must still swing after the segment has been replaced.
	var gate: Dictionary = world.objects[first]
	# Measure reach in 3D. A 2.3 m horizontal offset on the steepest
	# eligible bank can put the player's center past the 3.2 m use radius.
	var stand := Fence.flat(Build.point(gate))+Vector2(0,-1.3).rotated(-gate.yaw)
	player.position = surface(stand)+Vector3.UP*.93
	await get_tree().physics_frame
	await get_tree().physics_frame
	expect(player.position.distance_to(Build.point(gate))<=3.2,"Gate test player out of reach")
	NetTransport.build("door","",Build.point(gate),0,first)
	expect(world.objects[first].open,"Gate would not open on this slope")
	NetTransport.build("door","",Build.point(gate),0,first)
	expect(not world.objects[first].open,"Gate would not latch")
	if scenario!="legacy" and folder!="":
		view.hud.hide()
		$Session/HUD.hide()
		await support_photos()

func support_photos() -> void:
	var p := surface(Vector2(-4,13))
	place("floor",p+Vector3.UP*1.32)
	place("floor",p+Vector3(2,1.32,0))
	await photo("log-piers",p+Vector3(-4,2.3,5),p+Vector3(.6,.7,0),38)
	p = surface(Vector2(5,-12))
	for x in [0,2]:
		for z in [0,2]:
			place("floor",p+Vector3(x,3.1,z))
	await photo("stilted-deck",p+Vector3(-6,3.7,7),p+Vector3(.8,1.65,.8),45)
	controls.select("floor")
	var anchor: Dictionary = world.objects[last_id]
	var plan := Build.snap("floor",Build.point(anchor)+Vector3.RIGHT*.93,0,anchor,world)
	controls.ghost.transform = Transform3D(Build.visual_basis(plan),Build.point(plan))
	controls.ghost.material_override = controls.valid_mat
	controls.ghost.show()
	controls.preview_supports(plan,controls.valid_mat)
	controls.support_view.show()
	expect(not controls.support_view.parts.is_empty(),"Preview omitted supports")
	await photo("supported-ghost",p+Vector3(9,4.7,7),p+Vector3(2,1.7,1),45)
