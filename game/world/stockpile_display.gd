extends StaticBody3D

const Effects = preload("res://world/gather_effects.gd")
var supplies := Node3D.new()
var label := Label3D.new()


func _ready() -> void:
	add_child(supplies)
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
		var log_mesh := Effects.instance(supplies, Effects.piece("wood"),
			Vector3(-0.28, 0.94 + (i / 3) * 0.16, (i % 3 - 1) * 0.17))
		log_mesh.rotation.z = PI * 0.5
	for i in mini(int(pile.stone), 9):
		Effects.instance(supplies, Effects.piece("stone"),
			Vector3(0.20 + (i % 2) * 0.14, 0.93 + (i / 3) * 0.15, (i % 3 - 1) * 0.19))
	label.text = "Wood %d   Stone %d" % [pile.wood, pile.stone]
