extends GutTest
## ONE BODY PER SEX (Nick, 2026-12-13, locked 2026-12-14). Every character is
## the standard male fit or the standard female fit; height is the only size
## control. The larger bodies looked wrong, so Lean, Muscular, Large, Petite
## and any other build are gone. This fails if a third body or a build option
## comes back anywhere players or the network can reach.
const Body = preload("res://characters/settler_body.gd")
const Look = preload("res://characters/appearance.gd")
const Catalog = preload("res://ui/porch/builds.gd")
const Panels = preload("res://ui/front_panels.gd")


func test_exactly_two_fits_exist() -> void:
	assert_eq(Body.FITS.keys(),["male","female"])
	assert_eq(Body.LINEUP.size(),2,"the test lineup is only the two fits")
	assert_eq(Catalog.MALE.size(),1)
	assert_eq(Catalog.FEMALE.size(),1)
	assert_eq(Catalog.LABELS.size(),1)
	assert_eq(Catalog.frames(false)[0],Body.FITS.male)
	assert_eq(Catalog.frames(true)[0],Body.FITS.female)


func test_any_input_lands_on_a_fit_with_only_height_kept() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in 300:
		var raw := {}
		for key in Body.LIMITS:
			raw[key] = rng.randi_range(-300,300)
		var shape := Body.clean(raw)
		var fit: Dictionary = Body.fit_for(shape.frame>=50)
		for key in ["build","belly","shoulders","frame"]:
			assert_eq(shape[key],fit[key],"%s on %s"%[key,raw])
		assert_between(shape.height,Body.LIMITS.height[0],Body.LIMITS.height[1])
	# Old cards with Large or Muscular numbers keep their height only.
	var large := Look.clean({"height":184,"build":92,"belly":100,"shoulders":58,"frame":0})
	assert_eq(large.build,0)
	assert_eq(large.belly,0)
	assert_eq(large.shoulders,0)
	assert_eq(large.height,184)


func test_random_never_makes_a_third_body() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 200:
		var look := Catalog.roll(rng)
		var fit: Dictionary = Body.fit_for(look.frame>=50)
		for key in ["build","belly","shoulders","frame"]:
			assert_eq(look[key],fit[key])


func test_creator_offers_sex_and_height_but_no_build() -> void:
	var panel := Panels.new()
	add_child_autofree(panel)
	panel.open_card(1)
	var c = panel.creator
	c.begin({},1)
	assert_eq(c.sex_buttons.size(),2)
	assert_true(c.fields.has("height"))
	for key in c.fields:
		assert_false(key in ["preset","build","belly","shoulders","frame","weight","muscle"],"no %s control"%key)
	for word in ["Lean","Muscular","Large","Petite","Build"]:
		assert_false(_has_text(c.controls,word),"creator shows no '%s'"%word)
	panel.back()


func _has_text(node: Node, word: String) -> bool:
	if (node is Label or node is Button) and node.text==word:
		return true
	if node is OptionButton:
		for i in node.item_count:
			if node.get_item_text(i)==word:
				return true
	for child in node.get_children():
		if _has_text(child,word):
			return true
	return false
