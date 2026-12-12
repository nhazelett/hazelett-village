extends GutTest
## Smithing: swords cut into parts at swords.json "cuts" and mixed.
const Forge = preload("res://world/sword_forge.gd")
const Visual = preload("res://world/settler_visual.gd")

func test_every_tier_cuts_into_four_non_empty_parts() -> void:
	for tier: int in Forge.tiers():
		for part: String in Forge.PARTS:
			var mesh := Forge.part_mesh(tier, part)
			assert_gt(mesh.get_surface_count(), 0, "level %d %s" % [tier, part])

func test_forged_sword_keeps_each_parts_size_and_order() -> void:
	var long := Forge.forge({"blade": 150, "guard": 1, "grip": 1, "pommel": 1})
	var short := Forge.forge({"blade": 1, "guard": 1, "grip": 1, "pommel": 1})
	assert_gt(float(long.get_meta("length")), float(short.get_meta("length")) + .4, "a long blade stays long")
	assert_almost_eq(float(short.get_meta("length")), 0.95, 0.08, "level 1 rebuilt is about its own length")
	assert_lt(float(short.get_meta("tip_y")), 0.0)
	assert_gt(float(short.get_meta("grip_y")), 0.0, "the grip sits above the guard, the tip below")
	assert_gt(float(short.get_meta("end_y")), float(short.get_meta("grip_y")))
	long.free()
	short.free()

func test_hold_spec_puts_the_hand_on_the_grip() -> void:
	var sword := Forge.forge({"blade": 100, "guard": 45, "grip": 10, "pommel": 75})
	var spec := Forge.hold_spec(sword)
	assert_between(float(spec.grip), 0.03, 0.3)
	spec.node = sword
	var holder := Visual.tool_mesh(spec)
	assert_not_null(holder.find_child("ForgedSword", true, false))
	holder.free()
