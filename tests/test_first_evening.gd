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
	story.talk("bramble" if request == "" else "board","nick","Nick",family,[0,0,2],1,time,request,world)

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
		assert_eq(story.data.index,0)
		assert_eq(story.data.family_items,{})
		talk()
		assert_eq(story.rows.filter(func(r):return r.verb=="mission_completed").size(),1 if n==8 else 0)

func test_whole_story_needs_only_a_bed_and_unique_markers() -> void:
	var base := Vector3(10,.4,8)
	place("floor",base)
	talk()
	gather("wood",10)
	talk()
	place("wall",base+Vector3.LEFT,PI/2)
	place("wall",base+Vector3.RIGHT,PI/2)
	place("wall",base+Vector3.FORWARD)
	place("doorway",base+Vector3.BACK)
	place("roof",base+Vector3.UP*2.4)
	place("door",base+Vector3.BACK)
	assert_eq(story.data.index,2,"The existing floor counts as soon as the cabin is complete")
	assert_almost_eq(Registry.Build.point({"pos":story.data.spawn}),base+Vector3.UP*.94,Vector3.ONE*.001)
	var garden := Story.Home.point([19,10])
	place("fence",garden+Vector3.LEFT*3,PI/2)
	assert_eq(story.data.index,2,"A fence alone is not a garden")
	# Nick 2026-12-10: no fence or gate is required, just the bed.
	place("garden_bed",garden)
	assert_eq(story.data.index,3)
	assert_eq(story.data.people.nick.items.seed_pouch,1)
	var first := Story.Home.point(Story.chain.road[0])
	place("lantern",Story.Home.point(story.road()[3])+Vector3.BACK*4)
	assert_string_contains(story.data.feedback.reasons[0],"Lantern 4 of 6: not close enough.")
	assert_eq(story.data.feedback.spots.size(),6)
	story.apply({"actor":"nick","target":"","verb":"lantern_missed","pos":[72,0,8.5],
		"details":{"piece":"lantern","sector":1}},world,family,time)
	assert_string_contains(story.data.feedback.reasons[0],"Lantern 6 of 6: not close enough.")
	assert_eq(story.data.amount,0)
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
	talk()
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
		assert_eq(int(upgraded.schema_version),Store.VERSION)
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
	assert_eq(Registry.Build.validate(plan,world,pile,p+Vector3(3,1,0),[],true),"")
	assert_eq(Registry.Build.validate(plan,world,pile,p+Vector3(3.1,1,0),[],true),"Move within 3 m of the lantern")
	assert_eq(Registry.Build.validate(plan,world,pile,p,[],false),"Build in the village")
	plan.piece = "fence"
	assert_false(NetTransport.road_permit(plan))
	plan.piece = "lantern"
	plan.pos[2] += 5
	assert_false(NetTransport.road_permit(plan))
	NetTransport.evening = net_story

func test_one_roof_checklist_restore_and_minute_hint() -> void:
	var p := Vector3(-14,.2,8)
	for x in [0,2]:
		for z in [0,2]:
			place("floor",p+Vector3(x,0,z))
	for x in [0,2]:
		place("doorway" if x==0 else "window",p+Vector3(x,0,3))
	place("door",p+Vector3(0,0,3))
	for x in [-1,3]:
		for z in [0,2]:
			place("wall",p+Vector3(x,0,z),PI/2)
	place("roof",p+Vector3.UP*2.4)
	talk()
	gather("wood",10)
	talk()
	var r: Dictionary = story.data.feedback
	assert_eq([r.floors,r.walls,r.perimeter,r.door,r.roof],[4,6,8,true,1])
	assert_has(r.reasons,"3 roof tiles missing.")
	assert_has(r.reasons,"Wall gap on the north side.")
	assert_eq(r.spots.filter(func(s):return s.kind=="roof").size(),3)
	var copy := Story.new()
	copy.data = JSON.parse_string(JSON.stringify(story.data))
	story = copy
	story.recheck(world,"nick",family,time,[0,0,0],1)
	story.tick(time+59)
	var hint := "Roof's got to cover the whole floor, friend. Rain's sneaky."
	assert_false(story.speech.any(func(s):return s.text==hint))
	story.tick(time+60)
	story.tick(time+122)
	assert_eq(story.speech.filter(func(s):return s.text==hint).size(),1)
	# Complete a bigger L-shaped room including the concave corner.
	place("floor",p+Vector3(0,0,-2))
	place("wall",p+Vector3(2,0,-1))
	place("wall",p+Vector3(0,0,-3))
	for x in [-1,1]:
		place("wall",p+Vector3(x,0,-2),PI/2)
	for off in [Vector3(0,0,-2),Vector3(2,0,0),Vector3(2,0,2),Vector3(0,0,2)]:
		place("roof",p+off+Vector3.UP*2.4)
	assert_eq(story.data.index,2)
	assert_has(story.data.feedback.reasons,"Build a garden bed inside the village.")

func test_every_fixture_relocates_and_reserves_its_new_footprint_on_reload() -> void:
	assert_true(story.configure_sites(world))
	var original: Dictionary = world.fixture_positions.duplicate(true)
	for id: String in original:
		var p := Story.Home.point(original[id])
		var floor_record := {"piece":"floor","pos":[p.x,p.y,p.z],"yaw":0.0}
		floor_record.error = ""
		var gatherer := preload("res://world/gathering.gd").new()
		assert_string_contains(Registry.Build.validate(floor_record,world,gatherer,p,[]),"Reserved",id)
		place("floor",p)
	var builds := world.changes.duplicate(true)
	assert_true(story.configure_sites(world))
	for id: String in original:
		var now: Array = world.fixture_positions[id]
		assert_ne(now,original[id],id)
		assert_true(Registry.Fixtures.clear(world,world.fixture_positions,id,now,true),id)
	var copy := Registry.new()
	assert_true(copy.load_layers())
	assert_true(copy.restore(builds))
	assert_true(story.configure_sites(copy))
	assert_eq(copy.fixture_positions,world.fixture_positions)
	assert_eq(copy.changes,builds)

func test_each_resource_skips_occupied_spawn_and_due_regrowth() -> void:
	var harvest := preload("res://world/gathering.gd").new()
	harvest.habitat = world
	var p := Vector3(-16,0,-8)
	var floor_id := place("floor",p)
	for occupied_by in ["building","board","clear"]:
		if occupied_by=="board":
			remove_piece(floor_id)
			world.fixture_positions = {"board":[p.x,p.z]}
		if occupied_by=="clear":
			world.fixture_positions.clear()
		for kind: String in Registry.Fixtures.NATURAL:
			var natural := {"kind":kind,"scale":1.0,"pos":[p.x,p.y,p.z],"sector":1}
			harvest.sites.clear()
			var selectable := harvest.closest({"item":natural},p) == "item"
			assert_eq(selectable,occupied_by=="clear",occupied_by+" "+kind+" initial")
			harvest.sites.item = {"kind":kind,"regrow_at":0.0}
			assert_eq(not harvest.regrow_event("item",natural).is_empty(),occupied_by=="clear",occupied_by+" "+kind+" regrow")

func test_story_waits_for_space_while_builds_remain_available() -> void:
	var legacy := place("wall",Vector3(-12,0,-9))
	story.data.fixture_positions = {"board":[0,2]}
	assert_false(story.sites_ready())
	assert_true(world.objects.has(legacy))
	assert_true(story.configure_sites(world))
	assert_true(story.sites_ready())
	assert_true(world.objects.has(legacy))

func test_mixed_and_all_flat_2x2_cabins_complete_with_live_tile_counts() -> void:
	for mixed in [false,true]:
		before_each()
		talk()
		gather("wood",10)
		talk()
		var p := Vector3(20,0,16)
		for x in [0,2]:
			for z in [0,2]:
				place("floor",p+Vector3(x,0,z))
		for x in [0,2]:
			place("wall",p+Vector3(x,0,-1))
			place("doorway" if x==0 else "wall",p+Vector3(x,0,3))
		place("door",p+Vector3(0,0,3))
		for z in [0,2]:
			place("wall",p+Vector3(-1,0,z),PI/2)
			place("window",p+Vector3(3,0,z),PI/2)
		var count := 0
		for x in [0,2]:
			for z in [0,2]:
				assert_eq(story.data.feedback.roof,count)
				place("roof" if mixed and x==0 else "flat_roof",p+Vector3(x,2.4,z))
				count += 1
		assert_eq(story.data.index,2)
		assert_false(story.data.has("patch"))

func test_old_active_garden_save_migrates_and_rechecks_while_finished_world_keeps_rewards() -> void:
	talk()
	gather("wood",10)
	talk()
	var legacy := story.data.duplicate(true)
	legacy.index = 2
	legacy.goal = 5
	legacy.amount = 4
	legacy.patch = [20,12]
	legacy.feedback = {"reasons":["Gate missing."],"spots":[]}
	legacy.fixture_positions = {"garden":[20,12],"board":[-3.8,-1.3]}
	legacy.flags.shared_spawn = 12.5
	var folder := ProjectSettings.globalize_path("user://garden-v8-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var old := {"schema_version":8,"world":Store.WORLD,"players":{},"created_at":"old","last_saved_at":"old","object_changes":{},
		"gathering":preload("res://world/gathering.gd").new().snapshot(),"missions":legacy}
	var file := FileAccess.open(folder.path_join("world.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var save := Store.new(folder)
	assert_true(save.open_world())
	var migrated := save.evening
	assert_false(migrated.data.has("patch"))
	assert_false(migrated.data.fixture_positions.has("garden"))
	assert_eq(migrated.data.index,2.0)
	assert_eq(migrated.data.flags.shared_spawn,12.5)
	migrated.recheck(world,"nick",family,time,[0,0,0],1)
	assert_eq(migrated.data.feedback.reasons,["Build a garden bed inside the village."])
	assert_true(save.save("garden"))
	save.events.close()
	safe_cleanup(folder)
	legacy.index = 4
	legacy.flags.garden_fenced = 80
	legacy.family_items.seed_pouch = 1
	var completed: Dictionary = Store.migrate(8,old).missions
	assert_eq(completed.index,4)
	assert_eq(completed.family_items.seed_pouch,1)
	assert_true(completed.flags.has("garden_fenced"))

func safe_cleanup(folder: String) -> void:
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)

func test_post_lanterns_snap_beside_the_nearest_unlit_road_marker() -> void:
	var saved = NetTransport.evening
	NetTransport.evening = story
	story.data.index = 3
	var road: Array = story.road()
	var m := Vector2(road[0][0],road[0][1])
	# Nick's playtest: lanterns 4 to 5 m from marker 1 now snap beside it.
	var snapped: Vector3 = NetTransport.lantern_snap("lantern",Vector3(m.x-4,0,m.y))
	assert_true(snapped.is_finite())
	assert_almost_eq(Vector2(snapped.x,snapped.z).distance_to(m),1.0,.001)
	assert_lt(Story.Home.point(road[0]).distance_to(snapped),Story.chain.marker_radius)
	assert_eq(NetTransport.lantern_snap("lantern",snapped),snapped,"Snapping is stable for the host")
	assert_false(NetTransport.lantern_snap("lantern",Vector3(m.x+30,0,m.y+30)).is_finite())
	assert_false(NetTransport.lantern_snap("pillar",Vector3(m.x-4,0,m.y)).is_finite())
	story.data.lit = [0]
	var next: Vector3 = NetTransport.lantern_snap("lantern",Vector3(m.x-4,0,m.y))
	assert_false(next.is_finite(),"A lit marker no longer pulls lanterns")
	story.data.index = 2
	assert_false(NetTransport.lantern_snap("lantern",Vector3(m.x-4,0,m.y)).is_finite())
	NetTransport.evening = saved

func test_road_lantern_inside_a_reserved_lot_is_allowed_during_the_mission() -> void:
	# Nick's playtest: a road marker sat inside a reserved lot. Lots moved, but
	# mission road lanterns still pass any town reservation.
	var saved = NetTransport.evening
	NetTransport.evening = story
	world.town = {"welcomed":true,"claims":{},"stones":["clearing"]}
	var marker := Story.Home.point(story.road()[2])
	var spot: Vector3 = marker+Vector3(1,0,0)
	spot.y = Registry.Build.Ground.height_at(spot.x,spot.z)
	var plan := {"piece":"lantern","pos":[spot.x,spot.y,spot.z],"yaw":0.0,"error":"","level":0}
	var pile := preload("res://world/gathering.gd").new()
	pile.stockpile.assign({"wood":8,"stone":8})
	assert_eq(Registry.Build.validate(plan,world,pile,spot,[],false),"That spot's reserved for the village")
	story.data.index = 3
	assert_true(NetTransport.road_permit(plan))
	assert_eq(Registry.Build.validate(plan,world,pile,spot,[],NetTransport.road_permit(plan)),"")
	plan.piece = "pillar"
	assert_eq(Registry.Build.validate(plan,world,pile,spot,[],NetTransport.road_permit(plan)),"That spot's reserved for the village")
	assert_true(NetTransport.lantern_snap("hanging_lantern",marker+Vector3(-3,0,0)).is_finite(),"Hanging lanterns snap to the post too")
	world.town = {}
	NetTransport.evening = saved

func test_hanging_lantern_preview_host_mount_and_mission_credit() -> void:
	var previous = NetTransport.evening
	NetTransport.evening = story
	story.data.index = 3
	var marker: Array = story.road()[0]
	var hook := NetTransport.RoadPost.mount(marker)
	var aim := Story.Home.point(marker)+Vector3.LEFT*4.5
	var preview := NetTransport.placement_plan("hanging_lantern",aim,PI,"",Vector3.UP,null)
	assert_eq(preview.piece,"hanging_lantern")
	assert_eq(Registry.Build.point(preview),hook)
	assert_eq(preview.yaw,0.0)
	assert_eq(preview.error,"")
	var off_hook := preview.duplicate()
	off_hook.pos = [hook.x,hook.y-.3,hook.z]
	assert_false(NetTransport.road_permit(off_hook))
	assert_ne(world.Fixtures.build_reason({"road-0":marker},off_hook,Registry.Build.bounds(off_hook),3),"")
	assert_eq(preview,NetTransport.placement_plan("hanging_lantern",hook,-1,"",Vector3.LEFT,null))
	assert_true(NetTransport.road_permit(preview))
	var sites := {"road-0":marker}
	assert_eq(world.Fixtures.build_reason(sites,preview,Registry.Build.bounds(preview),3),"")
	assert_ne(world.Fixtures.build_reason(sites,preview,Registry.Build.bounds(preview),2),"")
	var id := place(preview.piece,Registry.Build.point(preview),preview.yaw)
	assert_eq(world.objects[id].piece,"hanging_lantern")
	assert_eq(story.data.lit,[0])
	assert_false(NetTransport.lantern_snap("hanging_lantern",aim).is_finite())
	NetTransport.evening = previous


func test_arrival_cues_leave_time_to_read_each_line() -> void:
	var lines: Array = Story.chain.scene.lines
	for i in lines.size()-1:
		var gap := float(lines[i+1][0])-float(lines[i][0])
		var reading := Story.Morning.Framing.read_seconds(lines[i][2])
		assert_between(gap,reading-.02,reading+.40,"Wagon line %d"%i)

func test_return_to_the_fire_survives_reload_and_only_rewards_once() -> void:
	talk()
	assert_false(story.board_available())
	gather("wood",10)
	assert_true(story.wood_ready())
	assert_true(Story.valid(story.data))
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(story.data))
	story = Story.new()
	story.data = snapshot
	gather("wood",4)
	story.tick(3600.0)
	assert_eq(story.speech,[])
	assert_eq(story.rows,[])
	assert_true(story.wood_ready())
	family.append("guest")
	story.talk("bramble","guest","Guest",family,[0,0,2],1,time)
	assert_eq(int(story.data.index),1)
	assert_true(story.speech.any(func(line): return "Nights get cold" in line.text))
	talk()
	assert_eq(story.rows.filter(func(row): return row.verb=="mission_completed").size(),1)
	assert_eq(story.rows.filter(func(row): return row.verb=="mission_accepted").size(),1)
	for who: String in family:
		assert_eq(story.data.people[who].items[Story.chain.missions[0].reward],1)
	story.data.town.welcomed = true
	assert_true(story.board_available())

func test_starter_crate_uses_the_path_unless_a_saved_structure_is_there() -> void:
	assert_true(world.restore({}))
	var site := Registry.Build.point(world.objects["stockpile-01"])
	assert_almost_eq(site,Vector3(8.84,Registry.Build.Ground.height_at(8.84,-.17),-.17),Vector3.ONE*.001)
	var tile := {"kind":"building","piece":"floor","pos":[8.84,.36,-.17],"level":0,"yaw":0.0,
		"paid":{"wood":2,"stone":0},"builder":"nick","open":false}
	assert_true(world.restore({"old-cabin":{"op":"add","fields":tile}}))
	assert_almost_eq(float(world.objects["stockpile-01"].pos[0]),2.65,.001)
	assert_true(world.restore({"stockpile-01":{"op":"change","fields":{"pos":[23.0,.2,5.0]}}}))
	assert_eq(world.objects["stockpile-01"].pos,[23.0,.2,5.0])
