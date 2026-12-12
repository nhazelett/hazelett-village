extends Node3D
const Model = preload("res://art/meshy/meshy_model.gd")
const Human = preload("res://characters/meshy_humanoid.gd")
const CART := "res://art/meshy/props/wagon.glb"
const OX := "res://art/meshy/characters/ox.glb"
const Ground = preload("res://world/ground.gd")
const Props = preload("res://world/evening/evening_props.gd")
const WALK_SPEED := 1.24 # metres per second along the last stretch
const BRAKE := 1.6
const OX_LEAD := 3.05
const WHEEL_RADIUS := .425
# The planted hoof travels about 6.8 cm per 1/20 of a cycle at this scale.
const STRIDE_METRES := 1.36
var sleeper: Human
var carriage: Node3D
var wheels: Array[MeshInstance3D] = []
var ox: Node3D
var gait: AnimationPlayer
var yoke: Node3D
var shafts: Array[Node3D] = []
var moving := false
var cart_body := AnimatableBody3D.new()
var ox_body := AnimatableBody3D.new()

# Start in sight of the Hearth. Integrate a walking pace and a linear
# slowdown backwards from parking, using only the shared scene clock.
static func road_distance(length: float, elapsed: float, duration: float) -> float:
	var remaining := clampf(duration-elapsed,0.0,duration)
	var slowing := minf(remaining,BRAKE)
	var left := remaining-slowing + .5*slowing*slowing/BRAKE
	return maxf(0.0,length-WALK_SPEED*left)

func _ready() -> void:
	# The cart is authored in metres at its original fitted height (2.4 m).
	carriage = load(CART).instantiate()
	for wheel: MeshInstance3D in carriage.find_children("Wheel*","MeshInstance3D",true,false):
		wheels.append(wheel)
	carriage.rotation.y = PI/2
	add_child(carriage)
	# Permanent rear seat, including worlds loaded after the welcome.
	Props.box(carriage,Vector3(.235,.85,.04),Vector3(.47,.44,.77),"704a2e")
	Props.box(carriage,Vector3(.235,1.075,.04),Vector3(.51,.045,.81),"966542")
	ox = Model.fit(load(OX),1.91)
	add_child(ox)
	ox.position.z = OX_LEAD
	cart_body.name = "CartBody"
	ox_body.name = "OxBody"
	carriage.add_child(cart_body)
	ox.add_child(ox_body)
	for body in [cart_body,ox_body]:
		body.sync_to_physics = false
		body.collision_mask = 0
	Props.box_collider(cart_body,Vector3(0,1.31,0),Vector3(2.34,1.89,1.35))
	for axle: float in [-.80,.80]:
		for side: float in [-.80,.80]:
			var wheel := CollisionShape3D.new()
			var disk := CylinderShape3D.new()
			disk.radius = .45
			disk.height = .15
			wheel.shape = disk
			wheel.rotation.x = PI/2
			wheel.position = Vector3(axle,.45,side)
			cart_body.add_child(wheel)
	var solid := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .45
	capsule.height = 2.68
	solid.shape = capsule
	solid.rotation.x = PI/2
	solid.position = Vector3(0,.96,.08)
	ox_body.add_child(solid)
	visibility_changed.connect(_update_collision)
	_update_collision()
	gait = ox.find_children("*","AnimationPlayer",true,false)[0]
	gait.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	gait.play("Walking")
	gait.advance(0)
	gait.pause()
	yoke = Props.box(ox,Vector3(0,1.48,.38),Vector3(1.22,.11,.11),"775536")
	for side: float in [-1,1]:
		shafts.append(Props.box(self,Vector3.ZERO,Vector3(.07,.07,1),"735338"))

func _update_collision() -> void:
	for body in [cart_body,ox_body]:
		body.collision_layer = 5 if is_visible_in_tree() else 0

func _surface(local: Vector3) -> float:
	var point := to_global(local)
	return Ground.height_at(point.x,point.z)-global_position.y

func place_on_road(distance: float, driving: bool) -> void:
	# Each body follows its own axle/hoof contacts as the trail changes grade.
	var rear := _surface(Vector3(0,0,-.86))
	var front := _surface(Vector3(0,0,.86))
	carriage.position.y = (rear+front)*.5
	carriage.rotation = Vector3(0,PI/2,-atan2(front-rear,1.72))
	# Local -X is forward, +Z is across the axle. The inside wheel travels
	# a shorter arc. This trail's heading stays between -PI and 0, so use
	# absolute distance and yaw to reproduce the same roll on a late join.
	for rim in wheels:
		rim.rotation.z = (distance - rotation.y * rim.position.z) / WHEEL_RADIUS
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

# The carriage is rotated 90 degrees, so its +X points out of the back.
# Keep the passenger in that frame as the wheels follow the grade.
func board_mayor() -> void:
	if sleeper:
		return
	sleeper = Human.new()
	carriage.add_child(sleeper)
	sleeper.setup("res://art/meshy/characters/mayor.glb",1.8)
	sleeper.position = Vector3(.36,.30,.04)
	sleeper.rotation.y = 1.38
	sleeper.play(&"Sit")
	sleeper.animation.advance(0)
	sleeper.pose_sampled.connect(_doze)
	if sleeper.face:
		sleeper.face.asleep = true
	_doze()

func _doze() -> void:
	var sk := sleeper.skeleton
	var neck := sk.find_bone("Neck")
	var rest := sk.get_bone_rest(neck).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(neck, rest * Quaternion(Vector3.RIGHT,.71) * Quaternion(Vector3.BACK,.29))

func disembark() -> Human:
	var passenger := sleeper
	if passenger:
		var pose := passenger.global_transform
		passenger.pose_sampled.disconnect(_doze)
		if passenger.face:
			passenger.face.asleep = false
		carriage.remove_child(passenger)
		passenger.transform = pose
		sleeper = null
	return passenger
