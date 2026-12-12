extends GutTest
const Saved = preload("res://world/combat_world.gd")
const Stones = preload("res://world/waystones.gd")

func test_first_light_and_reload() -> void:
	var old := Saved.new().snapshot()
	old.erase("lit")
	var village := Saved.new()
	village.restore(old)
	assert_true(village.lit.is_empty())
	var sites := Stones.locations(Saved.Areas.areas)
	assert_true(sites.has("wood_gate"))
	assert_gt(sites.wood_gate.z,35.0)
	assert_false(Saved.Areas.inside(sites.wood_gate))
	village.lit.wood_gate = true
	var snapshot := village.snapshot()
	assert_true(Saved.valid(snapshot))
	var restored := Saved.new()
	var wire: Dictionary = JSON.parse_string(JSON.stringify(snapshot))
	assert_true(Saved.valid(wire))
	restored.restore(wire)
	assert_true(restored.lit.has("wood_gate"))

func test_shared_destinations_and_recovery() -> void:
	var guest := preload("res://network/combat_session.gd").new()
	var home := Vector3(1,1,2)
	guest.receive_stones({})
	assert_eq(guest.destinations(),[0])
	assert_eq(guest.recovery_point(home,"wood_gate"),home)
	guest.receive_stones({"wood_gate":true})
	assert_eq(guest.destinations(),[0,1])
	assert_eq(guest.recovery_point(home,""),home)
	var revived := guest.recovery_point(home,"wood_gate")
	assert_false(Saved.Areas.inside(revived))
	assert_lt(revived.distance_to(guest.locations.wood_gate),3.0)
	var actor := preload("res://world/vitals.gd").new()
	actor.health = 0
	actor.stamina = 0
	actor.recover(true)
	assert_eq(actor.health,actor.maximum_health())
	assert_eq(actor.stamina,actor.maximum_stamina())
	# Late join and repeat delivery must not duplicate the entry. Switching
	# back to a village without an unlock must clear the old choice.
	guest.receive_stones({"wood_gate":true})
	assert_eq(guest.destinations(),[0,1])
	guest._choose(-1)
	assert_eq(guest.selected,1)
	guest._choose(1)
	assert_eq(guest.selected,0)
	guest.selected = 1
	guest.reset()
	assert_eq(guest.selected,0)
	assert_eq(guest.destinations(),[0])
	assert_eq(guest.recovery_point(home,"wood_gate"),home)
	guest.free()
