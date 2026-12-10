extends Camera3D
const SkyDriver = preload("res://world/sky/sky_driver.gd")
const Ground = preload("res://world/ground.gd")
var sky := SkyDriver.new()
var music := AudioStreamPlayer.new()
var time := 0.0
var look: Dictionary
var fade: Tween

func setup(world: Node3D) -> void:
	world.add_child(self)
	add_child(sky)
	sky.setup(world.get_node("Lighting/Environment").environment,world.get_node("Lighting/LastLight"))
	look = SkyDriver.dusk_look()
	var road := PackedVector2Array()
	for pair: Array in preload("res://world/evening/first_evening.gd").chain.track:
		road.append(Vector2(pair[0],pair[1]))
	road.append(Vector2(2.6,1.6))
	Ground.set_paths(road)
	fov = 57
	add_child(music)
	music.bus = &"Music"
	music.stream = preload("res://audio/music/first_embers_banjo.ogg")
	music.finished.connect(music.play)
	music.volume_db = -60
	music.play()
	fade = create_tween()
	fade.set_parallel(true)
	fade.tween_property(music,"volume_db",-21.0,2.5)
	var crackle := world.get_node("Objects/hearth-01/Crackle") as AudioStreamPlayer3D
	crackle.volume_db = -60.0
	fade.tween_property(crackle, "volume_db", -9.0, 2.5)
	_process(0)
	make_current()

func _process(delta: float) -> void:
	time += delta
	var angle := -.39+time*.022
	position = Vector3(sin(angle)*8.3,1.83+.11*sin(time*.04),cos(angle)*8.3)
	look_at(Vector3(-2.0,1.95,0).rotated(Vector3.UP,angle))
	sky.apply(look,delta,time)
