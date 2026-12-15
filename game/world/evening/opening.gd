extends RefCounted
## The town travels with the existing mission snapshot and save.
const Town = preload("res://world/evening/village_morning.gd")
const Areas = preload("res://world/world_areas.gd")

static func chapter(town: Dictionary) -> int:
	return int(town.get("chapter", 2 if town.get("welcomed", false) else 1))

static func locked(town: Dictionary) -> bool:
	return town.get("story_gates", false) and chapter(town) < 4

static func trail_locked(town: Dictionary) -> bool:
	return locked(town) or (town.get("story_gates",false) and chapter(town)==4 and int(town.get("step",0))<3)

static func setup(town: Dictionary) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg in ["--story-gates=on", "--story-gates=off"]:
			town.story_gates = arg.ends_with("=on")

static func lots(town: Dictionary) -> Array:
	var ids := []
	for day: String in Town.catalog.show_lots:
		if day.to_int() <= chapter(town):
			ids.append_array(Town.catalog.show_lots[day])
	return Town.catalog.lots.filter(func(lot): return lot.id in ids)

# Only move village fixtures. Even an old deed or cabin in the reserve wins.
static func clear_site(world, site: Array, half: Vector2) -> bool:
	var area := Rect2(Vector2(site[0], site[1])-half, half*2)
	for deed: Dictionary in world.town.claims.values():
		if Town.rect(deed.rect).intersects(area):
			return false
	for id: String in world.nearby(Town.ground(Town.point(site))):
		var item: Dictionary = world.objects[id]
		if item.kind == "building" and Town.intersects(world.Build.bounds(item), area):
			return false
	return true

static func settle(net) -> void:
	var town: Dictionary = net.evening.data.town
	if not town.welcomed or town.get("settled", false) or net.welcome_active() or not net.evening.sites_ready():
		return
	var sites: Dictionary = net.registry.fixture_positions
	var plan: Dictionary = Town.catalog.after_welcome
	for id: String in ["park","board"]:
		var half := Vector2(4.6,1.6) if id == "park" else Vector2(1.7,1.2)
		for offset in [0, -3, 3, -6, 6]:
			var p := [plan[id][0]+offset,plan[id][1]]
			if clear_site(net.registry,p,half) and net.registry.Fixtures.clear(net.registry,sites,id,p,false):
				sites[id] = p
				break
	var crate: Array = plan.stockpile
	if net.registry.objects.has("stockpile-01") and clear_site(net.registry,crate,Vector2.ONE):
		var at := Town.ground(Town.point(crate))
		net.change_world_object("world","stockpile-01",{"op":"change","fields":{"pos":[at.x,at.y,at.z]}})
	town.settled = true
	net.evening._log("world","village_settled","band_house",[0,0,0],1)

static func barrier(parent: Node3D) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.name = "TrailBramble"
	wall.collision_layer = 9
	parent.add_child(wall)
	wall.position = Town.ground(Areas.threshold)
	var props = preload("res://world/evening/evening_props.gd")
	var width := 2.0 * float(Areas.woods.entrance_half_width)
	props.box_collider(wall,Vector3.UP*1.8,Vector3(width,4,1))
	for i in 24:
		var x := -width*.5+(i+.5)*width/24
		var a := Vector3(x,0,.25*sin(i))
		for j in 5:
			var b := Vector3(x+.52*sin(i*2+j),.64*(j+1),.25*cos(i+j))
			props.beam(wall,a,b,.16,"583a2b" if i%2 else "3b5034")
			var thorn := props.cylinder(wall,b,.11,0,.58,"b29c70",5)
			thorn.rotation.z = .9 if j%2 else -.9
			if j>0:
				var leaf := props.cylinder(wall,b,.27,.09,.57,"49653c" if j%2 else "2c4a30",6)
				leaf.rotation.z = sin(i+j)*1.2
			a = b
	return wall
