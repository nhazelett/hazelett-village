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
	var combat = net.combat
	assert(combat.destinations()==[0])
	if server:
		await wait_tick()
		var p: Vector3 = combat.locations.wood_gate
		combat._relocate(1,p+Vector3.UP,"get_up")
		combat._light(1,"wood_gate")
		assert(combat.lit.has("wood_gate"))
		var check := preload("res://persistence/world_save.gd").new()
		assert(check.open_world())
		assert(check.combat.lit.has("wood_gate"))
		print("Stone lit and reloaded")
		var guest: int = net._links.keys()[0]
		var actor = combat.get_vitals(guest)
		actor.health = 0
		actor.stamina = 0
		combat._start_hold(guest,"respawn",-1)
		combat._clock += 10
		combat._advance_hold(guest)
		assert(actor.health==actor.maximum_health() and actor.stamina==actor.maximum_stamina())
		assert(combat._position(guest).distance_to(p)<3)
		print("Restored both vitals at gate")
	else:
		while not combat.lit.has("wood_gate"):
			await wait_tick()
		assert(combat.destinations()==[0,1])
		while net._bodies[net._local_peer].position.distance_to(combat.locations.wood_gate)>=3:
			await wait_tick()
		print("Shared light and placement received")
