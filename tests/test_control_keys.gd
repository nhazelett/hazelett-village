extends GutTest
## Nick 2026-12-11: typing T or B into the F8 report box opened the tracker and
## build menu instead. The session UI must leave keys alone while a text box has focus.

const SessionUI = preload("res://world/session_ui.gd")


func test_text_box_focus_counts_as_typing() -> void:
	var box := TextEdit.new()
	add_child_autofree(box)
	await get_tree().process_frame
	box.grab_focus()
	await get_tree().process_frame
	assert_true(SessionUI.typing(get_viewport()))
	box.release_focus()
	assert_false(SessionUI.typing(get_viewport()))


func test_shift_ctrl_dodges_in_either_order_and_ctrl_alone_does_not() -> void:
	# Nick 2026-12-11: C is awkward; Shift+Ctrl dodges. Ctrl alone is saved for lock-on.
	const Player = preload("res://world/player.gd")
	Input.action_press("dodge_chord")
	assert_false(Player.shift_ctrl_dodge(), "Ctrl alone")
	await get_tree().process_frame
	Input.action_press("run")
	assert_true(Player.shift_ctrl_dodge(), "Ctrl held, then Shift")
	Input.action_release("run")
	Input.action_release("dodge_chord")
	await get_tree().process_frame
	Input.action_press("run")
	await get_tree().process_frame
	Input.action_press("dodge_chord")
	assert_true(Player.shift_ctrl_dodge(), "Shift held, then Ctrl")
	Input.action_release("run")
	Input.action_release("dodge_chord")
