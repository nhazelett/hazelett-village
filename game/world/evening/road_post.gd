extends RefCounted
const Ground = preload("res://world/ground.gd")
const Props = preload("res://world/evening/evening_props.gd")
const SOCKET := Vector3(0,1.81,.28)

static func base(marker: Array) -> Vector3:
	var x := float(marker[0])-.34
	return Vector3(x,Ground.height_at(x,marker[1]),marker[1])

static func mount(marker: Array) -> Vector3:
	return base(marker)+SOCKET

static func draw(mark: Node3D) -> void:
	var timber := StaticBody3D.new()
	timber.collision_layer = 5
	mark.add_child(timber)
	Props.box_collider(timber,Vector3.UP*.91,Vector3(.15,1.82,.15))
	Props.box_collider(timber,Vector3(0,1.76,.24),Vector3(.10,.10,.66))
	Props.cylinder(mark,Vector3.UP*.91,.087,.068,1.82,"78644e")
	Props.beam(mark,Vector3(0,1.76,-.08),Vector3(0,1.76,.56),.095,"886947")
	Props.beam(mark,Vector3(0,1.37,0),Vector3(0,1.74,.37),.065,"74563a")
	# The lamp's bracket terminates 29 cm forward of its mounting origin.
	var tip := SOCKET+Vector3(0,-.04,.29)
	Props.beam(mark,tip+Vector3.UP*.03,tip-Vector3.UP*.11,.043,"4b443c")
	Props.beam(mark,tip-Vector3.UP*.11,tip+Vector3(.06,-.08,0),.04,"4b443c")
