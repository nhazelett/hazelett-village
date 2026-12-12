extends RefCounted
## Sweep a player and a two-metre cart at half-metre intervals. Raycast the
## actual surface below each sample and check the grade between adjacent hits.
const Layout = preload("res://studies/market/layout.gd")
var issues := PackedStringArray()
var visited := 0
var max_grade := 0.0
var dark_gap := 0.0
var view: Layout
var space: PhysicsDirectSpaceState3D
var walker := CapsuleShape3D.new()
var wagon := BoxShape3D.new()

func _require(ok: bool, message: String) -> void:
	if not ok and not issues.has(message):
		issues.append(message)

func _floor(p: Vector2) -> Vector3:
	var start := Vector3(p.x,36,p.y)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start,start-Vector3.UP*80,1))
	_require(not hit.is_empty(),"Missing walking surface")
	return hit.get("position",start)

func _clear(at: Vector3, shape: Shape3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = at
	query.collision_mask = 4
	return space.intersect_shape(query,1).is_empty()

func _walk(path: Array, label: String, cart := false) -> void:
	var prior := Vector3.INF
	var distance := 0.0
	for i in path.size()-1:
		var a: Vector2 = path[i]
		var b: Vector2 = path[i+1]
		var n := ceili(a.distance_to(b)*2)
		for j in range(0 if i==0 else 1,n+1):
			var p := a.lerp(b,float(j)/n)
			var at := _floor(p)
			visited += 1
			if prior.is_finite():
				var horizontal := Vector2(at.x-prior.x,at.z-prior.z).length()
				var grade := absf(at.y-prior.y)/maxf(horizontal,.001)
				max_grade = maxf(max_grade,grade)
				_require(grade<1.0,label+" has a step above the 45 degree walking limit")
				distance += prior.distance_to(at)
			prior = at
			_require(_clear(at+Vector3.UP*.91,walker),label+" intersects a solid near "+str(p))
			if cart:
				if p.y>=9:
					view.drive(p.y)
					var query := PhysicsShapeQueryParameters3D.new()
					query.shape = wagon
					query.transform = view.wagon.global_transform.translated(Vector3.UP*1.2)
					query.collision_mask = 4
					_require(space.intersect_shape(query,1).is_empty(),"Wagon clearance near "+str(view.wagon.position))
				var gap := p.distance_to(Vector2.ZERO)
				for lamp in view.lamps:
					gap = minf(gap,p.distance_to(lamp))
				dark_gap = maxf(dark_gap,gap)
			elif label=="Mayor":
				view.mayor.position = at
	print("WALK ",label," metres=",snappedf(distance,.1)," seconds at walking pace=",snappedf(distance/Layout.Movement.WALK,.1))

func run(stage: Layout) -> PackedStringArray:
	view = stage
	space = view.get_world_3d().direct_space_state
	walker.radius = Layout.Movement.RADIUS
	walker.height = Layout.Movement.HALF_HEIGHT*2
	wagon.size = Vector3(2.4,2.25,6.2)
	_require(view.world.changes.is_empty() and view.world.town.claims.is_empty(),"Expected a fresh world")
	_require(view.model.rows.size()==1 and view.model.rows[0].target=="mayor_welcome","Welcome must happen once")
	_require(view.lots.size()==7,"Six shops and a hall without prebuilt homes")
	for i in view.lots.size():
		var lot: Rect2 = view.lots[i]
		for corner: Vector2 in [lot.position,lot.end,Vector2(lot.position.x,lot.end.y),Vector2(lot.end.x,lot.position.y)]:
			_require(Layout.Town.Zones.overlaps(Rect2(corner,Vector2(.01,.01))),"A public lot spills out")
		for j in i:
			_require(not lot.intersects(view.lots[j]),"Overlapping lots")
	var eye := Vector3(0,Layout.DECK+1.62,5)
	for end in [Vector3(-6.6,4,81),Vector3(6.6,4,81),Vector3(0,15.9,118.7)]:
		var sight := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,end,5))
		_require(sight.is_empty(),"Sightline blocked toward "+str(end))
		# The figures are visual stand-ins, so a physics ray alone misses them.
		for guest in view.family:
			var figure := AABB(guest.position-Vector3(.32,0,.28),Vector3(.64,1.95,.56))
			_require(figure.intersects_segment(eye,end)==null,"A guest hides the street from the fire")
	_require(view.family.size()==8,"Eight seats")
	for i in view.family.size():
		var pos := view.family[i].position
		var floor_at := _floor(Vector2(pos.x,pos.z))
		_require(absf(floor_at.y-Layout.DECK)<.01 and _clear(floor_at+Vector3.UP*.9,walker),"Obstructed Hearth seat")
		for j in i:
			_require(pos.distance_to(view.family[j].position)>2*walker.radius,"Overlapping players")
	_walk(Layout.lane(),"Hearth to hall and back",true)
	_require(dark_gap<10.0,"Unlit stretch on the return route")
	_walk(Layout.TOUR,"Mayor")
	_walk(Layout.GREEN,"Well lane")
	_walk(Layout.CROOKED,"Cottage lane")
	print("MARKET WALK samples=",visited," max_grade=",snappedf(max_grade,.001)," nearest_light_max_m=",snappedf(dark_gap,.1),
		" omitted_lane_trees_or_rocks=",view.suppressions," eight_seats=",view.family.size()," problems=",issues)
	return issues
