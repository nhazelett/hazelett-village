extends StaticBody3D

const Effects = preload("res://world/gather_effects.gd")
const Kit = preload("res://world/build_mesh.gd")
const Meshy = preload("res://art/meshy/meshy_model.gd")
## Two burlap sacks lean on the crate's left end (decor only, no collision).
const SACKS := "res://art/meshy/decor/burlap_sacks.glb"
var supplies := Node3D.new()
var label := Label3D.new()


func _ready() -> void:
	Effects.instance(self, Kit.mesh("stockpile"))
	add_child(supplies)
	var sacks := Meshy.fit(load(SACKS), .72)
	sacks.name = "Sacks"
	sacks.position = Vector3(-1.02, 0, .12)
	sacks.rotation.y = .5
	add_child(sacks)
	label.position = Vector3(0, 1.72, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 24
	label.pixel_size = 0.007
	label.visibility_range_end = 12.0
	label.outline_size = 5
	add_child(label)


func display(pile: Dictionary) -> void:
	for child in supplies.get_children():
		supplies.remove_child(child)
		child.queue_free()
	for i in mini(int(pile.wood), 9):
		Effects.instance(supplies, Kit.mesh("supply_log"),
			Vector3(-0.38 + (i % 3) * 0.16, 0.72 + floori(i / 3.0) * 0.145, 0.008 * (i % 2)))
	for i in mini(int(pile.stone), 9):
		var rock := Effects.instance(supplies, Kit.mesh("supply_stone"),
			Vector3(0.19 + (i % 2) * 0.13, 0.72 + floori(i / 3.0) * 0.16, (i % 3 - 1) * 0.18))
		rock.rotation.y = i * 1.73
	label.text = "Wood %d   Stone %d" % [pile.wood, pile.stone]
