extends "res://tests/network/move_capture.gd"
## C3 clips on the player: light and heavy hits, each fall, getting up.
## xvfb-run godot --path game --write-movie <dir>/f.png --fixed-fps 30 res://tests/network/hit_capture.tscn
# [start second, clip, seconds, hold, caption]
const HITS := [
	[1.0, &"move/HitLight", 0.6, false, "Light hit"], [2.5, &"move/HitHeavy", 1.2, false, "Heavy hit"],
	[4.5, &"move/Down1", 2.4, true, "Down 1"], [7.5, &"move/GetUp", 3.0, false, "Helped up"],
	[11.0, &"move/Down2", 2.0, true, "Down 2"], [14.0, &"move/GetUp", 3.0, false, "Helped up"],
	[17.5, &"move/Down3", 2.4, true, "Down 3"], [20.5, &"move/GetUpFront", 2.4, false, "Helped up (face down)"]]
var _hit := -1

func _process(delta: float) -> void:
	t += delta
	if _hit + 1 < HITS.size() and t >= HITS[_hit + 1][0]:
		_hit += 1
		var row: Array = HITS[_hit]
		label.text = row[4]
		visual.play_action(row[1], row[2], 0.08, row[3])
	visual.update_motion(Vector3.ZERO, true, delta)
	lens.position = body.position + Vector3(3.5, 1.6, 4.5)
	lens.look_at(body.position + Vector3(0, .5, 0))
	if t > 24.0:
		get_tree().quit()
