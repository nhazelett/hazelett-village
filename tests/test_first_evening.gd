extends GutTest
const Story = preload("res://world/evening/first_evening.gd")
const Registry = preload("res://world/world_registry.gd")
const Store = preload("res://persistence/world_save.gd")
const Band = preload("res://world/evening/camp_band.gd")
var story: Story
var world: Registry
var family := ["nick"]
var serial := 0
var time := 40.0

func before_each() -> void:
	story = Story.new()
	world = Registry.new()
	assert_true(world.load_layers())
	family = ["nick"]
	serial = 0

func talk(request := "") -> void:
	story.talk("bramble" if request == "" else "board","nick","Nick",family,[0,0,2],1,time,request)

func gather(material: String, amount: int, actor := "nick") -> void:
	story.apply({"verb":"tree_felled" if material == "wood" else "rock_mined","actor":actor,
		"target":"site","pos":[0,0,0],"details":{"material":material,"amount":amount,"sector":1}},world,family,time)

func place(piece: String, p: Vector3, yaw := 0.0, actor := "nick") -> String:
	serial += 1
	var id := "test-%d" % serial
	var event := world.event_for(actor,id,{"op":"add","fields":{"kind":"building","piece":piece,
		"pos":[p.x,p.y,p.z],"yaw":yaw,"level":0,"open":false,"builder":actor,"paid":Registry.Build.catalog.pieces[piece].cost}})
	world.apply_event(event)
	event.verb = "piece_placed"
	event.details.piece = piece
	story.apply(event,world,family,time)
	return id

func remove_piece(id: String) -> void:
	var piece: String = world.objects[id].piece
	var event := world.event_for("nick",id,{"op":"remove"})
	world.apply_event(event)
	event.verb = "piece_removed"
	event.details.piece = piece
	story.apply(event,world,family,time)

func test_catalog_scaling_acceptance_and_idle() -> void:
	assert_true(Story.valid_catalog())
	assert_true(Story.valid(Story.fresh()))
	for n in [1,4,8]:
		story = Story.new()
		family = ["nick"]
		for i in n-1:
			family.append(str(i))
		gather("wood",10)
		talk()
		assert_eq(story.data.goal,{1:10,4:20,8:30}[n])
		assert_eq(story.data.amount,0)
		assert_string_contains(story.speech[1].text,"Nick")
		talk()
		var line: String = story.speech.back().text
		talk()
		assert_ne(story.speech.back().text,line)
		for i in n:
			gather("wood",4,family[i])
		assert_eq(story.data.first_wood,"nick")
		assert_eq(story.rows.filter(func(r):return r.verb=="mission_completed").size(),1 if n==8 else 0)

func test_whole_story_checks_enclosure_gate_and_unique_markers() -> void:
	var base := Vector3(10,.4,8)
	place("floor",base)
	talk()
	gather("wood",10)
	place("wall",base+Vector3.LEFT,PI/2)
	place("wall",base+Vector3.RIGHT,PI/2)
	place("wall",base+Vector3.FORWARD)
	place("doorway",base+Vector3.BACK)
	place("roof",base+Vector3.UP*2.4)
	place("door",base+Vector3.BACK)
	assert_eq(story.data.index,1,"Pre-acceptance floor is excluded")
	var floor_id := place("floor",base+Vector3.RIGHT*4)
	remove_piece(floor_id)
	assert_eq(story.data.index,1)
	place("floor",base)
	assert_eq(story.data.index,2)
	assert_almost_eq(Registry.Build.point({"pos":story.data.spawn}),base+Vector3.UP*.94,Vector3.ONE*.001)
	var garden := Story.Home.point(story.data.patch)
	place("gate",garden+Vector3.RIGHT*4,PI/2)
	place("fence",garden+Vector3.LEFT,PI/2)
	place("fence",garden+Vector3.RIGHT,PI/2)
	place("fence",garden+Vector3.FORWARD)
	var fourth := place("fence",garden+Vector3.BACK)
	assert_eq(story.data.index,2,"Four rails alone do not give the seed pouch")
	remove_piece(fourth)
	place("gate",garden+Vector3.BACK)
	assert_eq(story.data.index,3)
	assert_eq(story.data.people.nick.items.seed_pouch,1)
	var first := Story.Home.point(Story.chain.road[0])
	var lamp := place("lantern",first)
	place("lantern",first+Vector3.RIGHT)
	assert_eq(story.data.amount,1)
	remove_piece(lamp)
	assert_eq(story.data.amount,1)
	family.append("ezgi")
	for i in range(1,Story.chain.road.size()):
		place("lantern",Story.Home.point(Story.chain.road[i]),0,"ezgi")
	place("lantern",first+Vector3.RIGHT*1.5)
	assert_eq(story.data.index,4)
	assert_eq(story.data.lamplighter,"ezgi")
	var scenes := story.rows.filter(func(r):return r.verb=="scene_played")
	assert_eq(scenes.size(),1)
	assert_eq(scenes[0].details.first_wood,"nick")
	assert_eq(scenes[0].details.lamplighter,"ezgi")
	assert_eq(story.data.people.nick.completed.size(),4)
	assert_eq(story.data.people.ezgi.completed,["road"])
	var flags: Dictionary = story.data.flags.duplicate()
	assert_true(story.finish_personal_replay("ezgi","cabin"))
	assert_false(story.finish_personal_replay("ezgi","cabin"))
	assert_eq(story.data.flags,flags)
	assert_true(Story.valid(story.data))

func test_connected_two_tile_cabin_needs_every_exterior_edge_roof_and_fitted_door() -> void:
	talk()
	gather("wood",10)
	var p := Vector3(12,.2,6)
	for dx: float in [0,2]:
		var center := p+Vector3.RIGHT*dx
		place("floor",center)
		place("window",center+Vector3.FORWARD)
		place("wall" if dx==0 else "doorway",center+Vector3.BACK)
	place("wall",p+Vector3.LEFT,0)
	place("wall",p+Vector3.RIGHT*3,PI/2)
	place("roof",p+Vector3.UP*2.4)
	place("door",p+Vector3.BACK)
	assert_eq(story.data.index,1)
	place("wall",p+Vector3.LEFT,PI/2)
	place("door",p+Vector3.RIGHT*2+Vector3.BACK)
	assert_eq(story.data.index,1,"One tile of roof is missing")
	place("roof",p+Vector3.RIGHT*2+Vector3.UP*2.4)
	assert_eq(story.data.index,2)

func test_board_rewards_offline_family_and_cannot_be_farmed_twice() -> void:
	story.arrived("away")
	talk("fire_ring")
	gather("stone",4)
	gather("stone",4)
	talk("fire_ring")
	gather("stone",8)
	assert_eq(story.data.index,-1)
	assert_eq(story.data.people.away.items.pebble_hat,1)
	assert_eq(story.arrived("new").items.pebble_hat,1)
	assert_eq(story.rows.filter(func(r):return r.verb=="request_completed").size(),1)

func test_music_stems_share_clock_and_missing_is_reported_once() -> void:
	var band := Band.new()
	add_child_autofree(band)
	band.setup({"bramble":Vector3.ZERO,"clem":Vector3.LEFT*2})
	var flags := {"bright_fire":2.0,"duet_at":42.0}
	assert_eq(band.playback({},1),{})
	assert_eq(band.playback(flags,5).song,"first_embers")
	band.update(flags,48)
	assert_eq(band.active,"two_old_friends")
	assert_almost_eq(band.playback(flags,48).offset,6.0,.001)
	for player: AudioStreamPlayer3D in band.players.values():
		assert_not_null(player.stream)
		assert_true(player.playing)
		assert_gt(player.max_distance,149.0)
	assert_almost_eq(band.players.bramble.stream.get_length(),band.players.clem.stream.get_length(),.002)
	assert_true(band.players.bramble.position != band.players.clem.position)
	band.update(flags,43+band.length_of("two_old_friends"))
	assert_eq(band.active,"first_embers")
	assert_false(band.players.clem.playing)
	var fake := "res://audio/music/absent-test.ogg"
	Band.missing.erase(fake)
	assert_null(band.stem(fake))
	assert_null(band.stem(fake))
	assert_true(Band.missing.has(fake))
	for player: AudioStreamPlayer3D in band.players.values():
		player.stop()

func test_mid_chain_save_and_migration_from_three_and_seven() -> void:
	talk()
	gather("wood",6)
	for old in [3,7]:
		var doc := Store.migrate(old,{"object_changes":{"kept":{"op":"remove"}}})
		assert_eq(doc.missions.schema_version,4)
		assert_eq(doc.missions.index,-1)
		assert_true(doc.object_changes.has("kept"))
	var folder := ProjectSettings.globalize_path("user://evening-test-%d"%Time.get_ticks_usec())
	var save := Store.new(folder)
	assert_true(save.open_world())
	save.evening = story
	assert_true(save.save("mid-story"))
	save.events.close()
	var reload := Store.new(folder)
	assert_true(reload.open_world())
	assert_eq(int(reload.evening.data.amount),6)
	assert_eq(reload.evening.data.first_wood,"nick")
	reload.events.close()
	for path in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(path))
	DirAccess.remove_absolute(folder)

func test_real_v3_and_v7_files_upgrade_once_with_their_existing_world_data() -> void:
	for version in [3,7]:
		var folder := ProjectSettings.globalize_path("user://evening-migration-%d-%d"%[version,Time.get_ticks_usec()])
		DirAccess.make_dir_recursive_absolute(folder)
		var slot := {"name":"Nick","slot":1,"color":"#aa8855","position":[2,.94,1],"yaw":0}
		var old := {"schema_version":version,"created_at":"old","last_saved_at":"last","world":Store.WORLD,
			"players":{"local-1":slot},"object_changes":{"pine-001":{"op":"remove"}}}
		if version == 7:
			old.gathering = preload("res://world/gathering.gd").new().snapshot()
			old.gathering.stockpile.wood = 17
		var file := FileAccess.open(folder.path_join("world.json"),FileAccess.WRITE)
		file.store_string(JSON.stringify(old))
		file.close()
		var loaded := Store.new(folder)
		assert_true(loaded.open_world())
		assert_eq(loaded.players["local-1"].name,"Nick")
		assert_true(loaded.object_changes.has("pine-001"))
		assert_eq(loaded.gathering.stockpile.wood,17 if version==7 else 0)
		assert_eq(loaded.evening.data.index,-1)
		var upgraded: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("world.json")))
		assert_eq(int(upgraded.schema_version),8)
		assert_eq(int(upgraded.missions.schema_version),4)
		loaded.events.close()
		for path in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(path))
		DirAccess.remove_absolute(folder)

func test_outside_village_only_active_road_lanterns_get_the_exception() -> void:
	var net_story = NetTransport.evening
	NetTransport.evening = story
	var p := Story.Home.point(Story.chain.road.back())
	var plan := {"piece":"lantern","pos":[p.x,p.y,p.z],"yaw":0.0,"error":"","level":0}
	var pile := preload("res://world/gathering.gd").new()
	pile.stockpile.assign({"wood":8,"stone":8})
	assert_false(NetTransport.road_permit(plan))
	story.data.index = 3
	assert_true(NetTransport.road_permit(plan))
	assert_eq(Registry.Build.validate(plan,world,pile,p,[],true),"")
	assert_eq(Registry.Build.validate(plan,world,pile,p,[],false),"Build in the village")
	plan.piece = "fence"
	assert_false(NetTransport.road_permit(plan))
	plan.piece = "lantern"
	plan.pos[2] += 5
	assert_false(NetTransport.road_permit(plan))
	NetTransport.evening = net_story
