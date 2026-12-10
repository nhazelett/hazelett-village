extends GutTest
const Story = preload("res://world/evening/first_evening.gd")
const Town = Story.Morning
const World = preload("res://world/world_registry.gd")
const Save = preload("res://persistence/world_save.gd")

func test_welcome_requires_the_duet_then_next_load_or_five_minutes_and_only_awards_once() -> void:
	var story := Story.new()
	assert_false(Town.welcome(story,{},400,true))
	story.data.flags.duet_at = 100.0
	assert_false(Town.welcome(story,{},99,true))
	assert_false(Town.welcome(story,{},399.9,false))
	assert_true(Town.welcome(story,{},400,false))
	assert_eq(story.rows.size(),1)
	assert_eq(story.rows[0].target,"mayor_welcome")
	assert_eq(story.data.town.hearth.level,2)
	assert_false(Town.welcome(story,{},500,true))
	assert_eq(story.data.town.hearth.points,1)
	var reload := Story.new()
	reload.data.flags.duet_at = 100.0
	assert_true(Town.welcome(reload,{},101,true))

func test_missing_facts_are_omitted_individually_and_names_survive_offline() -> void:
	var facts := {"first_wood":"Nick","lamplighter":"Ezgi"}
	assert_string_contains(Town.line_at(4,facts),"And Ezgi lit the last lantern")
	facts.erase("first_wood")
	assert_false("first log" in Town.line_at(4,facts))
	assert_string_contains(Town.line_at(4,facts),"Ezgi")
	assert_eq(Town.line_at(4,{}),"")
	var story := Story.new()
	story.data.first_wood = "local-2"
	story.data.flags.duet_at = 0
	Town.welcome(story,{"local-2":{"name":"Ezgi"}},301,false)
	assert_eq(story.data.town.facts,{"first_wood":"Ezgi"})

func test_plots_are_stable_exclusive_and_check_the_whole_building() -> void:
	var story := Story.new()
	var town: Dictionary = story.data.town
	var world := World.new()
	assert_true(world.load_layers())
	town.welcomed = true
	var plots := Town.plots(town)
	var keys := plots.keys()
	var at := Town.ground(Town.marker(plots[keys[0]]))
	assert_false(Town.claim(story,world,"1","Nick",keys[0],Vector3.ZERO))
	assert_true(Town.claim(story,world,"1","Nick",keys[0],at))
	assert_false(Town.claim(story,world,"2","Ezgi",keys[0],at))
	assert_false(Town.claim(story,world,"1","Nick",keys[1],Town.ground(Town.marker(plots[keys[1]]))))
	assert_true(Town.claim(story,world,"2","Ezgi",keys[1],Town.ground(Town.marker(plots[keys[1]]))))
	var area := Town.rect(plots[keys[0]])
	var edge := [AABB(Vector3(area.end.x-.1,0,area.position.y),Vector3(3,2,2))]
	assert_eq(Town.build_reason(town,edge,"1"),"")
	assert_string_contains(Town.build_reason(town,edge,"2"),"Nick")
	assert_string_contains(Town.build_reason(town,edge,"2",true),"Nick")
	# The town center sits down the lantern road; the bonfire clearing is free.
	assert_eq(Town.build_reason(town,[AABB(Vector3(40,0,0),Vector3.ONE)],"1"),Town.RESERVED)
	assert_eq(Town.build_reason(town,[AABB(Vector3(-6,0,-6),Vector3.ONE)],"1"),"")
	assert_eq(Town.build_reason(town,[AABB(Vector3(24,0,22),Vector3.ONE)],"1"),"")
	var old: Dictionary = town.claims.duplicate(true)
	town.stones.append("outer-boundary")
	assert_eq(Town.plots(town).size(),22,"Plots inside the town center are skipped")
	assert_eq(Town.plots(town)[keys[0]],old["1"].rect)
	assert_eq(town.claims,old)
	var legacy := Save.migrate(9,{"missions":{"flags":{"bright_fire":100},"first_wood":"p"}})
	assert_eq(legacy.missions.town,Town.fresh())
	assert_eq(legacy.missions.first_wood,"p")
	assert_eq(int(legacy.schema_version),Save.VERSION)

func test_baxter_chooses_nearby_family_stays_in_village_and_pauses_for_pets() -> void:
	var town := Town.fresh()
	town.welcomed = true
	var landing := Vector2(6.8,2.1)
	Town.update_dog(town,11,{},landing)
	assert_eq(Town.dog_at(town.dog,11),landing)
	assert_false(town.dog.resting)
	assert_true(Town.update_dog(town,310,{"far":Vector2(60,0),"near":Vector2(2.4,3)}))
	assert_eq(town.dog.who,"near")
	assert_true(town.dog.resting)
	assert_lt(Town.dog_at(town.dog,350).distance_to(Vector2(2.4,3)),1.0)
	town.dog.pet_end = 360.0
	assert_false(Town.update_dog(town,355,{}))
	assert_true(Town.update_dog(town,361,{}))
	assert_lt(Town.dog_at(town.dog,370).length(),8.0)
	assert_true(Town.valid(town))
	town.dog.to = [0,"broken"]
	assert_false(Town.valid(town))

func test_welcome_timing_reads_each_available_line_and_skips_missing_facts() -> void:
	for facts: Dictionary in [{},{"first_wood":"Nick","lamplighter":"Ezgi"}]:
		var cues := Town.speech_times(facts)
		assert_eq(cues.size(),Town.catalog.speech.size()+1)
		for i in Town.catalog.speech.size():
			var words := Town.line_at(i,facts)
			var seconds := 0.0 if words.is_empty() else maxf(2,words.length()/15.0)
			assert_almost_eq(float(cues[i+1]-cues[i]),seconds,.001)
	var scene: Dictionary = preload("res://world/evening/first_evening.gd").chain.scene
	for i in scene.lines.size()-1:
		assert_gte(float(scene.lines[i+1][0]-scene.lines[i][0]),Town.Framing.read_seconds(scene.lines[i][2]))
