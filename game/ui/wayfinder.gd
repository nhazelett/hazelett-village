extends Node
## Gathers what the map, the compass strip and the quest pins show, four times a
## second, from state every copy already has. Nothing here talks to the host.
const Way = preload("res://ui/wayfinding.gd")
const Story = preload("res://world/evening/first_evening.gd")
const RoadPost = preload("res://world/evening/road_post.gd")
const Ground = preload("res://world/ground.gd")

var evening_view: Node           # world/evening/evening_view.gd, set by session_ui
var players_root: Node           # $World/Players
var world_root: Node3D           # where the 3D "!" pins live
var goals: Array = []
var places: Array = []
var family: Array = []           # {name, color, at: Vector2, facing: float(rad, bearing), me}
var spots := {}
var givers := {}
var followed := {}
var chosen := ""                 # id the player clicked on the map ("" = automatic)
var me_at := Vector2.ZERO
var active := false
var _wait := 0.0
var _pins := {}
signal changed

func follow(id: String) -> void:
	chosen = "" if chosen == id else id
	refresh()

func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = .25
		refresh()
	_place_pins()

func refresh() -> void:
	var local := get_tree().get_first_node_in_group("local_player")
	active = local != null and NetTransport.evening.sites_ready()
	if not active:
		goals = []
		places = []
		family = []
		followed = {}
		givers = {}
		return
	me_at = Vector2(local.position.x, local.position.z)
	spots = {}
	if is_instance_valid(evening_view):
		if is_instance_valid(evening_view.bramble) and evening_view.bramble.is_inside_tree():
			spots.bramble = _flat(evening_view.bramble.global_position)
		if is_instance_valid(evening_view.board):
			spots.board = _flat(evening_view.board.global_position)
		var morning = evening_view.morning
		if morning and is_instance_valid(morning.mayor) and morning.mayor.is_inside_tree() and morning.mayor.is_visible_in_tree():
			spots.mayor = _flat(morning.mayor.global_position)
	if not spots.has("board"):
		var row: Array = NetTransport.evening.position_of("board")
		if not row.is_empty():
			spots.board = Vector2(row[0], row[1])
	var road := []
	for marker: Array in NetTransport.evening.road():
		road.append(_flat(RoadPost.base(marker)))
	var data: Dictionary = NetTransport.evening.data
	var lit: Dictionary = NetTransport.combat.lit
	var stones: Dictionary = NetTransport.combat.locations
	if stones.is_empty():
		stones = Way.Stones.locations(Way.Areas.areas)
	var me: String = local.stable_id
	goals = Way.goals(data, NetTransport.evening.mission(), Story.requests, road, stones, lit, me, spots, me_at)
	places = Way.places(spots, stones, lit, data, me)
	givers = Way.givers(goals)
	followed = Way.pick(goals, places, chosen)
	family = []
	if is_instance_valid(players_root):
		for body in players_root.get_children():
			if not body is Node3D or not ("player_name" in body):
				continue
			family.append({"name":str(body.player_name), "color":body.color, "at":_flat(body.position),
				"facing":_facing(body.rotation.y), "me":body == local})
	changed.emit()

## Bearing (radians, 0 = north, clockwise) of a body turned by `yaw` in Godot.
static func _facing(yaw: float) -> float:
	# A body faces -Z rotated by yaw: forward = (-sin yaw, -cos yaw) in (x, z).
	return fposmod(atan2(-sin(yaw), cos(yaw)), TAU)

static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

# Gold "!" over anyone with something new for you, like the map shows.
func _place_pins() -> void:
	if not is_instance_valid(world_root):
		return
	for who: String in ["bramble", "board", "mayor"]:
		var want := active and givers.has(who) and spots.has(who)
		var pin: Label3D = _pins.get(who)
		if want and pin == null:
			pin = Label3D.new()
			pin.text = "!"
			pin.font_size = 120
			pin.pixel_size = .006
			pin.outline_size = 22
			pin.modulate = Color("#f2b632")
			pin.outline_modulate = Color("#4a321e")
			pin.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			pin.no_depth_test = false
			pin.name = "QuestPin_" + who
			world_root.add_child(pin)
			_pins[who] = pin
		if pin == null:
			continue
		pin.visible = want
		if want:
			var lift: float = {"bramble":2.0, "board":3.0, "mayor":2.55}[who]
			var p: Vector2 = spots[who]
			var ground := Ground.height_at(p.x, p.y)
			pin.position = Vector3(p.x, ground + lift + .08 * sin(Time.get_ticks_msec() * .004), p.y)
