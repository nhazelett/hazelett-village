extends GutTest
const Days = preload("res://world/evening/story_days.gd")
const Story = preload("res://world/evening/first_evening.gd")

func test_progress_holds_and_no_bed_vote_survives_a_restart() -> void:
	var state := Story.fresh()
	Days.migrate(state)
	assert_eq(Days.block(state.town,7200),"morning")
	state.index = 3
	Days.sync(state,5)
	assert_eq(Days.block(state.town,7200),"afternoon")
	state.index = 4
	Days.sync(state,10)
	assert_eq(Days.block(state.town,10),"dusk")
	assert_eq(Days.block(state.town,7200),"night")
	state.town.sleeping = ["test"]
	Days.migrate(state)
	assert_eq(state.town.sleeping,[])
	assert_eq(Days.block(state.town,7200),"night")

func test_existing_claim_skips_claim_step_and_new_days_need_data() -> void:
	var state := Story.fresh()
	state.town.welcomed = true
	state.town.claims["test"] = {}
	Days.migrate(state)
	assert_eq(state.town.chapter,2)
	assert_eq(state.town.step,1)
	assert_eq(Days.chapters[2].missions[1].id,"2.2")
	state.town.chapter = 3
	assert_eq(Days.block(state.town,0),"midday")
	state.town.chapter = Days.chapters.size()+1
	assert_eq(Days.block(state.town,0),"timed")
