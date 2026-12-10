extends Camera3D
const SkyDriver = preload("res://world/sky/sky_driver.gd")
const Ground = preload("res://world/ground.gd")
var sky := SkyDriver.new()
var music := AudioStreamPlayer.new()
var time := 0.0
var look: Dictionary
var fade: Tween
var foreground_fps := 0

func setup(world: Node3D) -> void:
	world.add_child(self)
	foreground_fps = Engine.max_fps
	var window := get_window()
	window.focus_entered.connect(_set_focus.bind(true))
	window.focus_exited.connect(_set_focus.bind(false))
	_set_focus(window.has_focus())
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

# Multiple local copies can show the clearing while a family chooses their cards.
# Let the active window use the original frame rate and keep idle previews inexpensive.
func _set_focus(focused: bool) -> void:
	Engine.max_fps = foreground_fps if focused else 1

func _exit_tree() -> void:
	Engine.max_fps = foreground_fps

func _process(delta: float) -> void:
	time += delta
	var angle := -.39+time*.022
	position = Vector3(sin(angle)*8.3,1.83+.11*sin(time*.04),cos(angle)*8.3)
	look_at(Vector3(-2.0,1.95,0).rotated(Vector3.UP,angle))
	sky.apply(look,delta,time)
