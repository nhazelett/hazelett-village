extends Node3D
const Model = preload("res://art/meshy/meshy_model.gd")
const CART := "res://art/meshy/props/wagon.glb"
const OX := "res://art/meshy/characters/ox.glb"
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
var cart_body := AnimatableBody3D.new()
var ox_body := AnimatableBody3D.new()

# The cart GLB is one surface. Keep every triangle and its original UVs.
# Weld UV seams for component membership only, so the spokes, hub and rim
# follow the axle without deforming the boards or cutting the texture.
var wheels: Array[Node3D] = []
const RADIUS := .423
const APPROACH := 16.0

static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i

func _rig_wheels() -> void:
	var mesh_node := carriage.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var original := mesh_node.mesh
	var parts := original.surface_get_arrays(0)
	var verts: PackedVector3Array = parts[Mesh.ARRAY_VERTEX]
	var faces: PackedInt32Array = parts[Mesh.ARRAY_INDEX]
	var bounds := original.get_aabb()
	var scale_m := 2.4 / bounds.size.y
	var offset := Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	var parent := PackedInt32Array()
	var shared := {}
	for i in verts.size():
		parent.append(shared.get(verts[i],i))
		shared[verts[i]] = i
	for i in range(0,faces.size(),3):
		var a := _root(parent,faces[i])
		parent[_root(parent,faces[i+1])] = a
		parent[_root(parent,faces[i+2])] = a
	var boxes := {}
	for i in verts.size():
		var component := _root(parent,i)
		var pt := (verts[i]-offset)*scale_m
		var box: AABB = boxes.get(component,AABB(pt,Vector3.ZERO))
		boxes[component] = box.expand(pt)
	var groups := {}
	var buckets: Array[PackedInt32Array] = []
	for i in 5:
		buckets.append(PackedInt32Array())
	# Measured centres in the fitted cart. Wheel faces lie outside the bed.
	for component in boxes:
		var box: AABB = boxes[component]
		var center := box.get_center()
		var axle := -.836 if center.x<0 else .65
		if absf(center.z)>.634 and box.end.y<.87 and absf(center.x-axle)<.44:
			groups[component] = 1 + (2 if center.x>0 else 0) + (1 if center.z>0 else 0)
	for i in range(0,faces.size(),3):
		var slot: int = groups.get(_root(parent,faces[i]),0)
		for j in 3:
			buckets[slot].append(faces[i+j])
	if buckets.any(func(indices): return indices.is_empty()):
		push_warning("Check cart wheel geometry")
		return
	for i in 5:
		var split := ArrayMesh.new()
		parts[Mesh.ARRAY_INDEX] = buckets[i]
		split.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,parts)
		split.surface_set_material(0,original.surface_get_material(0))
		if i==0:
			mesh_node.mesh = split
			continue
		var pivot := Node3D.new()
		mesh_node.add_child(pivot)
		pivot.position = offset + Vector3(-.836 if i<=2 else .65, RADIUS, 0)/scale_m
		var wheel := MeshInstance3D.new()
		wheel.mesh = split
		pivot.add_child(wheel)
		wheel.position = -pivot.position
		wheels.append(pivot)

func _ready() -> void:
	carriage = Model.fit(load(CART),2.4)
	carriage.rotation.y = PI/2
	add_child(carriage)
	_rig_wheels()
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
	for axle: float in [-.836,.65]:
		for side: float in [-.66,.66]:
			var wheel := CollisionShape3D.new()
			var disk := CylinderShape3D.new()
			disk.radius = RADIUS
			disk.height = .15
			wheel.shape = disk
			wheel.rotation.x = PI/2
			wheel.position = Vector3(axle,RADIUS,side)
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
	for wheel in wheels:
		wheel.rotation.z = fposmod(distance/RADIUS,TAU)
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
