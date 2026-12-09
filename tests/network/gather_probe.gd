extends RefCounted
## Real local input on each peer. Seats 1 and 2 share a pine; the others work an individual site.
const Movement = preload("res://world/movement.gd")
var contributors := {}
var finishes := {}
var targets := {}
var expected := {"wood":0, "stone":0}
var next_tap := 0
var last_press := false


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
	if NetTransport.gathering.sites.get(id, {}).has("regrow_at"):
		Input.action_release("gather_hold")
		Input.action_release("gather_once")
	elif seat % 2 == 0:
		Input.action_press("gather_hold")
	elif last_press:
		Input.action_release("gather_once")
		last_press = false
	elif Time.get_ticks_msec() >= next_tap:
		Input.action_press("gather_once")
		last_press = true
		next_tap = Time.get_ticks_msec() + 740


func matches(root: Node, count: int) -> bool:
	var gathering = NetTransport.gathering
	if not gathering or gathering.stockpile != expected:
		return false
	var label := "Wood %d   Stone %d" % [expected.wood, expected.stone]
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
