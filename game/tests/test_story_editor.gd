extends GutTest
const Book = preload("res://ui/story/script_book.gd")

func fresh():
	return Book.new(ProjectSettings.globalize_path("user://desk-tests/%d-%d/Revisions"%[OS.get_process_id(),Time.get_ticks_usec()]))

func test_protects_drafts_and_required_tags() -> void:
	var a = fresh()
	assert_gt(a.pages.size(),35)
	for id in a.pages:
		var base: String = a.pages[id].base
		assert_eq(a.problem(id,base),"")
		assert_eq(a.identify(base).id,id)
	for bad in ["", "Hello", "{name} {name}", "{name}{extra}", "{name}\nHey", "{name}"+"a".repeat(344)]:
		assert_ne(a.save("arrival.1",bad,""),"")
	assert_false(a.changed("arrival.1"))
	assert_eq(a.save("arrival.1","Thanks, {name}!",""),"")
	var b = Book.new(a.root)
	assert_eq(b.render(b.identify("Fire's near out, and these old hands are slow. Mind fetching some wood, Mira?"),""),"Thanks, Mira!")
	assert_eq(b.render({},"Other script"),"Other script")

func test_concurrent_edits_to_different_lines_and_stale_version() -> void:
	var a = fresh()
	var b = Book.new(a.root)
	assert_eq(a.save("arrival.0","The road's still open.",""),"")
	assert_eq(b.save("arrival.1","Good evening, {name}.",""),"")
	assert_ne(b.save("arrival.0","Stale text",""),"")
	assert_true(a.refresh())
	assert_eq(a.text("arrival.1"),"Good evening, {name}.")
	var draft: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a.export_draft()))
	assert_eq(draft.changes.size(),2)
	var old: String = a.revision("arrival.0")
	assert_eq(a.save("arrival.0",a.pages["arrival.0"].base,old),"")
	assert_false(a.changed("arrival.0"))
	assert_eq(a.history[old].text,"The road's still open.")

func test_missing_household_facts_and_changed_source() -> void:
	var a = fresh()
	var id := "welcome.4"
	assert_eq(a.save(id,"Thanks, {first_wood}. Cheers, {lamplighter}.",""),"")
	assert_eq(a.render({"id":id,"facts":{"first_wood":"Ada"}},"old"),"Thanks, Ada.")
	assert_eq(a.render({"id":id,"facts":{"lamplighter":"Mira"}},"old"),"Cheers, Mira.")
	assert_eq(a.render({"id":id,"facts":{"lamplighter":"Mira","first_wood":"Ada"}},"old"),"Thanks, Ada. Cheers, Mira.")
	a.pages[id].base = "A replacement scene"
	assert_eq(a.text(id),"A replacement scene")
	assert_eq(a.render({"id":id,"facts":{}},"other"),"other")
