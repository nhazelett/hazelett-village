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
