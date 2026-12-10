extends Node
## Disposable completed-duet fixture for the multiplayer acceptance run.
func _ready() -> void:
	var save := preload("res://persistence/world_save.gd").new()
	if not save.open_world():
		get_tree().quit(1)
		return
	save.evening.data.index = 4
	save.evening.data.flags = {"wagon_arrived":1,"duet_at":44,"clem_present":true,"bright_fire":1}
	save.gathering.play_seconds = 55
	save.gathering.stockpile.wood = 1000
	save.gathering.stockpile.stone = 100
	var ok := save.save("post_duet_fixture")
	save.events.close()
	get_tree().quit(0 if ok else 1)
