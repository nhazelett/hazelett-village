extends Node
const Save = preload("res://persistence/world_save.gd")
const Town = preload("res://world/evening/village_morning.gd")
@onready var game = get_parent()
var path := OS.get_environment("PROOF")
var phase := OS.get_environment("PHASE")

func _ready() -> void:
	run.call_deferred()

func seed_cabin() -> void:
	var world := Save.new()
	assert(world.open_world())
	world.evening.data.index = 4
	world.evening.data.flags = {"wagon_arrived":1,"duet_at":44,"clem_present":true,"bright_fire":1}
	world.gathering.play_seconds = 190
	var town: Dictionary = world.evening.data.town
	town.welcomed = true
	town.start = 55
	town.hearth = {"level":2,"points":1}
	var plot: String = Town.plots(town).keys()[0]
	town.claims["local-1"] = {"name":"Nick","id":plot,"rect":Town.plots(town)[plot]}
	var layout := [["floor",0,0,0],["wall",0,-1,0],["wall",1,0,1],["doorway",0,1,2],["wall",-1,0,3],["flat_roof",0,0,0]]
	for i in layout.size():
		var part: Array = layout[i]
		world.object_changes["cabin-%d"%i] = {"op":"add","fields":{"kind":"building","piece":part[0],
			"pos":[part[1],2.4 if i==5 else 0,part[2]+7],"yaw":part[3]*PI*.5,"level":0,"open":false,"builder":"local-1","paid":{"wood":1,"stone":0}}}
	assert(world.save("legacy cabin"))
	world.events.close()
	assert(DirAccess.copy_absolute(ProjectSettings.globalize_path(Save.DIRECTORY+"/world.json"),path+"/original.json")==OK)

func shoot(key: String, target: Vector3, distance: float) -> void:
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = distance
	camera.position = target + Vector3(0,30,11)
	camera.look_at(target)
	camera.make_current()
	for frame in 6:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	assert(image.save_jpg(path+"/"+key+".jpg",.93)==OK)
	camera.queue_free()

func run() -> void:
	if phase == "before":
		seed_cabin()
	game._host()
	for frame in 22:
		await get_tree().process_frame
	assert(NetTransport.state == NetTransport.State.HOST)
	var prior: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path+"/original.json"))
	var town: Dictionary = NetTransport.evening.data.town
	assert(town.claims == prior.missions.town.claims)
	for id: String in prior.object_changes:
		assert(NetTransport.registry.changes[id] == prior.object_changes[id],id)
	var view = game.evening_view
	var cart: Vector3 = view.wagon.position
	print("ST1A ",phase," old cabin pieces=",prior.object_changes.size()," claims=",town.claims.size()," wagon=",cart," board=",view.board.position)
	if phase != "before":
		var opening = load("res://world/evening/opening.gd")
		assert(opening.lots(town).size()==1 and opening.lots(town)[0].id=="band_house")
		assert(cart.x>40 and view.wagon.ox.global_position.x>40)
		assert(view.board.position.length()>6 and NetTransport.registry.objects["stockpile-01"].pos[0]>6)
		var locked := phase=="locked"
		assert(opening.locked(town)==locked)
		assert(game.gear_rack.visible!=locked)
		if locked:
			assert(game.gear_rack.barrier.collision_layer==9)
		assert(NetTransport._world.save("proof"))
		print("ST1A locked=",locked," rack available=",game.gear_rack.visible)
	game.get_node("HUD").hide()
	game.get_node("HintLayer").hide()
	view.hud.hide()
	if phase=="locked":
		await shoot("trail",Vector3(-244,0,32),10)
	else:
		await shoot(phase,Vector3.ZERO,19)
		await shoot(phase+"-lots",Vector3(44,0,0),36)
	print("ST1A PASS ",phase)
	get_tree().quit()
