extends GutTest
const Notes = preload("res://ui/story/scene_notes.gd")

func test_single_lines_never_show_false_neighbors() -> void:
	for id in ["second","returning","idle.clem.0","wall.ask","mayor.idle.0","cabin.roof_hint.0"]:
		assert_eq(Notes.run_for(id),[id])
		assert_eq(Notes.neighbor(id,1),"")
		assert_eq(Notes.neighbor(id,-1),"")

func test_order_matches_scenes_and_alternate_versions() -> void:
	assert_eq(Notes.neighbor("wren.why_tracks",1),"wren.tracks")
	assert_eq(Notes.neighbor("wren.found_hare",1),"wren.lead_on")
	assert_eq(Notes.neighbor("embers.accept_scaled.0",-1),"arrival.1")
	assert_eq(Notes.neighbor("embers.accept.0",1),"")
	assert_eq(Notes.neighbor("road.done.0",1),"wagon.0")
	assert_eq(Notes.run_for("wagon.2").size(),9)
	for run: Array in Notes.RUNS:
		for id in run:
			assert_true(Notes.NOTES.has(id))