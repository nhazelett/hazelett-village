extends Node3D
## Wooden fingerposts from world/data/signposts.json, so the family can find the
## Whisperwood trail without opening the map. Local scenery, same on every copy.
const Props = preload("res://world/evening/evening_props.gd")
const Ground = preload("res://world/ground.gd")
const BOLD = preload("res://ui/fonts/AlegreyaSans-Bold.ttf")
const PATH := "res://world/data/signposts.json"
static var posts: Array = (JSON.parse_string(FileAccess.get_file_as_string(PATH)) as Dictionary).get("posts", [])

func _ready() -> void:
	for row: Dictionary in posts:
		add_child(build(row))

static func build(row: Dictionary) -> Node3D:
	var post := Node3D.new()
	post.name = "Signpost_" + str(row.id)
	var x := float(row.at[0])
	var z := float(row.at[1])
	post.position = Vector3(x, Ground.height_at(x, z), z)
	var timber := StaticBody3D.new()
	timber.collision_layer = 5
	post.add_child(timber)
	Props.box_collider(timber, Vector3.UP * 1.2, Vector3(.2, 2.4, .2))
	Props.cylinder(post, Vector3.UP * 1.2, .075, .095, 2.4, "6e5236")
	Props.cylinder(post, Vector3.UP * 2.42, .1, .02, .08, "5a4330")
	for stone: Vector3 in [Vector3(.14, .04, .07), Vector3(-.13, .04, .05), Vector3(0, .04, -.15)]:
		var foot := Props.box(post, stone, Vector3(.17, .14, .17), "6b675f")
		foot.rotation = Vector3(.2, stone.x * 4.0, .12)
	var height := 2.05
	for board: Dictionary in row.boards:
		var toward := Vector2(board.toward[0], board.toward[1]) - Vector2(x, z)
		var arm := Node3D.new()
		arm.position.y = height
		# Board runs along local +X; turn +X to face `toward`.
		arm.rotation.y = atan2(-toward.y, toward.x)
		post.add_child(arm)
		var plank := Props.box(arm, Vector3(.62, 0, 0), Vector3(1.05, .24, .05), "8d6a45")
		plank.name = "Plank"
		var tip := Props.box(arm, Vector3(1.16, 0, 0), Vector3(.17, .17, .05), "8d6a45")
		tip.rotation.z = PI * .25
		for side in [1.0, -1.0]:
			var words := Label3D.new()
			words.text = str(board.text)
			words.font = BOLD
			words.font_size = 52
			words.pixel_size = .0042
			words.modulate = Color("#f6d9a0")
			words.outline_size = 8
			words.outline_modulate = Color("#3a2716")
			words.position = Vector3(.62, 0, .032 * side)
			words.rotation.y = 0.0 if side > 0 else PI
			arm.add_child(words)
		height -= .34
	return post
