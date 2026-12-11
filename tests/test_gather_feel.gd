extends GutTest
## C2: the swing's timing, the tool in hand, hit-stop and recorded sounds.

const Feel = preload("res://world/feel.gd")
const Gather = preload("res://world/gathering.gd")
const Effects = preload("res://world/gather_effects.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")


func before_each() -> void:
	Feel.reload_from("user://test_gather_feel_none.json")


func spawn() -> CharacterBody3D:
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "P", "color": Slots.color_for(1).to_html(false), "start": Vector3.ZERO, "yaw": 0.0})
	add_child_autofree(body)
	return body


func test_swing_faces_the_target_and_lands_inside_the_swing() -> void:
	var body := spawn()
	var contact: float = body.play_gather("stone_axe", Vector3(2, 0, 0))
	var visual = body.get_node("Settler")
	assert_eq(visual.action, Feel.clip("chop"))
	assert_gt(contact, 0.05, "The axe lands after a wind-up")
	assert_lt(contact, Feel.number("gather", "chop_seconds"), "...and before the swing ends")
	assert_almost_eq(body.rotation.y, atan2(-2.0, 0.0), 0.001, "Turned to face the tree")
	assert_not_null(visual.get_node_or_null("Model/Rig/GeneralSkeleton/ToolHand/Tool"), "Axe in the right hand")
	var pick: float = body.play_gather("stone_pick", Vector3(0, 0, -2))
	assert_eq(visual.action, Feel.clip("mine"))
	assert_gt(pick, 0.05)
	for tool in ["stone_axe", "stone_pick"]:
		var spec: Dictionary = Feel.get_value("tools", tool)
		assert_true(ResourceLoader.exists(spec.model), "%s model exists" % tool)


func test_tool_is_put_away_after_resting() -> void:
	var body := spawn()
	var visual = body.get_node("Settler")
	body.play_gather("stone_axe", Vector3(2, 0, 0))
	for i in 10:
		visual.update_motion(Vector3.ZERO, true, 0.5)
	assert_eq(visual._tool_kind, "", "The axe goes away when you stop chopping")


func test_hit_stop_freezes_then_resumes() -> void:
	var body := spawn()
	var visual = body.get_node("Settler")
	body.play_gather("stone_axe", Vector3(2, 0, 0))
	var speed: float = visual.animation.speed_scale
	visual.hit_stop(0.1)
	assert_lt(visual.animation.speed_scale, 0.1)
	visual.update_motion(Vector3.ZERO, true, 0.06)
	assert_lt(visual.animation.speed_scale, 0.1, "Still frozen")
	visual.update_motion(Vector3.ZERO, true, 0.06)
	assert_almost_eq(visual.animation.speed_scale, speed, 0.001, "Picks up where it stopped")


func test_swing_rate_and_sounds_come_from_feel_and_files() -> void:
	assert_eq(Gather.swing_ms(), Gather.SWING_MS, "feel.json ships the same cadence the code expects")
	Feel.set_value("gather", "repeat_seconds", 1.4)
	assert_eq(Gather.swing_ms(), 1400)
	Feel.reset_all()
	for key in ["stone_axe", "stone_pick", "fall", "break", "swing"]:
		assert_gt(Effects.recorded(key).size(), 0, "%s has a recorded sound" % key)
	assert_gt(Effects.recorded("stone_axe").size(), 1, "Chops take turns so they don't repeat")
