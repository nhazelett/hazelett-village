extends RefCounted

const Ground = preload("res://world/ground.gd")
const Props = preload("res://world/evening/evening_props.gd")
const SOCKET := Vector3(0,1.99,.31)

static func base(marker: Array) -> Vector3:
	var x := float(marker[0])-.34
	return Vector3(x,Ground.height_at(x,marker[1]),marker[1])

static func mount(marker: Array) -> Vector3:
	return base(marker)+SOCKET

static func draw(post: Node3D) -> void:
	var timber := StaticBody3D.new()
	timber.collision_layer = 5
	post.add_child(timber)
	Props.box_collider(timber,Vector3.UP*1.03,Vector3(.20,2.06,.20))
	Props.cylinder(post,Vector3.UP*1.03,.080,.102,2.06,"756047")
	Props.beam(post,Vector3(0,1.97,-.10),Vector3(0,1.97,.55),.10,"8b6e4e")
	Props.beam(post,Vector3(0,1.55,0),Vector3(0,1.94,.42),.07,"7e6041")
	for y in [1.91,1.96,2.01]:
		Props.cylinder(post,Vector3.UP*y,.107,.107,.024,"ad9268")
	for stone: Vector3 in [Vector3(.13,.03,.08),Vector3(-.14,.04,.03),Vector3(0,.03,-.14)]:
		var foot := Props.box(post,stone,Vector3(.16,.14,.17),"686560")
		foot.rotation = Vector3(.18,stone.x*5,.14)
	# The hanging kit bracket reaches .29 m forward of its build origin.
	var end := SOCKET+Vector3(0,-.04,.29)
	var hook := Props.beam(post,end+Vector3(0,.045,-.07),end-Vector3.UP*.14,.038,"423c36")
	hook.name = "Hook"
	Props.beam(post,end-Vector3.UP*.14,end+Vector3(.055,-.113,.02),.037,"423c36")
