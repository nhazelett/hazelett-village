extends GutTest
const Look = preload("res://characters/appearance.gd")
const Panels = preload("res://ui/front_panels.gd")

func test_untrusted_and_old_cards_use_only_known_choices() -> void:
	var old := Look.clean({"height":160})
	assert_eq(old.skin,Look.BASE.skin)
	assert_eq(old.height,160)
	var clean := Look.clean({"eyes":-7,"hair_color":1e20,"skin":NAN,"brows":{},"file":"bad","face":4.0})
	assert_eq(clean.eyes,0)
	assert_eq(clean.skin,Look.BASE.skin)
	assert_eq(clean.face,4)
	assert_eq(clean.hair_color,Look.HAIR.size()-1)
	assert_false(clean.has("file"))


func test_draft_random_and_cancel_never_edit_the_saved_card() -> void:
	var panel := Panels.new()
	add_child_autofree(panel)
	panel.open_card(3)
	var c = panel.creator
	var saved := Preferences.card_look().duplicate(true)
	c.rng.seed = 91
	c.randomize_look()
	assert_eq(c.look,Look.clean(c.look))
	c._turn(.5)
	assert_almost_eq(c.model.rotation.y,.28,.001)
	c._page(1)
	assert_true(c.zoom)
	c._process(.01)
	assert_eq(c.model.actor.appearance,c.look)
	panel.back()
	assert_eq(Preferences.card_look(),saved)
