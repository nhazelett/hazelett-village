extends Node
## Command file bridge used only by the disposable four-process story test.
@onready var game = get_parent()
var folder := OS.get_environment("PROOF")
var seat: int
var seen := -1
var busy := false

func _ready() -> void:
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
