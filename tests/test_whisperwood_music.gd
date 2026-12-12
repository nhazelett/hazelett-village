extends GutTest
## Whisperwood plays a shuffled rotation of its tracks (Nick, 2026-12-12).
const View = preload("res://world/whisperwood_view.gd")
const Areas = preload("res://world/world_areas.gd")

func test_all_four_tracks_ship_and_are_in_rotation() -> void:
	var list := View.rotation(Areas.woods.music)
	assert_eq(list.size(), 4, "every listed Whisperwood track exists")
	for path in list:
		assert_true(load(path) is AudioStreamOggVorbis, path)

func test_shuffle_plays_each_once_and_never_repeats_back_to_back() -> void:
	var view: Node = View.new()
	add_child_autofree(view)
	var heard: Array[String] = []
	for i in 40:
		heard.append(view.next_track())
	for i in range(1, heard.size()):
		assert_ne(heard[i], heard[i-1], "no track twice in a row")
	for start in range(0, 40, 4):
		var round := heard.slice(start, start+4)
		var unique := {}
		for p in round:
			unique[p] = true
		assert_eq(unique.size(), 4, "each round of four plays every track once")
