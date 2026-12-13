extends GutTest
const Walk = preload("res://world/evening/schedule.gd")

func test_all_bookings_and_doors_are_distinct() -> void:
	for key: String in Walk.table.chapters:
		var rows := Walk.rows(int(key))
		for block in ["home","morning","midday","afternoon","dusk","night","delay"]:
			var used := []
			for who: String in rows:
				var slot = rows[who][block]
				assert_false(used.has(slot),key+" "+block+" "+who)
				used.append(slot)

func test_each_arrival_and_no_people_touch() -> void:
	var roster := Walk.rows(2)
	var plan := Walk.plan("dusk",Walk._from(roster,"afternoon"),roster)
	var closest := INF
	var arrivals := {}
	for n in 720:
		var points := []
		for id: String in Walk.ORDER:
			var pose := Walk._sample(plan[id],n/10.0)
			if pose.seated and not arrivals.has(id):
				arrivals[id] = n/10.0
			for p: Vector2 in points:
				closest = minf(closest,p.distance_to(pose.pos))
			points.append(pose.pos)
	assert_eq(arrivals.keys(),Walk.ORDER)
	assert_almost_eq(arrivals.clem-arrivals.bramble,10.0,.11)
	assert_gt(closest,1.0)

func test_newcomer_yields_and_paths_widen_at_an_obstruction() -> void:
	var elder := {"path":[[-3,0],[3,0]],"leave":0,"speed":1,"duration":6,"was_seated":false,"sit":false,"waits":[]}
	var newer := elder.duplicate(true)
	newer.path = [[0,-3],[0,3]]
	Walk.yield_to_elders(newer,{"bramble":elder})
	var greeting := Walk._sample(newer,2.0)
	assert_eq(greeting.hello,"bramble")
	assert_false(greeting.walking)
	assert_true(Walk._sample(newer,7.0).walking)
	var pose := Walk._sample(elder,3)
	assert_gt(Walk.avoid(pose,[Vector2.ZERO],6).length(),Walk.avoid(pose,[Vector2.ZERO],0).length())
