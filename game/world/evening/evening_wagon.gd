extends Node3D
const Model = preload("res://art/meshy/meshy_model.gd")
const CART = preload("res://art/meshy/props/wagon.glb")
const OX = preload("res://art/meshy/characters/ox.glb")
const Ground = preload("res://world/ground.gd")
const Props = preload("res://world/evening/evening_props.gd")
const OX_LEAD := 3.05
# The planted hoof travels about 6.8 cm per 1/20 of a cycle at this scale.
const STRIDE_METRES := 1.36
var carriage: Node3D
var ox: Node3D
var gait: AnimationPlayer
var yoke: Node3D
var shafts: Array[Node3D] = []
var moving := false

func _ready() -> void:
	carriage = Model.fit(CART,2.4)
	carriage.rotation.y = PI/2
	add_child(carriage)
	ox = Model.fit(OX,1.91)
	add_child(ox)
	ox.position.z = OX_LEAD
	gait = ox.find_children("*","AnimationPlayer",true,false)[0]
	gait.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	gait.play("Walking")
	gait.advance(0)
	gait.pause()
	yoke = Props.box(ox,Vector3(0,1.48,.38),Vector3(1.22,.11,.11),"775536")
	for side: float in [-1,1]:
		shafts.append(Props.box(self,Vector3.ZERO,Vector3(.07,.07,1),"735338"))

func _surface(local: Vector3) -> float:
	var point := to_global(local)
	return Ground.height_at(point.x,point.z)-global_position.y

func place_on_road(distance: float, driving: bool) -> void:
	# Each body follows its own axle/hoof contacts as the trail changes grade.
	var rear := _surface(Vector3(0,0,-.86))
	var front := _surface(Vector3(0,0,.86))
	carriage.position.y = (rear+front)*.5
	carriage.rotation = Vector3(0,PI/2,-atan2(front-rear,1.72))
	var hind := _surface(Vector3(0,0,OX_LEAD-.66))
	var fore := _surface(Vector3(0,0,OX_LEAD+.66))
	ox.position.y = (hind+fore)*.5
	ox.rotation.x = -atan2(fore-hind,1.32)
	for i in 2:
		var side := -1.0 if i==0 else 1.0
		var start := carriage.transform*Vector3(-.99,.85,side*.50)
		var end := ox.transform*(yoke.position+Vector3(side*.52,0,0))
		var shaft := shafts[i]
		shaft.position = (start+end)*.5
		shaft.quaternion = Quaternion(Vector3.BACK,start.direction_to(end))
		shaft.scale.z = start.distance_to(end)
	if driving:
		if not moving:
			gait.play("Walking")
		gait.seek(fposmod(distance/STRIDE_METRES,1.0)*gait.current_animation_length,true)
	elif moving:
		gait.seek(0,true)
		gait.pause()
	moving = driving

func rider_position() -> Vector3:
	return carriage.to_global(Vector3(-1.03,.53,0))
