extends RefCounted
## Real local input on each peer. Seats 1 and 2 share a pine; the others work an individual site.
const Movement = preload("res://world/movement.gd")
var contributors := {}
var finishes := {}
var targets := {}
var expected := {"wood":0, "stone":0}
var started := false
var pickup_sent := false
const PICKUP_SEATS := {"probe-stick":1, "probe-pebble":3}


func prepare(count: int, host: bool) -> void:
	expected = {"wood":0, "stone":0}
	for n in range(2, count + 1):
		var id := "probe-harvest-%d" % n
		var kind := "pine" if n % 2 == 0 else "boulder"
		targets[n] = id
		expected["wood" if kind == "pine" else "stone"] += 4
		if host:
			var pos := Movement.spawn_position(n)
			if n == 2:
				pos = pos.lerp(Movement.spawn_position(1), 0.5)
			else:
				pos += Vector3(pos.x, 0, pos.z).normalized() * 1.65
			pos.y = Movement.Ground.height_at(pos.x, pos.z)
			NetTransport.change_world_object("world", id, {"op":"add",
				"fields":{"kind":kind, "pos":[pos.x, pos.y, pos.z]}})
	targets[1] = targets[2]


func observe(event: Dictionary) -> void:
	if not event.target.begins_with("probe-harvest-"):
		return
	contributors[event.actor] = true
	if event.details.has("amount"):
		finishes[event.target] = int(finishes.get(event.target, 0)) + 1


func work(seat: int) -> void:
	var id: String = targets[seat]
	if not NetTransport.registry.objects.has(id):
		return
	var action := "gather_click" if seat % 2 == 0 else "gather_once"
	if started:
		Input.action_release(action)
	else:
		Input.action_press(action)
		started = true


func place_pickups() -> void:
	for id: String in PICKUP_SEATS:
		var pos := Movement.spawn_position(PICKUP_SEATS[id])
		pos.y = Movement.Ground.height_at(pos.x, pos.z)
		NetTransport.change_world_object("world", id, {"op":"add", "fields":{
			"kind":"fallen_stick" if id == "probe-stick" else "loose_stone", "pos":[pos.x,pos.y,pos.z]}})


func pick_up(seat: int) -> void:
	if pickup_sent:
		Input.action_release("gather_once")
		return
	for id: String in PICKUP_SEATS:
		if seat == PICKUP_SEATS[id] and NetTransport.registry.objects.has(id):
			Input.action_press("gather_once")
			pickup_sent = true


func matches(root: Node, count: int, with_pickups := true, wood_spent := 0, stone_spent := 0) -> bool:
	var gathering = NetTransport.gathering
	var pile := expected.duplicate()
	pile.wood -= wood_spent
	pile.stone -= stone_spent
	if with_pickups:
		for id: String in PICKUP_SEATS:
			var spot := root.get_node_or_null("World/Objects/" + id)
			if not gathering or not gathering.sites.get(id, {}).has("regrow_at") or not spot or spot.has_node("HarvestMesh"):
				return false
		pile.wood += 1
		pile.stone += 1
	if not gathering or gathering.stockpile != pile:
		return false
	var label := "Wood %d   Stone %d" % [pile.wood, pile.stone]
	if not root.get_node("%Stockpile").text.ends_with(label) or root.get_node("World/Objects/stockpile-01").label.text != label:
		return false
	for n in range(2, count + 1):
		var id := "probe-harvest-%d" % n
		if not gathering.sites.get(id, {}).has("regrow_at"):
			return false
		var view := root.get_node_or_null("World/Objects/" + id)
		if not view or (view is StaticBody3D) != (n % 2 == 0):
			return false
	return true
