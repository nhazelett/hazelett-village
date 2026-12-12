extends Node3D
## Offline review using the game's models, shader, sky and absolute clock.
const Ground = preload("res://world/ground.gd")
const Pair = preload("res://wonders/whale_pair.gd")
const SkyDriver = preload("res://world/sky/sky_driver.gd")
const FPS := 24
const START := 26.0
var rig := Camera3D.new()
var whales := Pair.new()
var clouds := SkyDriver.Dressing.new()
var sky := SkyDriver.new()


func _ready() -> void:
	var lighting := preload("res://world/clearing_light.tscn").instantiate()
	add_child(lighting)
	add_child(Ground.new())
	add_child(sky)
	add_child(clouds)
	clouds.set_process(false)
	sky.setup(lighting.get_node("Environment").environment, lighting.get_node("LastLight"))
	add_child(whales)
	add_child(rig)
	rig.make_current()
	var folder := OS.get_environment("WHALE_REEL")
	var score := FileAccess.open(folder + "/calls.txt", FileAccess.WRITE)
	for cue: Array in Pair.Calls.SCORE:
		var t := float(cue[0]) - START
		if t < 0.0 or t >= 30.0:
			continue
		var wav := Pair.Calls.make_voice(cue[1], cue[2])
		var path := folder + "/voice-%d.wav" % cue[0]
		if wav.save_to_wav(path) != OK:
			get_tree().quit(1)
			return
		score.store_line("%s %s %s" % [path, t, cue[3]])
	score.close()
	shot(START)
	await get_tree().process_frame
	for i in 30 * FPS:
		shot(START + float(i) / FPS)
		await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		if frame.save_png(folder + "/%04d.png" % i) != OK:
			get_tree().quit(1)
			return
		if i % 48 == 0:
			print("Flight frame ", i)
	print("FLIGHT_OK")
	get_tree().quit()


func shot(t: float) -> void:
	clouds.drift.rotation.y = t * .0035
	sky.apply(SkyDriver.look(105.0 + t), -1.0, t)
	whales.fly(t, false)
	var a := whales.mother.position
	var b := whales.calf.position
	var aim := a.lerp(b, .42)
	if t < 33.0:
		# A view from the valley.
		rig.position = Vector3(3, Ground.height_at(3, 81) + 2.5, 81)
		rig.fov = 28.0 - (t - START) * .72
	elif t < 40.0:
		# At cloud height the little one draws closer.
		rig.position = aim + Vector3(11.0 + (t - 33.0)*1.7, -10.5 + (t - 33.0) * 0.65, 55)
		rig.fov = 30.0
	elif t < 47.0:
		# Mother's call and the answering voice.
		aim += Vector3(2.65, -0.85, 0.0)
		rig.position = aim + Vector3(31.0 - (t - 40.0)*2.0, -3.8, 29.0)
		rig.fov = 29.4
	else:
		# The wide turn.
		rig.position = aim + Vector3(-6.0 - (t - 47.0)*2.9, -12.0, 46.0 + (t - 47.0)*2.0)
		rig.fov = 28.0
	rig.look_at(aim, Vector3.UP)
