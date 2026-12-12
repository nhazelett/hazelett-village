extends Node
## Fixture for scene_capture.tscn: the wagon has just been summoned (Clem's
## arrival can be replayed) and the Mayor is still asleep in the back.
func _ready() -> void:
	var save := preload("res://persistence/world_save.gd").new()
	if not save.open_world():
		get_tree().quit(1)
		return
	save.evening.data.index = 4
	save.evening.data.flags = {"wagon_arrived":50,"duet_at":79,"clem_present":true,"bright_fire":1}
	save.gathering.play_seconds = 50
	var ok := save.save("scene_fixture")
	save.events.close()
	get_tree().quit(0 if ok else 1)
