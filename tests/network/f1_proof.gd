extends Node3D
var net = NetTransport
var server := OS.get_environment("PROBE")=="host"

func _ready() -> void:
	var objects := Node3D.new()
	objects.name = "Objects"
	add_child(objects)
	var players := Node3D.new()
	players.name = "Players"
	add_child(players)
	var spawner := MultiplayerSpawner.new()
	spawner.name = "Spawner"
	add_child(spawner)
	spawner.spawn_path = NodePath("../Players")
	net.bind_world(spawner,players)
	add_child(preload("res://world/ground.gd").new())
	run.call_deferred()

func wait_tick() -> void:
	await get_tree().create_timer(.15).timeout

func run() -> void:
	if server:
		net.host("First",1)
	else:
		net.join("127.0.0.1","Second",2,true)
	while net._bodies.size()<2:
		await wait_tick()
	print("Both characters present ",server)
	await wait_tick()
	await exercise()
	print("PEER OK ",server)
	await get_tree().create_timer(2.0 if server else .5).timeout
	net.leave()
	await wait_tick()
	get_tree().quit()

func exercise() -> void:
	var farm = net.gathering.farm
	if server:
		var a: Vector3 = net._bodies[1].position
		var b: Vector3 = net._bodies[net._links.keys()[0]].position
		print("START ",a,b)
		var p := a.lerp(b,.5)
		net.registry.objects["testbed"] = {"piece":"garden_bed","pos":[p.x,p.y,p.z]}
		net._world.combat.add(net._bodies[1].stable_id,{"kind":"seed","id":"carrots","count":1})
		net.tend("testbed","carrots")
		assert(farm.plots.has("testbed"))
		var check := preload("res://persistence/world_save.gd").new()
		assert(check.open_world())
		assert(check.gathering.farm.plots.has("testbed"))
		print("PLANTED and reloaded")
		await get_tree().create_timer(1.5).timeout
		farm.plots.testbed.at -= 601.0
		net._send_farm(net._links.keys()[0])
		await wait_tick()
	else:
		while not farm.plots.has("testbed"):
			await wait_tick()
		assert(not farm.ready("testbed",farm.now()))
		print("Guest sees planted bed")
		while not farm.ready("testbed",farm.now()):
			await wait_tick()
		net.tend("testbed","")
		net.tend("testbed","")
	while not net.gathering.stockpile.has("food"):
		await wait_tick()
	assert(net.gathering.stockpile.food==3 and not farm.plots.has("testbed"))
	print("SHARED HARVEST ",net.gathering.stockpile)
