extends GutTest
## Map and compass goals come from shared story state, so every copy agrees.
const Way = preload("res://ui/wayfinding.gd")
const Story = preload("res://world/evening/first_evening.gd")

func test_bearing_and_words_use_north_as_minus_z() -> void:
	assert_almost_eq(Way.bearing(Vector2.ZERO, Vector2(0, -10)), 0.0, .01)
	assert_almost_eq(Way.bearing(Vector2.ZERO, Vector2(10, 0)), 90.0, .01)
	assert_almost_eq(Way.bearing(Vector2.ZERO, Vector2(-10, 0)), 270.0, .01)
	assert_eq(Way.direction_words(Vector2.ZERO, Vector2(-244, 32)), "245 m west")
	assert_eq(Way.direction_words(Vector2.ZERO, Vector2(2, 2)), "right here")

func test_new_world_points_at_bramble_board_and_whisperwood_stone() -> void:
	var data := Story.fresh()
	var stones := Way.Stones.locations(Way.Areas.areas)
	var spots := {"bramble":Vector2(0, 2), "board":Vector2(-3.8, -1.3)}
	var goals := Way.goals(data, {}, Story.requests, [], stones, {}, "p1", spots)
	assert_eq(goals[0].id, "goal:meet_bramble")
	var givers := Way.givers(goals)
	assert_true(givers.has("bramble"))
	assert_true(givers.has("board"), "unread requests put a ! on the board")
	var stone_goal := goals.filter(func(g): return str(g.id).begins_with("goal:stone:"))
	assert_eq(stone_goal.size(), 1)
	assert_lt(stone_goal[0].at.x, -200.0, "the waystone sits out west at the Whisperwood")
	assert_eq(Way.pick(goals, [], "").id, "goal:meet_bramble", "the first goal is followed by default")
	assert_eq(Way.pick(goals, [], stone_goal[0].id).id, stone_goal[0].id)

func test_lit_stone_and_accepted_request_drop_their_pins() -> void:
	var data := Story.fresh()
	data.index = 0
	var stones := Way.Stones.locations(Way.Areas.areas)
	for id: String in Story.requests:
		data.board[id] = {"amount":1, "done":false}
	var lit := {}
	for id: String in stones:
		lit[id] = true
	var goals := Way.goals(data, Story.chain.missions[0], Story.requests, [], stones, lit, "p1", {"bramble":Vector2.ZERO, "board":Vector2.ONE})
	assert_false(Way.givers(goals).has("board"))
	assert_false(Way.givers(goals).has("bramble"))
	assert_true(goals.filter(func(g): return str(g.id).begins_with("goal:stone:")).is_empty())
	assert_eq(goals[0].id, "goal:chain:embers")

func test_claim_goal_points_at_nearest_free_flag() -> void:
	var data := Story.fresh()
	data.index = 4
	data.town.welcomed = true
	var goals := Way.goals(data, {}, {}, [], {}, {}, "p1", {}, Vector2(104, 0))
	var claim := goals.filter(func(g): return g.id == "goal:claim")
	assert_eq(claim.size(), 1)
	assert_true(claim[0].has("at"))
	assert_lt(claim[0].at.distance_to(Vector2(104, 0)), 20.0)
	data.town.claims["p1"] = {"id":"first-01", "rect":[92, -12, 116, 12], "name":"Nick"}
	goals = Way.goals(data, {}, {}, [], {}, {}, "p1", {}, Vector2(104, 0))
	assert_true(goals.filter(func(g): return g.id == "goal:claim").is_empty())
	var places := Way.places({}, {}, {}, data, "p1")
	assert_true(places.any(func(p): return p.id == "place:home"))
