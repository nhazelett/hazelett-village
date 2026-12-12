extends GutTest
const Ground = preload("res://world/ground.gd")
const Build = preload("res://world/build_rules.gd")
const Supports = preload("res://world/build_supports.gd")
const Registry = preload("res://world/world_registry.gd")
const Save = preload("res://persistence/world_save.gd")
const Fence = preload("res://world/fence_line.gd")
const Gather = preload("res://world/gathering.gd")
var world: Registry

func before_each() -> void:
	world = Registry.new()
	assert_true(world.load_layers())

func fields(x: float,y: float,z: float,piece := "floor") -> Dictionary:
	return {"kind":"building","piece":piece,"pos":[x,y,z],"yaw":0.,"builder":"local-1","level":0,"open":false,"paid":Build.catalog.pieces[piece].cost}

func row(id: String,edit: Dictionary) -> Dictionary:
	var event := world.event_for("local-1",id,edit)
	world.apply_event(event)
	return event

func test_meadow_boundary_blends_into_full_relief_and_authored_objects_touch_soil() -> void:
	var maximum := 0.
	var minimum := 0.
	var zone: Dictionary = Ground.catalog.village
	for x in range(-64,65):
		for z in range(-64,65):
			if Vector2(x,z).length()<=zone.radius:
				var y := Ground.height_at(x,z)
				maximum = maxf(maximum,y)
				minimum = minf(minimum,y)
	assert_between(minimum,-.35,-.1)
	assert_between(maximum,.1,.35)
	assert_eq(Ground.height_at(0,0),0.)
	var diagonal := Ground.GRID*sqrt(2.0)
	for delta: float in [0.,3.,6.,9.,12.,14.,16.]:
		var x: float = zone.radius+delta
		assert_almost_eq(Ground.vertex_height(x,0),Ground.relief(x,0)*lerpf(.16,1.,smoothstep(diagonal,diagonal+12.,delta)),.0001)
	# Floor corners just inside the old ring can interpolate vertices outside it.
	# Those exact heights must survive a subsequent boundary expansion.
	var original_radius: float = zone.radius
	var rim := {}
	for i in 180:
		var p := Vector2.RIGHT.rotated(i*TAU/180.)*(original_radius-.03)
		rim[p] = Ground.height_at(p.x,p.y)
	zone.radius = original_radius+12
	for p: Vector2 in rim:
		assert_eq(Ground.height_at(p.x,p.y),rim[p])
	zone.radius = original_radius
	for obj: Dictionary in world.objects.values():
		var p := Build.point(obj)
		assert_almost_eq(p.y,Ground.height_at(p.x,p.z),.0001)

func test_migration_protects_a_low_existing_floor_even_after_reclaim_and_restart() -> void:
	var part := fields(40,-1.32,0)
	var doc := Save.migrate(10,{"object_changes":{"old":{"op":"add","fields":part}}})
	assert_false(doc.terrain_pins.is_empty())
	assert_eq(doc.object_changes.old.fields.pos,part.pos)
	Ground.pins = doc.terrain_pins
	assert_almost_eq(Ground.height_at(40,0),-1.5,.001)
	assert_almost_eq(Ground.height_at(-40,0),Ground.meadow_vertex(-40,0),.001)
	Ground.pins = {}

func test_support_styles_shared_sockets_and_place_reclaim_reload() -> void:
	for pair in [[.12,""],[.13,"skirt"],[.6,"skirt"],[.61,"pier"],[2.,"pier"],[2.01,"stilt"]]:
		assert_eq(Supports.kind(pair[0]),pair[1])
	var view = autofree(preload("res://world/placed_objects.gd").new())
	add_child(view)
	view.display(world)
	var p := Vector3(32,Ground.height_at(32,0)+3.,0)
	var a := fields(p.x,p.y,p.z)
	var b := fields(p.x+2,p.y,p.z)
	view.on_event(row("a",{"op":"add","fields":a}))
	assert_eq(view.footings.members.log.keys().filter(func(k):return k.begins_with("log/post/")).size(),4)
	assert_gt(view.footings.members.brace.size(),0)
	view.on_event(row("b",{"op":"add","fields":b}))
	assert_eq(view.footings.members.log.keys().filter(func(k):return k.begins_with("log/post/")).size(),6)
	var restored := Registry.new()
	restored.load_layers()
	assert_true(restored.restore(world.changes))
	var count: int = view.footings.owners.size()
	view.display(restored)
	assert_eq(view.footings.owners.size(),count)
	world = restored
	view.on_event(row("a",{"op":"remove"}))
	assert_eq(view.footings.members.log.keys().filter(func(k):return k.begins_with("log/post/")).size(),4)
	view.on_event(row("b",{"op":"remove"}))
	assert_eq(view.footings.owners.size(),0)
	for batch: MultiMeshInstance3D in view.footings.batches.values():
		assert_eq(batch.multimesh.instance_count,0)
	var floor_y := Ground.height_at(32,0)
	var skirt := Supports.layout(fields(32,floor_y+.5,0),world)
	assert_gt(skirt.size(),0)
	assert_true(skirt.keys().all(func(k):return k.begins_with("stone/")))
	var pier := Supports.layout(fields(32,floor_y+1.3,0),world)
	assert_true(pier.keys().any(func(k):return k.begins_with("log/post/")))
	assert_false(pier.keys().any(func(k):return k.begins_with("brace/")))
	row("deck",{"op":"add","fields":a})
	assert_eq(Supports.layout(fields(p.x,p.y,p.z,"wall"),world),{})
	b.level = 1
	assert_eq(Supports.layout(b,world),{})

func test_run_magnet_height_cost_and_plumb_posts() -> void:
	var at := Vector2(-50,32)
	var plans := Fence.plans(at,at+Vector2(5,0),world,false)
	assert_eq(plans.size(),3)
	var gather := Gather.new()
	gather.stockpile = {"wood":2,"stone":0}
	assert_eq(Fence.check(plans,world,gather,Vector3(-50,1,35),[],"local-1"),"Need more wood")
	var high := fields(-51,4,32,"gate")
	row("high",{"op":"add","fields":high})
	assert_eq(Fence.snap(at+Vector2(.72,0),world,false),at)
	for i in plans.size():
		var plan: Dictionary = plans[i]
		var basis := Build.visual_basis(plan)
		assert_eq(basis.y,Vector3.UP)
		var p := Build.point(plan)
		for end: Vector3 in [p-basis.x,p+basis.x]:
			assert_almost_eq(end.y,Ground.height_at(end.x,end.z),.0001)
		if i:
			assert_almost_eq(p-basis.x,Build.point(plans[i-1])+Build.visual_basis(plans[i-1]).x,Vector3.ONE*.001)

	# Replay consumes the same batched event written by the host to events.jsonl.
	var rows := []
	for i in plans.size():
		var part: Dictionary = plans[i].duplicate(true)
		part.erase("error")
		part.merge({"kind":"building","builder":"local-1","open":false,"paid":Build.catalog.pieces.fence.cost})
		rows.append(world.event_for("local-1","rail-%d"%i,{"op":"add","fields":part}))
	var record := {"verb":"fence_run_placed","details":{"segments":rows}}
	world.apply_event(record)
	var built := world.changes.duplicate(true)
	world.apply_event(record)
	assert_eq(world.changes,built)
	assert_eq(world.objects["rail-2"].span,plans[2].span)
