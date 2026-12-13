extends Node
const Walk = preload("res://world/evening/schedule.gd")
@onready var session = get_parent()
var camera := Camera3D.new()
var where := OS.get_environment("PROOF")
var arrivals := {}
var closest := INF

func _ready() -> void:
	run.call_deferred()

func frame(target: Vector3, offset: Vector3) -> void:
	camera.position = target+offset
	camera.look_at(target)
	camera.make_current()

func still(id: String) -> void:
	assert(get_viewport().get_texture().get_image().save_jpg(where.path_join(id+".jpg"),.93)==OK)

func run() -> void:
	# Drain the title mix before freeing its camera in offline movie mode.
	if session.title_camera:
		session.title_camera.music.stop()
	for i in 4:
		await get_tree().process_frame
	session._host()
	NetTransport.gathering.play_seconds = 100
	NetTransport.Days.shortcut(NetTransport,"jump",2)
	NetTransport.gathering.play_seconds += 150
	NetTransport.Days.shortcut(NetTransport,"finish")
	NetTransport.gathering.play_seconds += 120
	for frame_no in 8:
		await get_tree().process_frame
	var view = session.evening_view
	var town: Dictionary = NetTransport.evening.data.town
	var cast := {"bramble":view.bramble,"clem":view.clem,"mayor":view.morning.mayor,"baxter":view.morning.baxter}
	session.add_child(camera)
	session.get_node("HUD").hide()
	session.get_node("HintLayer").hide()
	view.hud.hide()
	# Settle Baxter after the staged midday jump.
	NetTransport.gathering.play_seconds += 55
	camera.fov = 57
	print("ST1C CAMERA ",Engine.get_frames_drawn())
	for index in 12*120:
		var t := index/12.0
		if index==48:
			NetTransport.Days.shortcut(NetTransport,"finish")
			NetTransport.Days.shortcut(NetTransport,"finish")
		if index==12*49:
			NetTransport.Days.shortcut(NetTransport,"finish")
		var target: Vector3
		if t<4:
			frame(Vector3.ZERO,Vector3(0,14,3))
		elif t<40:
			target = cast.mayor.position
			frame(target,Vector3(-3,6,8))
		elif t<49:
			frame(Vector3(50,0,-6),Vector3(-6,5,8))
		elif t<75:
			target = cast.bramble.position.lerp(cast.clem.position,.4)
			frame(target,Vector3(-3,10,10))
		elif t<90:
			frame(Vector3(1,0,0),Vector3(-6,11,8))
		elif t<104:
			frame(cast.mayor.position,Vector3(-3,6,7))
		else:
			frame(Vector3(0,1,0),Vector3(-6,5,6))
		await RenderingServer.frame_post_draw
		if index==35:
			assert(Walk.phase(town,NetTransport.evening_time())=="midday")
			assert(cast.bramble.position.length()>8 and cast.clem.position.length()>8)
			still("midday")
		if index in [555,765,940,1070,1360]:
			still("walk-%04d"%index)
		if t>=49:
			var earlier := []
			for id: String in cast:
				var position_now: Vector3 = cast[id].position
				for pos: Vector3 in earlier:
					closest = minf(closest,Vector2(pos.x,pos.z).distance_to(Vector2(position_now.x,position_now.z)))
				earlier.append(position_now)
				if id=="baxter": continue
				var pose := Walk.pose(id,town,NetTransport.evening_time())
				if pose.seated and not arrivals.has(id):
					arrivals[id]=t-49
					print("ST1C arrived ",id," ",t-49," at ",position_now)
	print("ST1C nearest horizontal distance ",closest," dog ",town.dog)
	assert(arrivals.keys()==Walk.ORDER and absf(arrivals.clem-arrivals.bramble-10.0)<.2)
	assert(closest>.85)
	assert(town.dog.resting and town.dog.who=="local-1")
	print("ST1C PASS")
	camera.clear_current()
	# Returning to the title restarts the looped fire and banjo. Let the
	# movie mixer retire its playbacks before the last audio buffer.
	session._quitting = true
	await session._leave()
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D","AudioStreamPlayer2D"]:
		for audio in get_tree().root.find_children("*",kind,true,false):
			audio.stop()
			audio.stream = null
	for i in 12:
		await get_tree().process_frame
	get_tree().quit()
