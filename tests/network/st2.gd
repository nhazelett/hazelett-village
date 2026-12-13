extends Node
## Command file bridge used only by the disposable four-process story test.
@onready var game = get_parent()
var folder := OS.get_environment("PROOF")
var seat: int
var seen := -1
const Work = preload("res://world/evening/projects.gd")
const Town = Work.Town
var cam := Camera3D.new()
var busy := false

func _ready() -> void:
	add_child(cam)
	seat = SessionLog.arguments.instance
	connect_game.call_deferred()

func connect_game() -> void:
	game.name_field.text = "Camper %d"%seat
	if seat == 1:
		game._host()
	else:
		game.address_field.text = "127.0.0.1"
		game._join(true)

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
	write("state",status)
	var path := folder.path_join("command.json")
	if not FileAccess.file_exists(path):
		return
	var cmd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if int(cmd.serial)<=seen or not cmd.seats.any(func(value): return int(value)==seat):
		return
	busy = true
	print("STORY ",seat," ",cmd," ",status)
	match cmd.action:
		"finish","dusk","morning","jump":
			NetTransport.Days.shortcut(NetTransport,cmd.action,int(cmd.get("day",0)))
		"age":
			NetTransport.gathering.play_seconds += float(cmd.seconds)
			NetTransport._publish_evening()
		"bed":
			NetTransport.converse("bed")
		"stock":
			NetTransport.gathering.stockpile.wood = int(cmd.wood)
			NetTransport.gathering.stockpile.stone = int(cmd.stone)
			for peer: int in NetTransport._bodies:
				NetTransport._send_farm(peer)
		"move":
			var xy: Vector2
			if cmd.where=="flag":
				for edges: Array in Town.plots(town).values():
					if Town.free_plot(town,edges,NetTransport.registry):
						xy = Town.marker(edges)
						break
			else:
				xy = Town.point(cmd.xy)
			for peer: int in NetTransport._bodies:
				var player = NetTransport._bodies[peer]
				if cmd.actor==player.stable_id:
					var p := Town.ground(xy)+Vector3.UP*.95
					NetTransport._motion[peer].position = p
					player.correct_pose(p,0)
					if peer!=1:
						NetTransport.correct_move.rpc_id(peer,p,0)
			await get_tree().create_timer(.85).timeout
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
		"preview":
			var preview := town.duplicate(true)
			preview.chapter = int(cmd.day)
			game.evening_view.projects.rebuild(preview,game.evening_view.board)
		"camera":
			var target := Town.ground(Town.point(cmd.xy))+Vector3.UP
			cam.position = target+Vector3(cmd.offset[0],cmd.offset[1],cmd.offset[2])
			cam.look_at(target)
			cam.make_current()
		"shot":
			for i in 8:
				await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_jpg(folder.path_join(cmd.key+".jpg"),.9)==OK)
		"quit":
			NetTransport.leave()
			get_tree().quit()
			return
	seen = int(cmd.serial)
	busy = false
